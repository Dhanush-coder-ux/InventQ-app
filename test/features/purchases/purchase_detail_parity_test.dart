import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/purchases/data/mappers/purchase_dto_mapper.dart';
import 'package:mobile_app/features/purchases/data/models/purchase_model.dart';
import 'package:mobile_app/features/purchases/data/providers/purchase_providers.dart';
import 'package:mobile_app/features/purchases/presentation/screens/purchase_detail_screen.dart';

void main() {
  group('PurchaseDetail paidAmount mapping parity', () {
    test('prefers top-level paid_amount over payment_histories list', () {
      final p = PurchaseDtoMapper.fromBackendJson({
        'id': 'pur-paid-1',
        'ui_id': 'PUR-001',
        'supplier_id': 'sup-1',
        'invoice_no': 'INV-101',
        'invoice_date': '2026-12-30',
        'gst_type': 'EXCLUSIVE',
        'grand_total': 1180,
        'paid_amount': 500,
        'remaining_amount': 680,
        'payment_status': 'PARTIAL',
        'status': 'COMPLETED',
        'payment_histories': [
          {
            'entry_type': 'RETURN_ADJUSTMENT',
            'paid_amount': 0,
            'payment_method': 'NONE',
          },
        ],
        'items': [],
      });

      expect(p.paidAmount, 500.0);
      expect(p.effectiveOutstanding, 680.0);
    });

    test('reads paid_amount from financials envelope when present', () {
      final p = PurchaseDtoMapper.fromBackendJson({
        'id': 'pur-paid-2',
        'ui_id': 'PUR-002',
        'supplier_id': 'sup-1',
        'invoice_no': 'INV-102',
        'invoice_date': '2026-12-30',
        'gst_type': 'INCLUSIVE',
        'financials': {
          'subtotal_amount': 1000,
          'total_gst_amount': 180,
          'grand_total': 1180,
          'paid_amount': 1180,
        },
        'payment_histories': [
          {
            'entry_type': 'RETURN_ADJUSTMENT',
            'amount': 200,
            'payment_method': 'CASH',
          },
        ],
        'items': [],
      });

      expect(p.paidAmount, 1180.0);
      expect(p.effectiveOutstanding, 0.0);
    });

    test(
      'falls back to non-adjustment payment entries when paid_amount is omitted',
      () {
        final p = PurchaseDtoMapper.fromBackendJson({
          'id': 'pur-paid-3',
          'ui_id': 'PUR-003',
          'supplier_id': 'sup-1',
          'invoice_no': 'INV-103',
          'invoice_date': '2026-12-30',
          'gst_type': 'EXCLUSIVE',
          'grand_total': 1000,
          'payment_histories': [
            {
              'entry_type': 'PURCHASE_PAYMENT',
              'paid_amount': 400,
              'payment_method': 'UPI',
            },
            {
              'entry_type': 'RETURN_ADJUSTMENT',
              'paid_amount': 150,
              'payment_method': 'CASH',
            },
          ],
          'items': [],
        });

        expect(p.paidAmount, 400.0);
        expect(p.effectiveOutstanding, 600.0);
      },
    );

    testWidgets(
      'PurchaseDetailScreen renders Overview, Items, and Returns without overflow at 320px',
      (tester) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime(2026, 12, 30, 14, 30);
        final po = PurchaseModel(
          id: 'pur-ovf-1',
          uiId: 'PUR-2026-000123',
          version: 'EDITED',
          status: PurchaseStatus.completed,
          supplierId: 'sup-1',
          supplierName: 'Very Long Wholesale Distribution Company Pvt Ltd',
          invoiceNo: 'INV-2026-SUPPLIER-99887766',
          purchaseDate: now,
          gstMode: GstPricingMode.inclusive,
          transportCharge: 250.0,
          otherCharge: 75.50,
          subtotal: 10000.0,
          totalGst: 1800.0,
          grandTotal: 11800.0,
          paidAmount: 5000.0,
          paymentMethod: PurchasePaymentMethod.bank,
          notes: 'Long transaction reference note UTR123456789012345678',
          storageLocation: 'Warehouse A - Rack 12 - Bin B',
          items: [
            PurchaseItemModel(
              id: 'pi-1',
              productId: 'p-1',
              name: 'Stainless Steel Mixer Grinder 750W Pro',
              variantName: 'Matt Black / 3 Jar',
              quantity: 10,
              buyPrice: 1180.0,
              sellingPrice: 1699.0,
              gstRate: 18.0,
              batchTracking: true,
              batchNumber: 'BATCH-2026-ABC-01',
              mfgDate: DateTime(2026, 1, 1),
              expDate: DateTime(2028, 12, 31),
            ),
          ],
          createdAt: now,
          updatedAt: now,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              purchaseDetailProvider('pur-ovf-1').overrideWith((_) async => po),
            ],
            child: const MaterialApp(
              home: PurchaseDetailScreen(purchaseId: 'pur-ovf-1'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Paid:'), findsOneWidget);

        await tester.tap(find.text('Items'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Returns (0)'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
