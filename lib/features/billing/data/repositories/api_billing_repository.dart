import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../../core/utils/pricing_calculator.dart';
import '../../../customers/data/adapters/customer_adapter.dart';
import '../../../customers/data/models/customer_model.dart' as cust;
import '../../../customers/data/repositories/customer_repository.dart';
import '../../../products/data/models/product_filter.dart';
import '../../../products/data/models/product_model.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../../../sales/data/mappers/order_dto_mapper.dart';
import '../../../sales/data/models/sale_record_model.dart';
import '../models/cart_item_model.dart';
import '../models/customer_model.dart';
import '../models/payment_split_model.dart';
import 'billing_repository.dart';

/// Live API implementation of [IBillingRepository] backed by
/// `Hyperlocal-Order-Service` (`/cart/*`, `/orders`),
/// `Hyperlocal-Inventory-Service`, and `Hyperlocal-Customer-Service`.
class ApiBillingRepository implements IBillingRepository {
  final ApiClient _apiClient;
  final IProductRepository _productRepository;
  final ICustomerRepository _customerRepository;
  final String? Function() _shopIdGetter;

  const ApiBillingRepository({
    required ApiClient apiClient,
    required IProductRepository productRepository,
    required ICustomerRepository customerRepository,
    required String? Function() shopIdGetter,
  })  : _apiClient = apiClient,
        _productRepository = productRepository,
        _customerRepository = customerRepository,
        _shopIdGetter = shopIdGetter;

  String _requireShopId() {
    final shopId = _shopIdGetter()?.trim() ?? '';
    if (shopId.isEmpty || shopId == 'string') {
      throw StateError('No active shop selected for POS billing operation.');
    }
    return shopId;
  }

  @override
  Future<String> initCartSession() async {
    final raw = await _apiClient.post('${ApiEndpoints.orderCart}/init');
    final map = ApiResponseParser.extractMap(raw);
    final sid = map?['session_id']?.toString().trim() ?? '';
    if (sid.isEmpty) {
      throw StateError('Backend did not return a valid cart session ID.');
    }
    return sid;
  }

  @override
  Future<void> syncCartAdd({
    required String sessionId,
    required CartItemModel item,
  }) async {
    if (sessionId.trim().isEmpty || item.inventoryId.trim().isEmpty) return;
    final shopId = _requireShopId();
    await _apiClient.post(
      '${ApiEndpoints.orderCart}/add',
      data: OrderDtoMapper.toCartReservePayload(
        sessionId: sessionId.trim(),
        shopId: shopId,
        item: item,
      ),
    );
  }

  @override
  Future<void> syncCartRemove({
    required String sessionId,
    required CartItemModel item,
  }) async {
    if (sessionId.trim().isEmpty || item.inventoryId.trim().isEmpty) return;
    await _apiClient.post(
      '${ApiEndpoints.orderCart}/remove',
      data: OrderDtoMapper.toCartRemovePayload(
        sessionId: sessionId.trim(),
        item: item,
      ),
    );
  }

  @override
  Future<void> cancelCartSession(String sessionId) async {
    if (sessionId.trim().isEmpty) return;
    try {
      await _apiClient.post(
        '${ApiEndpoints.orderCart}/cancel',
        data: {'session_id': sessionId.trim()},
      );
    } catch (_) {
      // Session cleanup on dispose should not disrupt navigation.
    }
  }

  CartItemModel _mapProductToCartItem(
    ProductModel product, {
    ProductVariantModel? variant,
  }) {
    final activeBatch = product.batches.cast<ProductBatchModel?>().firstWhere(
          (b) => b != null && b.currentQty > 0,
          orElse: () => product.batches.isNotEmpty ? product.batches.first : null,
        );
    final stock = variant?.stock ??
        (product.batchTracking && activeBatch != null
            ? activeBatch.currentQty
            : product.effectiveStock);
    final matchingSerials = product.serials
        .where(
          (s) =>
              s.status == SerialStatus.available &&
              (variant == null ||
                  s.variantId == null ||
                  s.variantId == variant.id) &&
              (activeBatch == null ||
                  s.batchId == null ||
                  s.batchId == activeBatch.id),
        )
        .toList();
    final serialIdMap = <String, String>{
      for (final s in product.serials)
        if (s.id.isNotEmpty && !s.id.startsWith('ser-')) s.serialNumber: s.id,
    };
    final isSerialTracked = product.serialTracking || matchingSerials.isNotEmpty;
    final initialSerials = isSerialTracked && matchingSerials.isNotEmpty
        ? [matchingSerials.first.serialNumber]
        : const <String>[];
    final sellingPrice = (variant != null && variant.sellingPrice > 0)
        ? variant.sellingPrice
        : product.sellingPrice;
    final maxStock = product.trackStock ? stock : null;

    return CartItemModel(
      id: '${product.id}_${variant?.id ?? 'base'}',
      inventoryId: product.id,
      name: product.name,
      code: (variant != null && variant.sku.isNotEmpty)
          ? variant.sku
          : (product.barcode.isNotEmpty ? product.barcode : product.sku),
      price: sellingPrice,
      mrp: variant?.mrp ?? product.mrp,
      costPrice: variant?.costPrice ?? product.costPrice,
      productDiscountPercent: product.discountPercent,
      gstRate: product.gstRate,
      variantId: variant?.id,
      variantName: variant?.displayName,
      batchId: activeBatch?.id,
      batchNumber: activeBatch?.batchNumber,
      expiryDate: activeBatch?.expDate,
      serialNumbers: initialSerials,
      serialIds: serialIdMap,
      isSerialTracked: isSerialTracked,
      unit: product.unitName,
      baseUnit: product.unitName,
      unitFactor: 1.0,
      basePrice: sellingPrice,
      baseMaxStock: maxStock,
      subUnits: product.subUnits,
      availableVariants: product.variants,
      availableBatches: product.batches,
      availableSerials: product.serials,
      hsnCode: product.hsnCode ?? '',
      maxStock: maxStock,
      isStockTracked: product.trackStock,
    );
  }

  @override
  Future<List<CartItemModel>> searchProducts(String query) async {
    final products = await _productRepository.getProducts(
      filter: ProductFilter(query: query.trim()),
    );
    final items = <CartItemModel>[];
    for (final p in products) {
      if (p.hasVariants && p.variants.isNotEmpty) {
        for (final v in p.variants) {
          items.add(_mapProductToCartItem(p, variant: v));
        }
      } else {
        items.add(_mapProductToCartItem(p));
      }
    }
    return items;
  }

  @override
  Future<CartItemModel?> getProductByBarcode(String barcode) async {
    final clean = barcode.trim().toLowerCase();
    if (clean.isEmpty) return null;
    final matches = await searchProducts(barcode);
    return matches.cast<CartItemModel?>().firstWhere(
          (item) => item != null && item.code.trim().toLowerCase() == clean,
          orElse: () => matches.isNotEmpty ? matches.first : null,
        );
  }

  @override
  Future<List<CustomerModel>> searchCustomers(String query) async {
    final list = await _customerRepository.getCustomers(query: query);
    final mapped = list.map(CustomerAdapter.toBillingModel).toList();
    final q = query.trim().toLowerCase();
    if (q.isEmpty || 'walk-in customer'.contains(q)) {
      return [CustomerModel.walkIn(), ...mapped];
    }
    return mapped;
  }

  @override
  Future<CustomerModel> createCustomer({
    required String name,
    required String phone,
    String? email,
    double creditLimit = 0.0,
  }) async {
    final created = await _customerRepository.createCustomer(
      cust.CustomerModel(
        id: '',
        name: name.trim(),
        phone: phone.trim(),
        email: email?.trim(),
        creditInfo: cust.CreditInfo(
          enabled: creditLimit > 0,
          limit: creditLimit,
          terms: '7_DAYS',
        ),
      ),
    );
    return CustomerAdapter.toBillingModel(created);
  }

  Future<void> _reserveCartItems({
    required String sessionId,
    required String shopId,
    required List<CartItemModel> items,
  }) async {
    await Future.wait(
      items.map(
        (item) => _apiClient.post(
          '${ApiEndpoints.orderCart}/add',
          data: OrderDtoMapper.toCartReservePayload(
            sessionId: sessionId,
            shopId: shopId,
            item: item,
          ),
        ),
      ),
    );
  }

  bool _isSessionError(Object err) {
    final msg = err.toString().toLowerCase();
    return msg.contains('cart session is invalid') ||
        msg.contains('cart is empty') ||
        msg.contains('session expired') ||
        msg.contains('cart session not found');
  }

  @override
  Future<SaleRecordModel> confirmOrder({
    required String sessionId,
    required List<CartItemModel> items,
    required BillTotals billTotals,
    required List<PaymentSplitModel> payments,
    CustomerModel? customer,
    String billingType = 'BILL',
    bool includeGst = true,
  }) async {
    if (items.isEmpty) {
      throw ArgumentError('Cannot confirm an empty cart.');
    }
    final shopId = _requireShopId();
    var activeSid = sessionId.trim().isNotEmpty
        ? sessionId.trim()
        : await initCartSession();

    await _reserveCartItems(
      sessionId: activeSid,
      shopId: shopId,
      items: items,
    );

    dynamic raw;
    try {
      raw = await _apiClient.post(
        ApiEndpoints.orders,
        data: OrderDtoMapper.toCreateOrderPayload(
          shopId: shopId,
          sessionId: activeSid,
          items: items,
          billTotals: billTotals,
          payments: payments,
          customer: customer,
          billingType: billingType,
          includeGst: includeGst,
        ),
      );
    } on ApiException catch (e) {
      if (!_isSessionError(e)) rethrow;
      // Mirror Billing.tsx session expiration recovery.
      activeSid = await initCartSession();
      await _reserveCartItems(
        sessionId: activeSid,
        shopId: shopId,
        items: items,
      );
      raw = await _apiClient.post(
        ApiEndpoints.orders,
        data: OrderDtoMapper.toCreateOrderPayload(
          shopId: shopId,
          sessionId: activeSid,
          items: items,
          billTotals: billTotals,
          payments: payments,
          customer: customer,
          billingType: billingType,
          includeGst: includeGst,
        ),
      );
    }

    final map = ApiResponseParser.extractMap(raw);
    if (map != null && (map['items'] is List || map['calculation_infos'] is Map)) {
      return OrderDtoMapper.fromBackendJson(
        map,
        fallbackCustomer: customer ?? CustomerModel.walkIn(),
      );
    }

    final orderId = map?['id']?.toString() ??
        map?['order_id']?.toString() ??
        'ord-${DateTime.now().millisecondsSinceEpoch}';
    final uiId = map?['ui_id']?.toString() ??
        'ORD-${DateTime.now().year}-${(DateTime.now().millisecondsSinceEpoch % 100000).toString().padLeft(5, '0')}';

    final paymentMap = <String, double>{};
    for (final p in payments) {
      if (p.amount > 0) {
        paymentMap[p.mode.apiKey] =
            (paymentMap[p.mode.apiKey] ?? 0.0) + p.amount;
      }
    }

    final saleItems = items.map((cartItem) {
      final lineCalc = billTotals.lines.cast<LineCalculationResult?>().firstWhere(
            (l) =>
                l != null &&
                (l.id == cartItem.id || l.inventoryId == cartItem.inventoryId),
            orElse: () => null,
          );
      final taxSplit = lineCalc == null
          ? PricingCalculator.calculateTaxSplit(
              cartItem.lineNetTotal,
              cartItem.gstRate,
            )
          : null;
      return SaleItemModel(
        id: 'item-${cartItem.id}',
        productId: cartItem.inventoryId,
        name: cartItem.name,
        barcode: cartItem.code,
        quantity: cartItem.qty,
        unitPrice: cartItem.price,
        mrp: cartItem.mrp,
        discountAmount: lineCalc != null
            ? (lineCalc.productDiscountAmount +
                lineCalc.lineDiscountAmount +
                lineCalc.billDiscountShare)
            : (cartItem.productDiscountAmount + cartItem.lineDiscountAmount),
        finalInclusive: lineCalc?.finalInclusive ?? cartItem.lineNetTotal,
        taxableValue: lineCalc?.taxableValue ?? taxSplit!.taxableValue,
        gstRate: lineCalc?.gstRate ?? cartItem.gstRate,
        gstAmount: lineCalc?.gstAmount ?? taxSplit!.gstAmount,
        variantId: cartItem.variantId,
        variantName: cartItem.variantName,
        batchId: cartItem.batchId,
        batchName: cartItem.batchNumber,
        expiryDate: cartItem.expiryDate,
        serialNumbers: cartItem.serialNumbers,
        serialIds: cartItem.serialIds,
        unit: cartItem.unit,
        hsnCode: cartItem.hsnCode,
      );
    }).toList();

    return SaleRecordModel(
      id: orderId,
      uiId: uiId,
      date: DateTime.now(),
      status: 'Completed',
      origin: 'OFFLINE',
      billingType: billingType.toUpperCase(),
      customer: customer ?? CustomerModel.walkIn(),
      items: saleItems,
      calculationInfos: billTotals,
      paymentInfos: paymentMap,
      additionalInfos: {
        'session_id': activeSid,
        'billing_type': billingType.toUpperCase(),
      },
    );
  }
}
