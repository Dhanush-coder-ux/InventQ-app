import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/theme/app_colors.dart';
import 'package:mobile_app/core/widgets/app_badge.dart';
import 'package:mobile_app/features/inventory/presentation/widgets/stock_status_badge.dart'
    as inventory_badge;
import 'package:mobile_app/features/inventory/utils/stock_calculator.dart';

void main() {
  group('Antaris Label Colour System v2 — Exact HEX Tokens', () {
    test('Transaction and Movement Type tokens match v2 spec verbatim', () {
      expect(TransactionTypeColors.purchase.background, const Color(0xFFDBFBE8));
      expect(TransactionTypeColors.purchase.border, const Color(0xFF7EE2A8));
      expect(TransactionTypeColors.purchase.text, const Color(0xFF0F5132));
      expect(TransactionTypeColors.purchase.dot, const Color(0xFF12A150));
      expect(TransactionTypeColors.purchase.tableText, const Color(0xFF197A45));
      expect(TransactionTypeColors.purchase.tableDot, const Color(0xFF22B563));

      expect(TransactionTypeColors.sales.background, const Color(0xFFDCEEFE));
      expect(TransactionTypeColors.sales.border, const Color(0xFF8FC5F8));
      expect(TransactionTypeColors.sales.text, const Color(0xFF0A4585));
      expect(TransactionTypeColors.sales.dot, const Color(0xFF1877E5));
      expect(TransactionTypeColors.sales.tableText, const Color(0xFF1565C7));
      expect(TransactionTypeColors.sales.tableDot, const Color(0xFF3B94F0));

      expect(TransactionTypeColors.salesReturn.background, const Color(0xFFEAE6FE));
      expect(TransactionTypeColors.salesReturn.border, const Color(0xFFC4B8FA));
      expect(TransactionTypeColors.salesReturn.text, const Color(0xFF3A2A85));
      expect(TransactionTypeColors.salesReturn.dot, const Color(0xFF7C5CE6));
      expect(TransactionTypeColors.salesReturn.tableText, const Color(0xFF5741B8));
      expect(TransactionTypeColors.salesReturn.tableDot, const Color(0xFF9478F0));

      expect(TransactionTypeColors.purchaseReturn.background, const Color(0xFFFDE4EE));
      expect(TransactionTypeColors.purchaseReturn.border, const Color(0xFFF9AECB));
      expect(TransactionTypeColors.purchaseReturn.text, const Color(0xFF7A1F42));
      expect(TransactionTypeColors.purchaseReturn.dot, const Color(0xFFDB3F76));
      expect(TransactionTypeColors.purchaseReturn.tableText, const Color(0xFFA82F5C));
      expect(TransactionTypeColors.purchaseReturn.tableDot, const Color(0xFFE9679A));

      expect(TransactionTypeColors.opening.background, const Color(0xFFD2F4F0));
      expect(TransactionTypeColors.opening.border, const Color(0xFF79DDD4));
      expect(TransactionTypeColors.opening.text, const Color(0xFF0A5450));
      expect(TransactionTypeColors.opening.dot, const Color(0xFF0FA79B));
      expect(TransactionTypeColors.opening.tableText, const Color(0xFF0E766D));
      expect(TransactionTypeColors.opening.tableDot, const Color(0xFF17BFAF));

      expect(TransactionTypeColors.adjustment.background, const Color(0xFFFEF1D0));
      expect(TransactionTypeColors.adjustment.border, const Color(0xFFFACC5F));
      expect(TransactionTypeColors.adjustment.text, const Color(0xFF78430A));
      expect(TransactionTypeColors.adjustment.dot, const Color(0xFFF0A414));
      expect(TransactionTypeColors.adjustment.tableText, const Color(0xFF9A6208));
      expect(TransactionTypeColors.adjustment.tableDot, const Color(0xFFF5B72E));

      expect(TransactionTypeColors.positiveQtyText, const Color(0xFF197A45));
      expect(TransactionTypeColors.negativeQtyText, const Color(0xFFB2431F));
    });

    test('Attribute Label tokens match v2 spec without status dots', () {
      expect(AttributeLabelColors.gst.background, const Color(0xFFD2F4F0));
      expect(AttributeLabelColors.gst.border, const Color(0xFF79DDD4));
      expect(AttributeLabelColors.gst.text, const Color(0xFF0A5450));
      expect(AttributeLabelColors.gst.dot, isNull);

      expect(AttributeLabelColors.variant.background, const Color(0xFFEAE6FE));
      expect(AttributeLabelColors.variant.border, const Color(0xFFC4B8FA));
      expect(AttributeLabelColors.variant.text, const Color(0xFF3A2A85));
      expect(AttributeLabelColors.variant.dot, isNull);

      expect(AttributeLabelColors.batch.background, const Color(0xFFFFEBDC));
      expect(AttributeLabelColors.batch.border, const Color(0xFFFDBE96));
      expect(AttributeLabelColors.batch.text, const Color(0xFF7C3A0F));
      expect(AttributeLabelColors.batch.dot, isNull);

      expect(AttributeLabelColors.serialTracked.background, const Color(0xFFFAE3FB));
      expect(AttributeLabelColors.serialTracked.border, const Color(0xFFEFAFF2));
      expect(AttributeLabelColors.serialTracked.text, const Color(0xFF6B1F70));
      expect(AttributeLabelColors.serialTracked.dot, isNull);

      expect(AttributeLabelColors.brand.background, const Color(0xFFEEF1F5));
      expect(AttributeLabelColors.brand.border, const Color(0xFFCBD3DE));
      expect(AttributeLabelColors.brand.text, const Color(0xFF38414F));
      expect(AttributeLabelColors.brand.dot, isNull);
    });

    test('Purchase Status tokens match v2 spec verbatim', () {
      expect(PurchaseStatusColors.completed.background, const Color(0xFFDBFBE8));
      expect(PurchaseStatusColors.completed.border, const Color(0xFF7EE2A8));
      expect(PurchaseStatusColors.completed.text, const Color(0xFF0F5132));
      expect(PurchaseStatusColors.completed.dot, const Color(0xFF12A150));

      expect(PurchaseStatusColors.draft.background, const Color(0xFFEEF1F5));
      expect(PurchaseStatusColors.draft.border, const Color(0xFFCBD3DE));
      expect(PurchaseStatusColors.draft.text, const Color(0xFF38414F));
      expect(PurchaseStatusColors.draft.dot, const Color(0xFF7C8798));

      expect(PurchaseStatusColors.cancelled.background, const Color(0xFFFEE2E2));
      expect(PurchaseStatusColors.cancelled.border, const Color(0xFFFCA5A5));
      expect(PurchaseStatusColors.cancelled.text, const Color(0xFF7F1D1D));
      expect(PurchaseStatusColors.cancelled.dot, const Color(0xFFE5484D));
    });

    test('Payment Status tokens + outline-only Overdue flag + derivation logic', () {
      expect(PaymentStatusColors.paid.background, const Color(0xFFDBFBE8));
      expect(PaymentStatusColors.paid.border, const Color(0xFF7EE2A8));
      expect(PaymentStatusColors.paid.text, const Color(0xFF0F5132));
      expect(PaymentStatusColors.paid.dot, const Color(0xFF12A150));

      expect(PaymentStatusColors.partiallyPaid.background, const Color(0xFFFEF1D0));
      expect(PaymentStatusColors.partiallyPaid.border, const Color(0xFFFACC5F));
      expect(PaymentStatusColors.partiallyPaid.text, const Color(0xFF78430A));
      expect(PaymentStatusColors.partiallyPaid.dot, const Color(0xFFF0A414));

      expect(PaymentStatusColors.pending.background, const Color(0xFFFFE4DB));
      expect(PaymentStatusColors.pending.border, const Color(0xFFFDB29B));
      expect(PaymentStatusColors.pending.text, const Color(0xFF7E2D14));
      expect(PaymentStatusColors.pending.dot, const Color(0xFFE85D34));

      expect(PaymentStatusColors.overdueFlag.background, Colors.transparent);
      expect(PaymentStatusColors.overdueFlag.border, const Color(0xFFFCA5A5));
      expect(PaymentStatusColors.overdueFlag.text, const Color(0xFFC0292E));
      expect(PaymentStatusColors.overdueFlag.outlineOnly, isTrue);

      expect(SemanticColors.derivePaymentLabel(totalAmount: 1000, paidAmount: 1000), 'Paid');
      expect(
        SemanticColors.derivePaymentLabel(totalAmount: 1000, paidAmount: 400),
        'Partially paid',
      );
      expect(SemanticColors.derivePaymentLabel(totalAmount: 1000, paidAmount: 0), 'Pending');
    });

    test('Stock Status tokens distinguish Never stocked vs Not tracked', () {
      expect(StockStatusColors.inStock.background, const Color(0xFFDBFBE8));
      expect(StockStatusColors.lowStock.background, const Color(0xFFFEF1D0));
      expect(StockStatusColors.outOfStock.background, const Color(0xFFFFE4DB));
      expect(StockStatusColors.outOfStock.dot, const Color(0xFFE85D34));

      expect(StockStatusColors.neverStocked.background, const Color(0xFFEEF1F5));
      expect(StockStatusColors.neverStocked.border, const Color(0xFFCBD3DE));
      expect(StockStatusColors.neverStocked.text, const Color(0xFF38414F));
      expect(StockStatusColors.neverStocked.dot, const Color(0xFF7C8798));
      expect(StockStatusColors.neverStocked.dashedBorder, isFalse);

      expect(StockStatusColors.notTracked.background, Colors.transparent);
      expect(StockStatusColors.notTracked.border, const Color(0xFFCBD3DE));
      expect(StockStatusColors.notTracked.text, const Color(0xFF4B5567));
      expect(StockStatusColors.notTracked.tableText, const Color(0xFF78839A));
      expect(StockStatusColors.notTracked.dot, isNull);
      expect(StockStatusColors.notTracked.dashedBorder, isTrue);
    });

    test('Version, Returned, Product, and Digital Store tokens match spec', () {
      expect(MetaLabelColors.version.background, const Color(0xFFEAECFB));
      expect(MetaLabelColors.version.border, const Color(0xFFC3C9F2));
      expect(MetaLabelColors.version.text, const Color(0xFF363E8F));

      expect(MetaLabelColors.returned.background, const Color(0xFFFDE4EE));
      expect(MetaLabelColors.returned.border, const Color(0xFFF9AECB));
      expect(MetaLabelColors.returned.text, const Color(0xFF7A1F42));
      expect(MetaLabelColors.returned.dot, const Color(0xFFDB3F76));

      expect(ProductStatusColors.active, same(PurchaseStatusColors.completed));
      expect(ProductStatusColors.archived, same(PurchaseStatusColors.draft));
      expect(DigitalStoreStatusColors.onStore, same(TransactionTypeColors.sales));
      expect(DigitalStoreStatusColors.notListed, same(PurchaseStatusColors.draft));
    });
  });

  group('Antaris v2 Reusable Badge Widgets', () {
    testWidgets('Overdue PaymentStatusBadge renders primary pill + outline OverdueFlag', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: PaymentStatusBadge(
                totalAmount: 5000,
                paidAmount: 2000,
                isOverdue: true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Partially paid'), findsOneWidget);
      expect(find.text('OVERDUE'), findsOneWidget);
      expect(find.byIcon(Icons.access_time_rounded), findsOneWidget);
    });

    testWidgets('StockStatusBadge Not tracked uses dashed outline & no dot vs Never stocked pill', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                StockStatusBadge(state: SemanticStockState.neverStocked),
                StockStatusBadge(state: SemanticStockState.notTracked),
                inventory_badge.StockStatusBadge(status: StockStatusType.notTracked),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Never stocked'), findsOneWidget);
      expect(find.text('Not tracked'), findsNWidgets(2));
      expect(find.byType(CustomPaint), findsWidgets);
    });

    testWidgets('Dense SemanticDotLabel renders high-contrast tableText without Container pill', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                TransactionBadge(kind: SemanticTransactionKind.salesReturn, dense: true),
                VersionTag(versionLabel: 'v2'),
                AttributeBadge.gst(),
              ],
            ),
          ),
        ),
      );

      final labelText = tester.widget<Text>(find.text('Sales Return'));
      expect(labelText.style?.color, TransactionTypeColors.salesReturn.tableText);

      final versionText = tester.widget<Text>(find.text('v2'));
      expect(versionText.style?.fontFamily, 'monospace');
      expect(versionText.style?.color, MetaLabelColors.version.text);

      expect(find.text('GST'), findsOneWidget);
    });

    testWidgets('All semantic badges render cleanly without overflow at narrow 320px width', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                const TransactionBadge(kind: SemanticTransactionKind.purchase),
                const TransactionBadge(kind: SemanticTransactionKind.sales),
                const TransactionBadge(kind: SemanticTransactionKind.salesReturn),
                const TransactionBadge(kind: SemanticTransactionKind.purchaseReturn),
                const TransactionBadge(kind: SemanticTransactionKind.opening),
                const TransactionBadge(kind: SemanticTransactionKind.adjustment),
                const AttributeBadge.gst(),
                const AttributeBadge.variant(),
                const AttributeBadge.batch(),
                const AttributeBadge.serialTracked(),
                const AttributeBadge.brand(),
                StatusBadge.purchase('Completed'),
                StatusBadge.purchase('Draft'),
                StatusBadge.purchase('Cancelled'),
                const PaymentStatusBadge(totalAmount: 1000, paidAmount: 0, isOverdue: true),
                const StockStatusBadge(state: SemanticStockState.neverStocked),
                const StockStatusBadge(state: SemanticStockState.notTracked),
                const VersionTag(versionLabel: 'v3 · corrected', isCorrected: true),
                StatusBadge.product(isActive: false),
                StatusBadge.digitalStore(isListed: true),
              ],
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });
}
