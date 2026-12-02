import 'dart:async';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/pricing_calculator.dart';
import '../models/sale_record_model.dart';
import '../models/sales_filter_model.dart';
import '../models/return_request_model.dart';
import '../../../billing/data/models/customer_model.dart';
import '../../../billing/data/models/payment_split_model.dart';
import '../../../inventory/data/repositories/inventory_repository.dart';
import '../../../inventory/data/models/stock_adjustment_model.dart';
import 'sales_repository.dart';

class MockSalesRepository implements ISalesRepository {
  final Ref _ref;
  final List<SaleRecordModel> _sales = [];
  final _random = Random();

  String _genId() => '${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(99999)}';

  MockSalesRepository(this._ref) {
    _seedSales();
  }

  void _seedSales() {
    final now = DateTime.now();

    // ORD-1001: Completed Cash POS Bill
    _sales.add(
      SaleRecordModel(
        id: 'ord-uuid-1001',
        uiId: 'ORD-2026-1001',
        date: now.subtract(const Duration(hours: 3)),
        status: 'Completed',
        origin: 'OFFLINE',
        billingType: 'BILL',
        customer: CustomerModel.walkIn(),
        items: const [
          SaleItemModel(
            id: 'item-1001-1',
            productId: 'prod-001',
            name: 'Tata Salt 1kg (Vacuum Evaporated)',
            barcode: '8901030381001',
            quantity: 2.0,
            unitPrice: 28.0,
            mrp: 30.0,
            discountAmount: 0.0,
            finalInclusive: 56.0,
            taxableValue: 56.0,
            gstRate: 0.0,
            gstAmount: 0.0,
            unit: 'pkt',
            hsnCode: '2501',
          ),
          SaleItemModel(
            id: 'item-1001-2',
            productId: 'prod-002',
            name: 'Fortune Sunlite Refined Sunflower Oil 1L',
            barcode: '8906007281002',
            quantity: 1.0,
            unitPrice: 165.0,
            mrp: 180.0,
            discountAmount: 8.25,
            finalInclusive: 156.75,
            taxableValue: 149.29,
            gstRate: 5.0,
            gstAmount: 7.46,
            unit: 'pouch',
            hsnCode: '1512',
          ),
        ],
        calculationInfos: const BillTotals(
          baseSubtotal: 221.0,
          subtotal: 221.0,
          productDiscountTotal: 8.25,
          lineDiscountTotal: 0.0,
          billDiscountTotal: 0.0,
          totalDiscountGiven: 8.25,
          totalTaxable: 205.29,
          totalGst: 7.46,
          gross: 212.75,
          roundOff: 0.25,
          payable: 213.0,
          totalMrp: 240.0,
          totalSavings: 27.0,
          totalQty: 3.0,
          taxGroups: [
            TaxGroupBreakdown(
              rate: 0.0,
              taxable: 56.0,
              gstAmount: 0.0,
              cgst: 0.0,
              sgst: 0.0,
            ),
            TaxGroupBreakdown(
              rate: 5.0,
              taxable: 149.29,
              gstAmount: 7.46,
              cgst: 3.73,
              sgst: 3.73,
            ),
          ],
        ),
        paymentInfos: const {'CASH': 213.0},
      ),
    );

    // ORD-1002: GST Tax Invoice for Rahul Sharma with UPI
    _sales.add(
      SaleRecordModel(
        id: 'ord-uuid-1002',
        uiId: 'ORD-2026-1002',
        date: now.subtract(const Duration(hours: 6)),
        status: 'Completed',
        origin: 'OFFLINE',
        billingType: 'INVOICE',
        customer: const CustomerModel(
          id: 'cust-101',
          uiId: 'CUST-101',
          name: 'Rahul Sharma',
          phone: '9876543210',
          email: 'rahul.sharma@example.com',
          outstanding: 4500.0,
          creditLimit: 25000.0,
          totalSpent: 48900.0,
        ),
        items: const [
          SaleItemModel(
            id: 'item-1002-1',
            productId: 'prod-004',
            name: "Men's Cotton Oxford Slim Fit Shirt",
            barcode: '8904005111004',
            quantity: 2.0,
            unitPrice: 1299.0,
            mrp: 1999.0,
            discountAmount: 259.80,
            finalInclusive: 2338.20,
            taxableValue: 2226.86,
            gstRate: 5.0,
            gstAmount: 111.34,
            variantId: 'var-004-bl-m',
            variantName: 'Color: Navy Blue / Size: M',
            unit: 'pcs',
            hsnCode: '6205',
          ),
          SaleItemModel(
            id: 'item-1002-2',
            productId: 'prod-006',
            name: 'India Gate Basmati Rice Classic 5kg',
            barcode: '8901452011006',
            quantity: 1.0,
            unitPrice: 540.0,
            mrp: 620.0,
            discountAmount: 0.0,
            finalInclusive: 540.0,
            taxableValue: 540.0,
            gstRate: 0.0,
            gstAmount: 0.0,
            unit: 'bag',
            hsnCode: '1006',
          ),
        ],
        calculationInfos: const BillTotals(
          baseSubtotal: 3138.0,
          subtotal: 3138.0,
          productDiscountTotal: 259.80,
          lineDiscountTotal: 0.0,
          billDiscountTotal: 0.0,
          totalDiscountGiven: 259.80,
          totalTaxable: 2766.86,
          totalGst: 111.34,
          gross: 2878.20,
          roundOff: -0.20,
          payable: 2878.0,
          totalMrp: 4618.0,
          totalSavings: 1740.0,
          totalQty: 3.0,
          taxGroups: [
            TaxGroupBreakdown(
              rate: 0.0,
              taxable: 540.0,
              gstAmount: 0.0,
              cgst: 0.0,
              sgst: 0.0,
            ),
            TaxGroupBreakdown(
              rate: 5.0,
              taxable: 2226.86,
              gstAmount: 111.34,
              cgst: 55.67,
              sgst: 55.67,
            ),
          ],
        ),
        paymentInfos: const {'UPI': 2878.0},
      ),
    );

    // ORD-1003: High Value Split Tender (Card + On Credit)
    _sales.add(
      SaleRecordModel(
        id: 'ord-uuid-1003',
        uiId: 'ORD-2026-1003',
        date: now.subtract(const Duration(days: 1, hours: 2)),
        status: 'Completed',
        origin: 'OFFLINE',
        billingType: 'INVOICE',
        customer: const CustomerModel(
          id: 'cust-103',
          uiId: 'CUST-103',
          name: 'Vikram Singh',
          phone: '9711223344',
          email: 'vikram.singh@example.com',
          outstanding: 0.0,
          creditLimit: 50000.0,
          totalSpent: 86400.0,
        ),
        items: const [
          SaleItemModel(
            id: 'item-1003-1',
            productId: 'prod-005',
            name: 'Samsung Galaxy S24 Ultra 5G (12GB/256GB)',
            barcode: '8806095011005',
            quantity: 1.0,
            unitPrice: 129999.0,
            mrp: 134999.0,
            discountAmount: 4999.0,
            finalInclusive: 125000.0,
            taxableValue: 105932.20,
            gstRate: 18.0,
            gstAmount: 19067.80,
            serialNumbers: ['SN-S24U-990142'],
            unit: 'pcs',
            hsnCode: '8517',
          ),
        ],
        calculationInfos: const BillTotals(
          baseSubtotal: 129999.0,
          subtotal: 129999.0,
          productDiscountTotal: 0.0,
          lineDiscountTotal: 4999.0,
          billDiscountTotal: 0.0,
          totalDiscountGiven: 4999.0,
          totalTaxable: 105932.20,
          totalGst: 19067.80,
          gross: 125000.0,
          roundOff: 0.0,
          payable: 125000.0,
          totalMrp: 134999.0,
          totalSavings: 9999.0,
          totalQty: 1.0,
          taxGroups: [
            TaxGroupBreakdown(
              rate: 18.0,
              taxable: 105932.20,
              gstAmount: 19067.80,
              cgst: 9533.90,
              sgst: 9533.90,
            ),
          ],
        ),
        paymentInfos: const {
          'CARD': 100000.0,
          'ON_CREDIT': 25000.0,
        },
      ),
    );

    // ORD-1004: Online Delivery Order
    _sales.add(
      SaleRecordModel(
        id: 'ord-uuid-1004',
        uiId: 'ORD-2026-1004',
        date: now.subtract(const Duration(days: 2)),
        status: 'Completed',
        origin: 'ONLINE',
        billingType: 'INVOICE',
        customer: const CustomerModel(
          id: 'cust-102',
          uiId: 'CUST-102',
          name: 'Priya Patel',
          phone: '9845012345',
          email: 'priya.patel@example.com',
          outstanding: 9800.0,
          creditLimit: 10000.0,
          totalSpent: 31200.0,
        ),
        items: const [
          SaleItemModel(
            id: 'item-1004-1',
            productId: 'prod-007',
            name: 'Aashirvaad Shudh Chakki Atta 10kg',
            barcode: '8901030011007',
            quantity: 2.0,
            unitPrice: 460.0,
            mrp: 510.0,
            discountAmount: 0.0,
            finalInclusive: 920.0,
            taxableValue: 920.0,
            gstRate: 0.0,
            gstAmount: 0.0,
            unit: 'bag',
            hsnCode: '1101',
          ),
        ],
        calculationInfos: const BillTotals(
          baseSubtotal: 920.0,
          subtotal: 920.0,
          productDiscountTotal: 0.0,
          lineDiscountTotal: 0.0,
          billDiscountTotal: 0.0,
          totalDiscountGiven: 0.0,
          totalTaxable: 920.0,
          totalGst: 0.0,
          gross: 920.0,
          roundOff: 0.0,
          payable: 920.0,
          totalMrp: 1020.0,
          totalSavings: 100.0,
          totalQty: 2.0,
          taxGroups: [
            TaxGroupBreakdown(
              rate: 0.0,
              taxable: 920.0,
              gstAmount: 0.0,
              cgst: 0.0,
              sgst: 0.0,
            ),
          ],
        ),
        paymentInfos: const {'UPI': 920.0},
      ),
    );
  }

  void addSaleRecord(SaleRecordModel record) {
    _sales.insert(0, record);
  }

  @override
  Future<List<SaleRecordModel>> getSales({
    SalesFilterModel? filters,
    int limit = 200,
  }) async {
    await Future.delayed(const Duration(milliseconds: 40));
    var result = List<SaleRecordModel>.from(_sales);

    if (filters != null) {
      if (filters.searchQuery.trim().isNotEmpty) {
        final q = filters.searchQuery.toLowerCase().trim();
        result = result.where((s) {
          final customerName = s.customer?.name.toLowerCase() ?? '';
          final customerPhone = s.customer?.phone ?? '';
          return s.uiId.toLowerCase().contains(q) ||
              customerName.contains(q) ||
              customerPhone.contains(q) ||
              s.items.any((i) => i.name.toLowerCase().contains(q) || i.barcode.contains(q));
        }).toList();
      }

      if (filters.origin != null && filters.origin!.isNotEmpty) {
        result = result.where((s) => s.origin.toUpperCase() == filters.origin!.toUpperCase()).toList();
      }

      if (filters.paymentMethod != null && filters.paymentMethod!.isNotEmpty) {
        final pTarget = filters.paymentMethod!.toUpperCase();
        result = result.where((s) {
          return s.paymentInfos.keys.any((k) => k.toUpperCase() == pTarget);
        }).toList();
      }

      if (filters.status != null && filters.status!.isNotEmpty) {
        result = result.where((s) => s.status.toLowerCase() == filters.status!.toLowerCase()).toList();
      }
    }

    return result;
  }

  @override
  Future<SaleRecordModel?> getSaleById(String id) async {
    await Future.delayed(const Duration(milliseconds: 20));
    try {
      return _sales.firstWhere((s) => s.id == id || s.uiId == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Map<String, dynamic>> getSalesKpis() async {
    await Future.delayed(const Duration(milliseconds: 20));
    final completedSales = _sales.where((s) => s.status == 'Completed').toList();
    final totalRevenue = completedSales.fold(0.0, (sum, s) => sum + s.calculationInfos.payable);
    final offlineCount = completedSales.where((s) => s.origin == 'OFFLINE').length;
    final onlineCount = completedSales.where((s) => s.origin == 'ONLINE').length;
    final totalDiscounts = completedSales.fold(0.0, (sum, s) => sum + s.calculationInfos.totalDiscountGiven);
    final aov = completedSales.isNotEmpty ? totalRevenue / completedSales.length : 0.0;

    return {
      'total_revenue': totalRevenue,
      'offline_orders': offlineCount,
      'online_orders': onlineCount,
      'average_order_value': aov,
      'total_discount_given': totalDiscounts,
      'total_orders': completedSales.length,
    };
  }

  @override
  Future<SaleRecordModel> processReturn(ReturnRequestModel request) async {
    await Future.delayed(const Duration(milliseconds: 80));

    if (request.items.where((i) => i.returnQty > 0).isEmpty) {
      throw ArgumentError('Select at least one item to return.');
    }
    if (request.mode == ReturnMode.exchange && request.replacementItems.isEmpty) {
      throw ArgumentError('Replacement items cannot be empty for an exchange.');
    }

    final idx = _sales.indexWhere((s) => s.id == request.orderId || s.uiId == request.orderId);
    if (idx == -1) {
      throw Exception('Order not found for return: ${request.orderId}');
    }

    final original = _sales[idx];
    final updatedItems = <SaleItemModel>[];
    final returnedNames = <String>[];
    double totalRefundAmount = 0.0;

    for (final item in original.items) {
      final reqItem = request.items.firstWhere(
        (ri) => ri.itemId == item.id || ri.productId == item.productId,
        orElse: () => const ReturnItemSelection(itemId: '', productId: '', returnQty: 0.0),
      );

      if (reqItem.returnQty > 0) {
        final newReturnedQty = item.returnedQuantity + reqItem.returnQty;
        final isFullyRet = newReturnedQty >= item.quantity;
        final itemRefundValue = (item.finalInclusive / item.quantity) * reqItem.returnQty;
        totalRefundAmount += itemRefundValue;
        returnedNames.add('${item.name} (${reqItem.returnQty} ${item.unit})');

        updatedItems.add(
          SaleItemModel(
            id: item.id,
            productId: item.productId,
            name: item.name,
            barcode: item.barcode,
            quantity: item.quantity,
            returnedQuantity: newReturnedQty,
            unitPrice: item.unitPrice,
            mrp: item.mrp,
            discountAmount: item.discountAmount,
            finalInclusive: item.finalInclusive,
            taxableValue: item.taxableValue,
            gstRate: item.gstRate,
            gstAmount: item.gstAmount,
            variantId: item.variantId,
            variantName: item.variantName,
            batchId: item.batchId,
            batchName: item.batchName,
            expiryDate: item.expiryDate,
            serialNumbers: item.serialNumbers,
            unit: item.unit,
            hsnCode: item.hsnCode,
            status: isFullyRet ? (request.mode == ReturnMode.refund ? 'REFUNDED' : 'EXCHANGED') : item.status,
          ),
        );

        // Restore stock in Inventory
        final invRepo = _ref.read(inventoryRepositoryProvider);
        invRepo.submitStockAdjustment(
          StockAdjustmentSubmission(
            id: 'adj-${_genId()}',
            date: DateTime.now(),
            notes: 'Return Restock: ${original.uiId}',
            items: [
              StockAdjustmentItem(
                productId: item.productId,
                productName: item.name,
                variantId: item.variantId,
                variantName: item.variantName,
                batchId: item.batchId,
                batchName: item.batchName,
                type: StockAdjustmentType.increment,
                quantity: reqItem.returnQty,
                reason: StockAdjustmentReason.stockCorrection,
                notes: 'Return Restock: ${original.uiId}',
                serialNumbers: reqItem.selectedSerials,
                currentStock: 0.0,
              ),
            ],
          ),
        ).catchError((_) {});
      } else {
        updatedItems.add(item);
      }
    }

    final repValue = request.mode == ReturnMode.exchange
        ? request.replacementItems.fold<double>(0.0, (s, r) => s + (r.price * r.qty))
        : 0.0;
    final returnRecord = SaleReturnRecordModel(
      id: _genId(),
      returnUiId: 'RET-${_genId().substring(0, 6).toUpperCase()}',
      date: DateTime.now(),
      mode: request.mode == ReturnMode.refund ? 'refund' : 'exchange',
      amount: totalRefundAmount,
      replacementAmount: repValue,
      paymentMode: request.settlementPayments.isNotEmpty
          ? request.settlementPayments.first.mode.displayName
          : 'Cash',
      reason: request.items.isNotEmpty ? request.items.first.reason.displayName : 'Return',
      returnedItemNames: returnedNames,
    );

    final allItemsFullyReturned = updatedItems.every((i) => i.isFullyReturned);

    final updatedSale = original.copyWith(
      items: updatedItems,
      status: allItemsFullyReturned ? 'Refunded' : original.status,
      returns: [...original.returns, returnRecord],
    );

    _sales[idx] = updatedSale;
    return updatedSale;
  }
}

final mockSalesRepositoryProvider = Provider<MockSalesRepository>((ref) {
  return MockSalesRepository(ref);
});
