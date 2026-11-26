import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/purchases/data/models/purchase_model.dart';
import 'package:mobile_app/features/purchases/utils/purchase_calculator.dart';
import 'package:mobile_app/features/suppliers/data/models/supplier_ledger_model.dart';

void main() {
  group('PurchaseCalculator', () {
    test('calculates inclusive GST subtotal, allocation by value, and ITC landed cost', () {
      const items = [
        PurchaseItemModel(
          id: '1',
          productId: 'p1',
          name: 'Item A',
          quantity: 10,
          buyPrice: 118.0, // inclusive of 18% GST -> base = 100
          sellingPrice: 150.0,
          mrp: 160.0,
          gstRate: 18.0,
        ),
      ];

      final summary = PurchaseCalculator.calculateSummary(
        items: items,
        transportCharge: 100.0,
        otherCharge: 0.0,
        allocationMethod: ChargeAllocationMethod.byValue,
        gstMode: GstPricingMode.inclusive,
        isGstRegistered: true,
        paidAmount: 500.0,
      );

      expect(summary.subtotal, 1000.0);
      expect(summary.totalGst, 180.0);
      expect(summary.grandTotal, 1180.0);
      expect(summary.outstanding, 680.0);
      expect(summary.totalLandedCost, 1100.0); // ITC excludes GST
      expect(summary.rows.first.landedCostPerUnit, 110.0); // 100 base + 10 alloc
      expect(summary.rows.first.isExceedingMrp, isFalse);
    });

    test('includes GST in landed cost when shop is non-GST registered', () {
      const items = [
        PurchaseItemModel(
          id: '1',
          productId: 'p1',
          name: 'Item A',
          quantity: 10,
          buyPrice: 100.0,
          sellingPrice: 150.0,
          gstRate: 18.0,
        ),
      ];

      final summary = PurchaseCalculator.calculateSummary(
        items: items,
        transportCharge: 100.0,
        allocationMethod: ChargeAllocationMethod.byUnit,
        gstMode: GstPricingMode.exclusive,
        isGstRegistered: false,
      );

      expect(summary.subtotal, 1000.0);
      expect(summary.totalGst, 180.0);
      expect(summary.totalLandedCost, 1280.0);
      expect(summary.rows.first.landedCostPerUnit, 128.0); // 100 + 18 GST + 10 alloc
    });

    test('detects selling price exceeding MRP and computes margin % selling price', () {
      const items = [
        PurchaseItemModel(
          id: '1',
          productId: 'p1',
          name: 'Item MRP Check',
          quantity: 2,
          buyPrice: 100.0,
          sellingPrice: 100.0,
          mrp: 150.0,
          gstRate: 18.0,
          marginType: MarginInputMode.percent,
          marginValue: 50.0, // computedBase = 100 / 0.5 = 200 -> incl 236 > MRP 150
        ),
      ];

      final summary = PurchaseCalculator.calculateSummary(
        items: items,
        gstMode: GstPricingMode.exclusive,
        isGstRegistered: true,
      );

      expect(summary.rows.first.sellingPriceInclusive, 236.0);
      expect(summary.rows.first.isExceedingMrp, isTrue);
    });

    test('derives PO status accurately across partial and complete receipts', () {
      const poItems = [
        PurchaseItemModel(id: 'a', productId: 'p1', name: 'A', quantity: 10, receivedQty: 4),
        PurchaseItemModel(id: 'b', productId: 'p2', name: 'B', quantity: 5, receivedQty: 0),
      ];

      expect(PurchaseCalculator.derivePoStatus(poItems), PurchaseStatus.partial);
      expect(
        PurchaseCalculator.derivePoStatus(
          poItems,
          receivingNowByItemId: {'a': 6, 'b': 5},
        ),
        PurchaseStatus.completed,
      );
      expect(
        PurchaseCalculator.derivePoStatus(const [
          PurchaseItemModel(id: 'c', productId: 'p3', name: 'C', quantity: 5, receivedQty: 0),
        ]),
        PurchaseStatus.pending,
      );
    });

    test('splits purchase return settlement into adjusted outstanding and cash refund', () {
      final split1 = PurchaseCalculator.calculateReturnSettlement(
        returnValue: 19000.0,
        purchaseOutstanding: 83000.0,
      );
      expect(split1.adjustedAgainstOutstanding, 19000.0);
      expect(split1.cashRefund, 0.0);

      final split2 = PurchaseCalculator.calculateReturnSettlement(
        returnValue: 25000.0,
        purchaseOutstanding: 10000.0,
      );
      expect(split2.adjustedAgainstOutstanding, 10000.0);
      expect(split2.cashRefund, 15000.0);
    });
  });

  group('SupplierLedgerCalculator', () {
    test('computes chronological per-invoice and supplier running balances', () {
      final t0 = DateTime(2026, 1, 1);
      final raw = [
        SupplierLedgerEntry(
          id: 'e1',
          supplierId: 's1',
          purchaseId: 'p1',
          referenceNo: 'INV-1',
          type: SupplierLedgerEntryType.purchase,
          amount: 1000.0,
          timestamp: t0,
        ),
        SupplierLedgerEntry(
          id: 'e2',
          supplierId: 's1',
          purchaseId: 'p1',
          referenceNo: 'PAY-1',
          type: SupplierLedgerEntryType.payment,
          amount: 400.0,
          timestamp: t0.add(const Duration(hours: 1)),
        ),
        SupplierLedgerEntry(
          id: 'e3',
          supplierId: 's1',
          purchaseId: 'p1',
          referenceNo: 'RET-1',
          type: SupplierLedgerEntryType.purchaseReturnAdjusted,
          amount: 250.0,
          adjustedAmount: 250.0,
          timestamp: t0.add(const Duration(hours: 2)),
        ),
      ];

      final sortedNewestFirst = SupplierLedgerCalculator.computeRunningBalances(raw);
      expect(sortedNewestFirst.length, 3);
      // Newest entry first (RET-1)
      expect(sortedNewestFirst[0].referenceNo, 'RET-1');
      expect(sortedNewestFirst[0].runningInvoiceBalance, 350.0);
      expect(sortedNewestFirst[0].runningSupplierBalance, 350.0);
      // PAY-1
      expect(sortedNewestFirst[1].runningInvoiceBalance, 600.0);
      expect(sortedNewestFirst[1].runningSupplierBalance, 600.0);
      // INV-1
      expect(sortedNewestFirst[2].runningInvoiceBalance, 1000.0);
      expect(sortedNewestFirst[2].runningSupplierBalance, 1000.0);
    });
  });
}
