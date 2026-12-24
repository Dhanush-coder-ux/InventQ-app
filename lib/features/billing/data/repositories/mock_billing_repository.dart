import 'dart:async';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/pricing_calculator.dart';
import '../models/cart_item_model.dart';
import '../models/customer_model.dart';
import '../models/payment_split_model.dart';
import '../../../sales/data/models/sale_record_model.dart';
import '../../../sales/data/repositories/mock_sales_repository.dart';
import '../../../inventory/data/repositories/inventory_repository.dart';
import '../../../inventory/data/models/stock_adjustment_model.dart';
import '../../../customers/data/adapters/customer_adapter.dart';
import '../../../customers/data/models/customer_model.dart' as cust;
import '../../../customers/data/repositories/customer_repository.dart';
import 'billing_repository.dart';

class MockBillingRepository implements IBillingRepository {
  final Ref _ref;
  final _random = Random();

  String _genId() => '${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(99999)}';

  // In-memory catalog of products available for POS billing
  final List<CartItemModel> _catalog = [];

  // In-memory customer directory
  final List<CustomerModel> _customers = [];

  MockBillingRepository(this._ref) {
    _seedCatalog();
    _seedCustomers();
  }

  void _seedCatalog() {
    final now = DateTime.now();

    _catalog.addAll([
      const CartItemModel(
        id: 'pos-item-001',
        inventoryId: 'prod-001',
        name: 'Tata Salt 1kg (Vacuum Evaporated)',
        code: '8901030381001',
        price: 28.0,
        mrp: 30.0,
        costPrice: 20.0,
        gstRate: 0.0,
        hsnCode: '2501',
        unit: 'pkt',
        maxStock: 85.0,
        isStockTracked: true,
      ),
      const CartItemModel(
        id: 'pos-item-002',
        inventoryId: 'prod-002',
        name: 'Fortune Sunlite Refined Sunflower Oil 1L',
        code: '8906007281002',
        price: 165.0,
        mrp: 180.0,
        costPrice: 135.0,
        productDiscountPercent: 5.0,
        gstRate: 5.0,
        hsnCode: '1512',
        unit: 'pouch',
        maxStock: 25.0,
        isStockTracked: true,
      ),
      CartItemModel(
        id: 'pos-item-003',
        inventoryId: 'prod-003',
        name: 'Dolo 650mg Paracetamol Tablets (15 Tabs)',
        code: '8901148211003',
        price: 34.0,
        mrp: 35.0,
        costPrice: 22.0,
        gstRate: 12.0,
        hsnCode: '3004',
        unit: 'strip',
        batchId: 'batch-003-a',
        batchNumber: 'DL-2024-08A',
        expiryDate: now.add(const Duration(days: 420)),
        maxStock: 180.0,
        isStockTracked: true,
      ),
      const CartItemModel(
        id: 'pos-item-004',
        inventoryId: 'prod-004',
        name: "Men's Cotton Oxford Slim Fit Shirt",
        code: '8904005111004',
        price: 1299.0,
        mrp: 1999.0,
        costPrice: 650.0,
        productDiscountPercent: 10.0,
        gstRate: 5.0,
        hsnCode: '6205',
        unit: 'pcs',
        variantId: 'var-004-bl-m',
        variantName: 'Color: Navy Blue / Size: M',
        maxStock: 14.0,
        isStockTracked: true,
      ),
      const CartItemModel(
        id: 'pos-item-005',
        inventoryId: 'prod-005',
        name: 'Samsung Galaxy S24 Ultra 5G (12GB/256GB)',
        code: '8806095011005',
        price: 129999.0,
        mrp: 134999.0,
        costPrice: 112000.0,
        gstRate: 18.0,
        hsnCode: '8517',
        unit: 'pcs',
        serialNumbers: ['SN-S24U-990142'],
        serialIds: {'SN-S24U-990142': 'uuid-ser-990142'},
        isSerialTracked: true,
        maxStock: 3.0,
        isStockTracked: true,
      ),
      const CartItemModel(
        id: 'pos-item-006',
        inventoryId: 'prod-006',
        name: 'India Gate Basmati Rice Classic 5kg',
        code: '8901452011006',
        price: 540.0,
        mrp: 620.0,
        costPrice: 420.0,
        gstRate: 0.0,
        hsnCode: '1006',
        unit: 'bag',
        maxStock: 42.0,
        isStockTracked: true,
      ),
      const CartItemModel(
        id: 'pos-item-007',
        inventoryId: 'prod-007',
        name: 'Aashirvaad Shudh Chakki Atta 10kg',
        code: '8901030011007',
        price: 460.0,
        mrp: 510.0,
        costPrice: 380.0,
        gstRate: 0.0,
        hsnCode: '1101',
        unit: 'bag',
        maxStock: 60.0,
        isStockTracked: true,
      ),
    ]);
  }

  void _seedCustomers() {
    _customers.addAll([
      CustomerModel.walkIn(),
      const CustomerModel(
        id: 'cust-101',
        uiId: 'CUST-101',
        name: 'Rahul Sharma',
        phone: '9876543210',
        email: 'rahul.sharma@example.com',
        outstanding: 4500.0,
        creditLimit: 25000.0,
        totalSpent: 48900.0,
      ),
      const CustomerModel(
        id: 'cust-102',
        uiId: 'CUST-102',
        name: 'Priya Patel',
        phone: '9845012345',
        email: 'priya.patel@example.com',
        outstanding: 9800.0,
        creditLimit: 10000.0,
        totalSpent: 31200.0,
      ),
      const CustomerModel(
        id: 'cust-103',
        uiId: 'CUST-103',
        name: 'Vikram Singh',
        phone: '9711223344',
        email: 'vikram.singh@example.com',
        outstanding: 0.0,
        creditLimit: 50000.0,
        totalSpent: 86400.0,
      ),
      const CustomerModel(
        id: 'cust-104',
        uiId: 'CUST-104',
        name: 'Ananya Roy',
        phone: '9123456789',
        email: 'ananya.roy@example.com',
        outstanding: 1500.0,
        creditLimit: 5000.0,
        totalSpent: 14200.0,
      ),
    ]);
  }

  final Map<String, Map<String, CartItemModel>> _sessionReservations = {};

  @override
  Future<String> initCartSession() async {
    await Future.delayed(const Duration(milliseconds: 30));
    final sid = 'cart-sess-${_genId().substring(0, 8)}';
    _sessionReservations[sid] = {};
    return sid;
  }

  @override
  Future<void> syncCartAdd({
    required String sessionId,
    required CartItemModel item,
  }) async {
    if (sessionId.trim().isEmpty) return;
    _sessionReservations.putIfAbsent(sessionId, () => {})[item.id] = item;
  }

  @override
  Future<void> syncCartRemove({
    required String sessionId,
    required CartItemModel item,
  }) async {
    _sessionReservations[sessionId]?.remove(item.id);
  }

  @override
  Future<void> cancelCartSession(String sessionId) async {
    await Future.delayed(const Duration(milliseconds: 10));
    _sessionReservations.remove(sessionId);
  }

  Map<String, CartItemModel> getReservedItems(String sessionId) =>
      Map.unmodifiable(_sessionReservations[sessionId] ?? const {});

  @override
  Future<List<CartItemModel>> searchProducts(String query) async {
    await Future.delayed(const Duration(milliseconds: 30));
    if (query.trim().isEmpty) return _catalog;
    final q = query.toLowerCase().trim();
    return _catalog.where((item) {
      return item.name.toLowerCase().contains(q) ||
          item.code.toLowerCase().contains(q) ||
          (item.variantName?.toLowerCase().contains(q) ?? false) ||
          (item.batchNumber?.toLowerCase().contains(q) ?? false) ||
          item.serialNumbers.any((s) => s.toLowerCase().contains(q));
    }).toList();
  }

  @override
  Future<CartItemModel?> getProductByBarcode(String barcode) async {
    await Future.delayed(const Duration(milliseconds: 20));
    final trimmed = barcode.trim().toLowerCase();
    try {
      return _catalog.firstWhere((item) =>
          item.code.toLowerCase() == trimmed ||
          item.serialNumbers.any((s) => s.toLowerCase() == trimmed));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<CustomerModel>> searchCustomers(String query) async {
    final custRepo = _ref.read(customerRepositoryProvider);
    final results = await custRepo.getCustomers(query: query);
    return results
        .where((c) => c.isActive)
        .map(CustomerAdapter.toBillingModel)
        .toList();
  }

  @override
  Future<CustomerModel> createCustomer({
    required String name,
    required String phone,
    required String city,
    String? email,
    double creditLimit = 0.0,
  }) async {
    final custRepo = _ref.read(customerRepositoryProvider);
    final created = await custRepo.createCustomer(
      cust.CustomerModel(
        id: '',
        name: name.trim(),
        phone: phone.trim(),
        email: email,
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
    await Future.delayed(const Duration(milliseconds: 60));

    final now = DateTime.now();
    final salesRepo = _ref.read(mockSalesRepositoryProvider);
    final nextNumber = (await salesRepo.getSales()).length + 1;
    final orderUiId = 'ORD-2026-${(1000 + nextNumber).toString()}';

    // Map cart items to sale items
    final saleItems = items.map((cartItem) {
      LineCalculationResult lineCalc;
      try {
        lineCalc = billTotals.lines.firstWhere(
          (l) => l.id == cartItem.id || l.inventoryId == cartItem.inventoryId,
        );
      } catch (_) {
        final effectiveGst = includeGst ? cartItem.gstRate : 0.0;
        final taxSplit = PricingCalculator.calculateTaxSplit(cartItem.lineNetTotal, effectiveGst);
        lineCalc = LineCalculationResult(
          id: cartItem.id,
          inventoryId: cartItem.inventoryId,
          name: cartItem.name,
          code: cartItem.code,
          qty: cartItem.qty,
          sellingPrice: cartItem.price,
          productDiscountAmount: cartItem.productDiscountAmount,
          lineDiscountAmount: cartItem.lineDiscountAmount,
          billDiscountShare: 0.0,
          finalInclusive: cartItem.lineNetTotal,
          taxableValue: taxSplit.taxableValue,
          gstRate: effectiveGst,
          gstAmount: taxSplit.gstAmount,
          cgst: taxSplit.cgst,
          sgst: taxSplit.sgst,
        );
      }

      return SaleItemModel(
        id: _genId(),
        productId: cartItem.inventoryId,
        name: cartItem.name,
        barcode: cartItem.code,
        quantity: cartItem.qty,
        unitPrice: cartItem.price,
        mrp: cartItem.mrp,
        discountAmount: lineCalc.productDiscountAmount + lineCalc.lineDiscountAmount + lineCalc.billDiscountShare,
        finalInclusive: lineCalc.finalInclusive,
        taxableValue: lineCalc.taxableValue,
        gstRate: lineCalc.gstRate,
        gstAmount: lineCalc.gstAmount,
        variantId: cartItem.variantId,
        variantName: cartItem.variantName,
        batchId: cartItem.batchId,
        batchName: cartItem.batchNumber,
        expiryDate: cartItem.expiryDate,
        serialNumbers: cartItem.serialNumbers,
        unit: cartItem.unit,
        hsnCode: cartItem.hsnCode,
      );
    }).toList();

    // Payment map
    final paymentMap = <String, double>{};
    for (final p in payments) {
      paymentMap[p.mode.apiKey] = (paymentMap[p.mode.apiKey] ?? 0.0) + p.amount;
    }

    // Update customer outstanding if on credit
    if (customer != null && !customer.isWalkIn && paymentMap.containsKey('ON_CREDIT')) {
      final creditAmount = paymentMap['ON_CREDIT']!;
      final nonCreditPaid = (billTotals.payable - creditAmount).clamp(0.0, double.infinity);
      await _ref.read(customerRepositoryProvider).recordCreditSale(
            customerId: customer.id,
            orderId: 'ord-${now.millisecondsSinceEpoch}',
            invoiceNo: orderUiId,
            creditAmount: creditAmount,
            totalAmount: billTotals.payable,
            paidAmount: nonCreditPaid,
            notes: 'Billed (On Credit) for order $orderUiId',
          );
    }

    // Decrement stock in Inventory
    final invRepo = _ref.read(inventoryRepositoryProvider);
    for (final item in items) {
      if (item.isStockTracked) {
        invRepo.submitStockAdjustment(
          StockAdjustmentSubmission(
            id: 'adj-${_genId()}',
            date: DateTime.now(),
            notes: 'POS Sale: $orderUiId',
            items: [
              StockAdjustmentItem(
                productId: item.inventoryId,
                productName: item.name,
                variantId: item.variantId,
                variantName: item.variantName,
                batchId: item.batchId,
                batchName: item.batchNumber,
                type: StockAdjustmentType.decrement,
                quantity: item.qty,
                reason: StockAdjustmentReason.stockCorrection,
                notes: 'POS Sale: $orderUiId',
                serialNumbers: item.serialNumbers,
                currentStock: item.maxStock ?? 0.0,
              ),
            ],
          ),
        ).catchError((_) {});
      }
    }

    final saleRecord = SaleRecordModel(
      id: _genId(),
      uiId: orderUiId,
      date: now,
      status: 'Completed',
      origin: 'OFFLINE',
      billingType: billingType,
      customer: customer ?? CustomerModel.walkIn(),
      items: saleItems,
      calculationInfos: billTotals,
      paymentInfos: paymentMap,
      additionalInfos: {
        'session_id': sessionId,
        'billing_type': billingType,
      },
    );

    // Save to sales repository
    salesRepo.addSaleRecord(saleRecord);

    return saleRecord;
  }
}

final mockBillingRepositoryProvider = Provider<MockBillingRepository>((ref) {
  return MockBillingRepository(ref);
});
