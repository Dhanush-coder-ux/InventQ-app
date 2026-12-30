import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/purchases/data/mappers/purchase_dto_mapper.dart';
import 'package:mobile_app/features/purchases/data/models/purchase_model.dart';
import 'package:mobile_app/features/purchases/utils/purchase_calculator.dart';

void main() {
  group('PurchaseForm React Parity', () {
    final now = DateTime(2026, 12, 30);

    PurchaseModel makePurchase({
      PurchaseStatus status = PurchaseStatus.completed,
      double gstRate = 18.0,
      double totalGst = 18.0,
      double buyPrice = 100.0,
      double transportCharge = 0.0,
      String? notes,
      DateTime? purchaseDate,
      PurchasePaymentMethod paymentMethod = PurchasePaymentMethod.cash,
      double paidAmount = 118.0,
    }) {
      return PurchaseModel(
        id: 'pur-1',
        uiId: 'PUR-001',
        status: status,
        supplierId: 'sup-1',
        supplierName: 'Metro Wholesale',
        invoiceNo: 'INV-100',
        purchaseDate: purchaseDate ?? now,
        gstMode: GstPricingMode.exclusive,
        chargeAllocationMethod: ChargeAllocationMethod.byValue,
        transportCharge: transportCharge,
        subtotal: 100.0,
        totalGst: totalGst,
        grandTotal: 100.0 + totalGst,
        paidAmount: paidAmount,
        paymentMethod: paymentMethod,
        notes: notes,
        items: [
          PurchaseItemModel(
            id: 'pi-1',
            productId: 'p-1',
            name: 'Item A',
            quantity: 1,
            buyPrice: buyPrice,
            sellingPrice: 150.0,
            gstRate: gstRate,
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );
    }

    test(
      'maps EDITED status, is_edited, edit_count, and saga metadata from backend JSON',
      () {
        final mapped = PurchaseDtoMapper.fromBackendJson({
          'id': 'pur-edit-1',
          'ui_id': 'PUR-E1',
          'supplier_id': 'sup-1',
          'invoice_no': 'INV-E1',
          'invoice_date': '2026-12-30',
          'gst_type': 'EXCLUSIVE',
          'split_type': 'VALUE',
          'status': 'EDITED',
          'edit_count': 1,
          'saga_id': 'saga-123',
          'saga_status': 'RECOVERY_REQUIRED',
          'grand_total': 118,
          'items': [],
        });

        expect(mapped.status, PurchaseStatus.edited);
        expect(mapped.isEdited, isTrue);
        expect(mapped.editCount, 1);
        expect(mapped.isEditBlockedOnce, isTrue);
        expect(mapped.canEdit, isFalse);
        expect(mapped.sagaId, 'saga-123');
        expect(mapped.sagaStatus, 'RECOVERY_REQUIRED');
      },
    );

    test(
      'planSafePurchaseEdit allows date/note/payment updates on GST purchase without items',
      () {
        final original = makePurchase(
          gstRate: 18.0,
          totalGst: 18.0,
          notes: 'Old',
        );
        final next = makePurchase(
          gstRate: 18.0,
          totalGst: 18.0,
          notes: 'Updated note',
          purchaseDate: DateTime(2026, 12, 31),
          paidAmount: 50.0,
        );

        final plan = PurchaseCalculator.planSafePurchaseEdit(
          original: original,
          next: next,
        );

        expect(plan.allowed, isTrue);
        expect(plan.includesItems, isFalse);

        final patch = PurchaseDtoMapper.toSafeUpdatePayload(
          purchase: next,
          original: original,
          includesItems: plan.includesItems,
        );
        expect(patch.containsKey('items'), isFalse);
        expect(patch['invoice_date'], '2026-12-31');
        expect(patch['paid_amount'], 50.0);
        expect(patch['note'], 'Updated note');
      },
    );

    test(
      'planSafePurchaseEdit blocks item or charge edits on a purchase with GST',
      () {
        final original = makePurchase(gstRate: 18.0, totalGst: 18.0);
        final changedPrice = makePurchase(
          gstRate: 18.0,
          totalGst: 18.0,
          buyPrice: 120.0,
        );
        final changedCharge = makePurchase(
          gstRate: 18.0,
          totalGst: 18.0,
          transportCharge: 50.0,
        );

        expect(
          PurchaseCalculator.planSafePurchaseEdit(
            original: original,
            next: changedPrice,
          ).allowed,
          isFalse,
        );
        expect(
          PurchaseCalculator.planSafePurchaseEdit(
            original: original,
            next: changedCharge,
          ).allowed,
          isFalse,
        );
      },
    );

    test(
      'planSafePurchaseEdit allows item edits when original purchase has 0% GST',
      () {
        final original = makePurchase(
          gstRate: 0.0,
          totalGst: 0.0,
          buyPrice: 100.0,
        );
        final changed = makePurchase(
          gstRate: 0.0,
          totalGst: 0.0,
          buyPrice: 110.0,
        );

        final plan = PurchaseCalculator.planSafePurchaseEdit(
          original: original,
          next: changed,
        );
        expect(plan.allowed, isTrue);
        expect(plan.includesItems, isTrue);
      },
    );

    test(
      'calculateSummary rounds each line before summing totals (matching phase7Mappers)',
      () {
        const items = [
          PurchaseItemModel(
            id: '1',
            productId: 'p1',
            name: 'A',
            quantity: 1,
            buyPrice: 10.01,
            gstRate: 18.0,
          ),
          PurchaseItemModel(
            id: '2',
            productId: 'p2',
            name: 'B',
            quantity: 1,
            buyPrice: 10.01,
            gstRate: 18.0,
          ),
          PurchaseItemModel(
            id: '3',
            productId: 'p3',
            name: 'C',
            quantity: 1,
            buyPrice: 10.01,
            gstRate: 18.0,
          ),
        ];

        final summary = PurchaseCalculator.calculateSummary(
          items: items,
          gstMode: GstPricingMode.exclusive,
        );

        // Per-line GST = round2(10.01 * 0.18) = round2(1.8018) = 1.80
        // 3 * 1.80 = 5.40 (whereas unrounded sum 5.4054 would round to 5.41)
        expect(summary.totalGst, 5.40);
        expect(summary.subtotal, 30.03);
        expect(summary.grandTotal, 35.43);
      },
    );
  });
}
