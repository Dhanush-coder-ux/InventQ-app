import 'package:dio/dio.dart';
import '../../../../core/utils/pricing_calculator.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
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
/// InventQ Order Service (`/orders/carts/*`, `/orders/*`),
/// `Hyperlocal-Inventory-Service`, and `Hyperlocal-Customer-Service`.
class ApiBillingRepository implements IBillingRepository {
  final Map<String, String> _checkoutKeys = {};
  final Map<String, String> _cartShops = {};
  final ApiClient _apiClient;
  final IProductRepository _productRepository;
  final ICustomerRepository _customerRepository;
  final String? Function() _shopIdGetter;

  ApiBillingRepository({
    required ApiClient apiClient,
    required IProductRepository productRepository,
    required ICustomerRepository customerRepository,
    required String? Function() shopIdGetter,
  }) : _apiClient = apiClient,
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
    final shopId = _requireShopId();
    final raw = await _apiClient.post(
      ApiEndpoints.orderCarts,
      data: {'shop_id': shopId, 'channel': 'OFFLINE'},
    );
    final map = ApiResponseParser.extractMap(raw);
    final sid = (map?['cart_id'] ?? map?['id'])?.toString().trim() ?? '';
    if (sid.isEmpty) {
      throw StateError('Backend did not return a valid cart session ID.');
    }
    _cartShops[sid] = shopId;
    return sid;
  }

  @override
  Future<void> syncCartAdd({
    required String sessionId,
    required CartItemModel item,
  }) async {
    if (sessionId.trim().isEmpty || item.inventoryId.trim().isEmpty) return;
    final shopId = _requireShopId();
    _checkoutKeys.remove(sessionId.trim());
    await _apiClient.put(
      ApiEndpoints.orderCartItems(sessionId.trim()),
      queryParameters: {'shop_id': shopId},
      data: _cartItemPayload(item),
    );
  }

  @override
  Future<void> syncCartRemove({
    required String sessionId,
    required CartItemModel item,
  }) async {
    if (sessionId.trim().isEmpty || item.inventoryId.trim().isEmpty) return;
    _checkoutKeys.remove(sessionId.trim());
    await _apiClient.put(
      ApiEndpoints.orderCartItems(sessionId.trim()),
      queryParameters: {'shop_id': _requireShopId()},
      data: {
        'product_id': item.inventoryId,
        if (item.variantId?.isNotEmpty == true) 'variant_id': item.variantId,
        'qty': 0,
      },
    );
  }

  @override
  Future<void> cancelCartSession(String sessionId) async {
    if (sessionId.trim().isEmpty) return;
    // Cart sessions expire by server TTL; the backend exposes no cancel route.
    _checkoutKeys.remove(sessionId.trim());
    _cartShops.remove(sessionId.trim());
  }

  Map<String, dynamic> _cartItemPayload(CartItemModel item) {
    if (item.qty <= 0) {
      throw ArgumentError(
        'Order Service requires a positive quantity for ${item.name}.',
      );
    }
    final serials = item.serialNumbers
        .where((s) => s.trim().isNotEmpty)
        .toList();
    if (item.isSerialTracked &&
        (item.qty != item.qty.roundToDouble() ||
            serials.length != item.qty.round())) {
      throw ArgumentError(
        'Select ${item.qty.round()} serial numbers for ${item.name}.',
      );
    }
    // Flutter stores unitFactor as base-units-per-sub-unit (e.g. 0.001 for 'g'),
    // while Order Service expects sub-units-per-base-unit (e.g. 1000 for 'g').
    final backendUnitFactor = item.unitFactor > 0
        ? ((1.0 / item.unitFactor) * 1000000).round() / 1000000.0
        : 1.0;
    return {
      'product_id': item.inventoryId,
      if (item.variantId?.isNotEmpty == true) 'variant_id': item.variantId,
      if (item.batchNumber?.isNotEmpty == true) 'batch_name': item.batchNumber,
      'serial_numbers': serials,
      'qty': item.qty % 1 == 0 ? item.qty.round() : item.qty,
      if (item.unit.trim().isNotEmpty) 'unit': item.unit.trim(),
      'unit_factor': backendUnitFactor,
      'discount_enabled': !item.sellAtMrp && item.productDiscountEnabled,
      'sell_at_mrp': item.sellAtMrp,
      'expected_unit_price': item.qty <= 0
          ? item.price
          : (item.baseTotal - item.productDiscountAmount) / item.qty,
      'expected_discount_per_unit': item.qty <= 0
          ? 0.0
          : item.productDiscountAmount / item.qty,
      'expected_discount_amount': item.productDiscountAmount,
      'expected_line_total': item.lineNetTotal,
      if (item.lineDiscountValue > 0)
        'line_discount_mode': item.lineDiscountMode == DiscountMode.percentage
            ? 'PERCENT'
            : 'AMOUNT',
      'line_discount_value': item.lineDiscountValue,
    };
  }

  CartItemModel _mapProductToCartItem(
    ProductModel product, {
    ProductVariantModel? variant,
  }) {
    final activeBatch = product.batches.cast<ProductBatchModel?>().firstWhere(
      (b) => b != null && b.currentQty > 0,
      orElse: () => product.batches.isNotEmpty ? product.batches.first : null,
    );
    final stock =
        variant?.stock ??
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
    final isSerialTracked =
        product.serialTracking || matchingSerials.isNotEmpty;
    final initialSerials = isSerialTracked && matchingSerials.isNotEmpty
        ? [matchingSerials.first.serialNumber]
        : const <String>[];
    final sellingPrice = (variant != null && variant.sellingPrice > 0)
        ? variant.sellingPrice
        : product.sellingPrice;
    final resolvedDiscountPct = product.discountType == 'price'
        ? (sellingPrice > 0 && product.discountAmount > 0
              ? (product.discountAmount.clamp(0.0, sellingPrice) /
                        sellingPrice) *
                    100.0
              : 0.0)
        : product.discountPercent;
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
      productDiscountPercent: resolvedDiscountPct,
      productDiscountEnabled: true,
      sellAtMrp: false,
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
    // Block selecting inactive customers in Billing (matches React)
    final mapped = list
        .where((c) => c.isActive)
        .map(CustomerAdapter.toBillingModel)
        .toList();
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
    required String city,
    String? email,
    double creditLimit = 0.0,
  }) async {
    final created = await _customerRepository.createCustomer(
      cust.CustomerModel(
        id: '',
        name: name.trim(),
        phone: phone.trim(),
        email: email?.trim(),
        address: cust.CustomerAddress(city: city.trim()),
        creditInfo: cust.CreditInfo(
          enabled: creditLimit > 0,
          limit: creditLimit,
          terms: '7_DAYS',
        ),
      ),
    );
    return CustomerAdapter.toBillingModel(created);
  }

  Future<void> _syncCartItems({
    required String sessionId,
    required String shopId,
    required List<CartItemModel> items,
  }) async {
    for (final item in items) {
      await _apiClient.put(
        ApiEndpoints.orderCartItems(sessionId),
        queryParameters: {'shop_id': shopId},
        data: _cartItemPayload(item),
      );
    }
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
    final activeSid = sessionId.trim().isNotEmpty
        ? sessionId.trim()
        : await initCartSession();

    final actualShop = _cartShops[activeSid] ?? shopId;
    if (actualShop != shopId) {
      throw StateError(
        'Cart belongs to a different active shop. Start a new bill.',
      );
    }
    // A successful checkout consumes the cart. Replay an uncertain checkout
    // directly so the backend can return its cached response.
    if (!_checkoutKeys.containsKey(activeSid)) {
      await _syncCartItems(sessionId: activeSid, shopId: shopId, items: items);
    }
    final idemKey = _checkoutKeys.putIfAbsent(
      activeSid,
      () => 'pos-${DateTime.now().microsecondsSinceEpoch}-$activeSid',
    );
    final customerId = customer != null && !customer.isWalkIn
        ? customer.id
        : null;
    final paidSplits = payments
        .where((p) => p.amount > 0 && p.mode != PaymentMode.credit)
        .map((p) => {'payment_method': p.mode.apiKey, 'amount': p.amount})
        .toList();
    final roundAmount = billTotals.roundOff.abs();
    final dynamic raw;
    try {
      raw = await _apiClient.post(
        ApiEndpoints.orderCartCheckout(activeSid),
        queryParameters: {'shop_id': shopId},
        options: Options(headers: {'X-Idempotency-Key': idemKey}),
        data: {
          if (customerId != null && customerId.isNotEmpty)
            'customer_id': customerId,
          'round_off_type': roundAmount == 0
              ? 'NONE'
              : (billTotals.roundOff >= 0 ? '+' : '-'),
          'round_off_amount': roundAmount,
          'bill_discount_mode': 'AMOUNT',
          'bill_discount_value': billTotals.billDiscountTotal,
          'expected_subtotal': billTotals.subtotal,
          'expected_discount_amount': billTotals.totalDiscountGiven,
          'expected_final_amount': billTotals.payable,
          // An explicit empty list means a registered customer bought on credit.
          // Null asks the service to apply its default full CASH settlement.
          'payment_splits': payments.isEmpty ? null : paidSplits,
          'note': billingType == 'INVOICE' ? 'POS Tax Invoice' : 'POS Bill',
        },
      );
    } on ApiException catch (error) {
      if (error.statusCode == 422) {
        _checkoutKeys.remove(activeSid);
      }
      rethrow;
    }

    final map = ApiResponseParser.extractMap(raw);
    if (map != null &&
        (map['items'] is List ||
            map['id'] != null ||
            map['order_id'] != null)) {
      final unitsByLine = {
        for (final item in items)
          (item.inventoryId, item.variantId, item.batchNumber): item.unit,
      };
      final namesByProductId = {
        for (final item in items)
          if (item.inventoryId.trim().isNotEmpty && item.name.trim().isNotEmpty)
            item.inventoryId: item.name.trim(),
      };
      return OrderDtoMapper.fromBackendJson(
        map,
        fallbackCustomer: customer ?? CustomerModel.walkIn(),
        fallbackItemUnit: (productId, variantId, batchName) =>
            unitsByLine[(productId, variantId, batchName)],
        fallbackItemName: (productId) => namesByProductId[productId],
      ).copyWith(billingType: billingType);
    }

    throw StateError('Order Service checkout returned no order.');
  }
}
