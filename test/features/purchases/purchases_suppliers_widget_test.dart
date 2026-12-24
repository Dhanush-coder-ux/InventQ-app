import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/purchases/presentation/screens/purchase_detail_screen.dart';
import 'package:mobile_app/features/purchases/presentation/screens/purchase_form_screen.dart';
import 'package:mobile_app/features/purchases/presentation/screens/purchase_order_form_screen.dart';
import 'package:mobile_app/features/purchases/presentation/screens/purchases_screen.dart';
import 'package:mobile_app/features/purchases/presentation/screens/receive_goods_screen.dart';
import 'package:mobile_app/features/suppliers/presentation/screens/supplier_detail_screen.dart';
import 'package:mobile_app/features/suppliers/presentation/screens/supplier_form_screen.dart';
import 'package:mobile_app/features/suppliers/presentation/screens/suppliers_screen.dart';
import 'package:mobile_app/features/suppliers/presentation/widgets/supplier_record_payment_sheet.dart';

void main() {
  testWidgets('SuppliersScreen shows KPIs, search, and Cleared filter chip', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SuppliersScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Suppliers & Vendors'), findsOneWidget);
    expect(find.text('All Suppliers'), findsOneWidget);
    expect(find.text('Outstanding Due'), findsOneWidget);
    expect(find.text('Metro Cash & Carry Wholesale'), findsOneWidget);
    expect(find.text('Sri Krishna Agro Traders'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Cleared'));
    await tester.pumpAndSettle();

    expect(find.text('Metro Cash & Carry Wholesale'), findsNothing);
    expect(find.text('Sri Krishna Agro Traders'), findsOneWidget);
  });

  testWidgets('SupplierFormScreen validates required name and mobile number', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SupplierFormScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save Supplier'));
    await tester.pumpAndSettle();

    expect(find.text('Supplier name is required'), findsOneWidget);
    expect(find.text('Provide either a mobile number or an email address'), findsOneWidget);
  });

  testWidgets('SupplierDetailScreen displays General Info, Purchases, and Payment Ledger tabs',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SupplierDetailScreen(supplierId: 'sup-002')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Siddhi Vinayak Electronics'), findsWidgets);
    expect(find.text('General Info'), findsOneWidget);
    expect(find.text('Purchases'), findsOneWidget);
    expect(find.text('Payment Ledger'), findsOneWidget);

    await tester.tap(find.text('Payment Ledger'));
    await tester.pumpAndSettle();

    expect(find.text('ADJUSTED'), findsOneWidget);
    expect(find.textContaining('PRET-001'), findsOneWidget);
  });

  testWidgets('SupplierRecordPaymentSheet prevents overpayment above invoice balance',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SupplierRecordPaymentSheet(
              supplierId: 'sup-001',
              supplierName: 'Metro Cash & Carry Wholesale',
              initialPurchaseId: 'pur-002',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Enter amount > 28400 due
    final amountField = find.byType(TextFormField).first;
    await tester.enterText(amountField, '50000');
    await tester.tap(find.text('Confirm Payment'));
    await tester.pumpAndSettle();

    expect(find.textContaining('exceeds'), findsNothing);
    expect(find.textContaining('cannot exceed invoice balance'), findsOneWidget);
  });

  testWidgets('PurchasesScreen renders Purchases KPIs and hides PO & GRN UI', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: PurchasesScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Purchases'), findsOneWidget);
    expect(find.text('All Purchases'), findsWidgets);
    expect(find.text('Outstanding'), findsWidgets);
    expect(find.text('Purchase Returns'), findsWidgets);
    expect(find.text('Metro Cash & Carry Wholesale'), findsWidgets);

    expect(find.text('PO & GRN'), findsNothing);
    expect(find.byTooltip('Receive Goods (GRN)'), findsNothing);
    expect(find.byTooltip('Production Entry'), findsNothing);
  });

  testWidgets('PurchaseDetailScreen disables edit when returns exist and renders tabs',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: PurchaseDetailScreen(purchaseId: 'pur-003')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PUR-2026-079'), findsOneWidget);
    expect(find.text('Total Landed Cost'), findsOneWidget);
    expect(find.byTooltip('Edit Purchase'), findsNothing); // blocked because pur-003 has returns

    await tester.tap(find.text('Returns (1)'));
    await tester.pumpAndSettle();
    expect(find.text('PRET-2026-014'), findsOneWidget);
  });

  testWidgets('ReceiveGoodsScreen loads PO lines and Receive All populates remaining quantities',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: ReceiveGoodsScreen(poId: 'po-002')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Receive Goods · PO-2026-078'), findsOneWidget);
    await tester.tap(find.text('Receive All'));
    await tester.pumpAndSettle();

    expect(find.text('5'), findsWidgets);
    expect(find.text('10'), findsWidgets);
  });

  testWidgets('PurchaseFormScreen and PurchaseOrderFormScreen render cleanly on 360x820 mobile viewport',
      (tester) async {
    tester.view.physicalSize = const Size(720, 1640);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: PurchaseFormScreen(initialSupplierId: 'sup-001')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('New Direct Purchase'), findsOneWidget);
    expect(find.text('Metro Cash & Carry Wholesale'), findsOneWidget);
    expect(find.text('Confirm Purchase'), findsOneWidget);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: PurchaseOrderFormScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('New Purchase Order (PO)'), findsOneWidget);
    expect(find.text('Confirm PO'), findsOneWidget);
  });
}
