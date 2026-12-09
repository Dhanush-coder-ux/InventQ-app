import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_app/core/utils/pricing_calculator.dart';
import 'package:mobile_app/features/billing/data/services/document_field_resolver.dart';
import 'package:mobile_app/features/billing/presentation/screens/pos_screen.dart';
import 'package:mobile_app/features/sales/data/models/sale_record_model.dart';
import 'package:mobile_app/features/settings/data/models/settings_model.dart';

void main() {
  group('POS Terminal Screen Widget Tests', () {
    testWidgets('Renders POS screen with tabs and empty cart prompt', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: PosScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Header
      expect(find.text('Billing'), findsOneWidget);
      expect(find.textContaining('Cart Items'), findsOneWidget);
      expect(find.textContaining('Payment'), findsOneWidget);

      // Verify Empty Cart Prompt
      expect(find.text('Cart is Empty'), findsOneWidget);
    });

    testWidgets('Switches tabs between Cart Items and Payment', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: PosScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Tap Payment Tab
      await tester.tap(find.textContaining('Payment'));
      await tester.pumpAndSettle();

      // Verify Payment Tab Content
      expect(find.text('CUSTOMER'), findsOneWidget);
      expect(find.text('BILLING SUMMARY'), findsOneWidget);
      expect(find.text('PAYMENT METHOD'), findsOneWidget);
    });
  });

  group('DocumentFieldResolver Item Source Tests', () {
    test('askableFields only prompts for item fields when itemSource is ask', () {
      const fields = [
        DocumentCustomField(
          id: 'f_product',
          label: 'Batch Code',
          placement: 'item',
          itemSource: 'product',
          attr: 'batch',
          mode: 'ask', // even if mode defaulted to 'ask', product source must not prompt
          show: true,
        ),
        DocumentCustomField(
          id: 'f_ask',
          label: 'Warranty Note',
          placement: 'item',
          itemSource: 'ask',
          mode: 'fixed',
          show: true,
        ),
      ];

      final askable = DocumentFieldResolver.askableFields(fields);
      expect(askable.map((f) => f.id).toList(), ['f_ask']);
    });

    test('resolveItemAttr reads product attributes from sale item and item_attrs', () {
      const item = SaleItemModel(
        id: 'si_1',
        productId: 'prod_1',
        name: 'Basmati Rice',
        barcode: 'RICE-1',
        quantity: 2,
        unitPrice: 120,
        finalInclusive: 240,
        taxableValue: 228.57,
        gstRate: 5,
        gstAmount: 11.43,
        hsnCode: '1006',
        mrp: 150,
        batchName: 'B-2026',
      );
      final sale = SaleRecordModel(
        id: 'sale_1',
        uiId: 'INV-1',
        date: DateTime(2026, 12, 9),
        items: const [item],
        calculationInfos: const BillTotals(
          baseSubtotal: 228.57,
          productDiscountTotal: 0,
          lineDiscountTotal: 0,
          billDiscountTotal: 0,
          totalDiscountGiven: 0,
          subtotal: 228.57,
          totalTaxable: 228.57,
          totalGst: 11.43,
          gross: 240,
          roundOff: 0,
          payable: 240,
          totalMrp: 300,
          totalQty: 2,
          totalSavings: 60,
        ),
        paymentInfos: const {'Cash': 240},
        additionalInfos: const {
          'item_attrs': {
            'prod_1': {'size': '5kg', 'pack': 'Bag'},
          },
        },
      );

      expect(DocumentFieldResolver.resolveItemAttr(item, 'batch', sale: sale), 'B-2026');
      expect(DocumentFieldResolver.resolveItemAttr(item, 'hsn', sale: sale), '1006');
      expect(DocumentFieldResolver.resolveItemAttr(item, 'mrp', sale: sale), '150.00');
      expect(DocumentFieldResolver.resolveItemAttr(item, 'size', sale: sale), '5kg');
      expect(DocumentFieldResolver.resolveItemAttr(item, 'pack', sale: sale), 'Bag');
    });
  });
}
