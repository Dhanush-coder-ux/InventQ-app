import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mobile_app/app.dart';
import 'package:mobile_app/core/widgets/app_button.dart';
import 'package:mobile_app/core/widgets/app_text_field.dart';
import 'package:mobile_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:mobile_app/features/auth/presentation/screens/login_screen.dart';
import 'package:mobile_app/features/billing/data/models/payment_split_model.dart';
import 'package:mobile_app/features/customers/data/models/customer_ledger_model.dart';
import 'package:mobile_app/features/customers/data/repositories/customer_repository.dart';
import 'package:mobile_app/features/customers/presentation/screens/customer_detail_screen.dart';
import 'package:mobile_app/features/inventory/data/repositories/inventory_repository.dart';
import 'package:mobile_app/features/products/presentation/screens/product_detail_screen.dart';
import 'package:mobile_app/features/purchases/data/models/purchase_model.dart';
import 'package:mobile_app/features/purchases/data/repositories/purchase_repository.dart';
import 'package:mobile_app/features/sales/data/models/return_request_model.dart';
import 'package:mobile_app/features/sales/data/repositories/sales_repository.dart';
import 'package:mobile_app/features/suppliers/data/repositories/supplier_repository.dart';
import 'package:mobile_app/features/suppliers/presentation/screens/supplier_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _waitFor(
  WidgetTester tester,
  bool Function() predicate, {
  Duration timeout = const Duration(seconds: 25),
  String description = 'condition',
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 250));
    if (predicate()) return;
  }
  throw TestFailure('Timed out waiting for $description');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const email = String.fromEnvironment('TEST_EMAIL');
  const password = String.fromEnvironment('TEST_PASSWORD');
  const targetShopId = String.fromEnvironment(
    'TEST_SHOP_ID',
    defaultValue: 'da5139d0-ffa1-4e44-baf7-526671089b51',
  );

  testWidgets(
    'Step 5: Customer & Supplier settlements, Sale & Purchase returns, and detail screens',
    (tester) async {
      assert(email.isNotEmpty, 'Pass --dart-define=TEST_EMAIL=...');
      assert(password.isNotEmpty, 'Pass --dart-define=TEST_PASSWORD=...');

      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const InventQApp(),
        ),
      );
      await _waitFor(
        tester,
        () => find.byType(LoginScreen).evaluate().isNotEmpty,
        description: 'LoginScreen',
      );

      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(AppTextField, 'Email *'),
          matching: find.byType(TextFormField),
        ),
        email,
      );
      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(AppTextField, 'Password *'),
          matching: find.byType(TextFormField),
        ),
        password,
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(AppButton, 'Sign In to Store'));

      await _waitFor(
        tester,
        () =>
            container.read(authControllerProvider).isAuthenticated &&
            find.byType(LoginScreen).evaluate().isEmpty,
        timeout: const Duration(seconds: 30),
        description: 'login redirect',
      );

      final auth = container.read(authControllerProvider);
      final targetShop = auth.availableShops.firstWhere(
        (s) => s.id == targetShopId,
      );
      await container
          .read(authControllerProvider.notifier)
          .switchShop(targetShop);
      await tester.pump(const Duration(seconds: 2));

      final custRepo = container.read(customerRepositoryProvider);
      final supRepo = container.read(supplierRepositoryProvider);
      final salesRepo = container.read(salesRepositoryProvider);
      final purRepo = container.read(purchaseRepositoryProvider);
      final movRepo = container.read(inventoryRepositoryProvider);

      // Load created entities
      final customer = (await custRepo.getCustomers(
        query: 'QA GST Buyer',
      )).first;
      final supplier = (await supRepo.getSuppliers()).firstWhere(
        (s) => s.uiId == 'SUP-3A0DD3' || s.name.contains('QA GST Wholesale'),
      );
      final sale = (await salesRepo.getSales()).firstWhere(
        (o) => o.uiId == 'ORD-1',
      );
      final purchase = (await purRepo.getPurchases()).firstWhere(
        (p) => p.uiId == 'PUR-2',
      );
      debugPrint(
        '[LOADED] cust=${customer.uiId}(out=${customer.outstanding}) '
        'sup=${supplier.uiId}(out=${supplier.outstanding}) '
        'sale=${sale.uiId}(paid=${sale.paidAmount}, rem=${sale.remainingAmount}) '
        'pur=${purchase.uiId}(grand=${purchase.grandTotal}, paid=${purchase.paidAmount})',
      );

      // 1. Customer Payment Settlement (₹235 UPI against ORD-1)
      try {
        final updatedCust = await custRepo.recordPayment(
          PaymentCollectionRequest(
            customerId: customer.id,
            orderId: sale.id,
            invoiceNo: sale.uiId,
            amount: 235,
            paymentMethod: 'UPI',
            notes: 'QA partial settlement',
            orderOutstanding: sale.remainingAmount ?? 635,
          ),
        );
        final custLedger = await custRepo.getClearingHistory(customer.id);
        debugPrint(
          '[CUST PAY OK] out=${updatedCust.outstanding} ledgerCount=${custLedger.length} '
          'latest="${custLedger.isNotEmpty ? '${custLedger.first.invoiceNo}:${custLedger.first.clearedAmount ?? custLedger.first.paidAmount}' : 'none'}"',
        );
      } catch (e) {
        debugPrint('[CUST PAY ERR] $e');
      }

      // 2. Supplier Payment Settlement (₹1300 BANK against PUR-2)
      try {
        final updatedPur = await purRepo.recordPayment(
          supplierId: supplier.id,
          purchaseId: purchase.id,
          amount: 1300,
          method: PurchasePaymentMethod.bank,
          referenceNo: 'NEFT-QA-01',
          notes: 'QA partial supplier payment',
        );
        final supLedger = await supRepo.getSupplierLedger(supplier.id);
        debugPrint(
          '[SUP PAY OK] purPaid=${updatedPur.paidAmount} ledgerCount=${supLedger.length} '
          'latest="${supLedger.isNotEmpty ? '${supLedger.first.referenceNo}:${supLedger.first.amount}' : 'none'}"',
        );
      } catch (e) {
        debugPrint('[SUP PAY ERR] $e');
      }

      // 3. Sale Return (1 unit of Batch Item from ORD-1)
      try {
        final batchLine = sale.items.firstWhere(
          (i) => i.name.contains('Batch Item 1141'),
        );
        final retSale = await salesRepo.processReturn(
          ReturnRequestModel(
            orderId: sale.id,
            mode: ReturnMode.refund,
            items: [
              ReturnItemSelection(
                itemId: batchLine.id,
                productId: batchLine.productId,
                returnQty: 1,
                unit: batchLine.unit,
                reason: ReturnReason.customerRequest,
              ),
            ],
            settlementPayments: const [
              PaymentSplitModel(mode: PaymentMode.cash, amount: 180),
            ],
            notes: 'QA sale return',
          ),
        );
        debugPrint(
          '[SALE RETURN OK] sale=${retSale.uiId} status=${retSale.status} returns=${retSale.returns.length}',
        );
      } catch (e) {
        debugPrint('[SALE RETURN ERR] $e');
      }

      // 4. Purchase Return (1 unit of Simple Kg from PUR-2)
      try {
        final kgLine = purchase.items.firstWhere(
          (i) => i.name.contains('Simple Kg 1141'),
        );
        final purRet = await purRepo.createPurchaseReturn(
          purchaseId: purchase.id,
          items: [
            PurchaseReturnItemModel(
              purchaseItemId: kgLine.id,
              productId: kgLine.productId,
              productName: kgLine.name,
              unit: kgLine.unit,
              returnedQty: 1,
              unitBuyPrice: kgLine.buyPrice,
              gstRate: kgLine.gstRate,
              baseAmount: 95.24,
              gstAmount: 4.76,
              lineReturnTotal: 100.0,
            ),
          ],
          reason: 'QA purchase return',
          notes: 'Returning 1 kg',
          refundMethod: PurchasePaymentMethod.cash,
        );
        debugPrint(
          '[PUR RETURN OK] ui_id=${purRet.uiId} val=${purRet.returnValue} '
          'adj=${purRet.adjustedAgainstOutstanding} cash=${purRet.cashRefund}',
        );
      } catch (e) {
        debugPrint('[PUR RETURN ERR] $e');
      }

      await tester.pump(const Duration(seconds: 3));

      // 5. Open live screens to verify zero overflows
      final ctx1 = tester.element(find.byType(Scaffold).first);
      GoRouter.of(ctx1).push('/customers/${customer.id}');
      await _waitFor(
        tester,
        () => find.byType(CustomerDetailScreen).evaluate().isNotEmpty,
        description: 'CustomerDetailScreen',
      );
      await tester.pump(const Duration(seconds: 2));
      debugPrint('[UI] CustomerDetailScreen OK');

      final ctx2 = tester.element(find.byType(Scaffold).first);
      GoRouter.of(ctx2).push('/suppliers/${supplier.id}');
      await _waitFor(
        tester,
        () => find.byType(SupplierDetailScreen).evaluate().isNotEmpty,
        description: 'SupplierDetailScreen',
      );
      await tester.pump(const Duration(seconds: 2));
      debugPrint('[UI] SupplierDetailScreen OK');

      final ctx3 = tester.element(find.byType(Scaffold).first);
      GoRouter.of(ctx3).push('/products/73420ad5-6af4-4b1b-b16d-271ff0653351');
      await _waitFor(
        tester,
        () => find.byType(ProductDetailScreen).evaluate().isNotEmpty,
        description: 'ProductDetailScreen',
      );
      await tester.pump(const Duration(seconds: 2));
      debugPrint('[UI] ProductDetailScreen OK');

      // 6. Inspect latest stock movements
      final movs = await movRepo.getStockMovements();
      for (final m in movs.take(8)) {
        debugPrint(
          '[MOV] ${m.reference} type=${m.type.label} product="${m.productName}" '
          'qty=${m.quantity} (${m.stocksBefore}->${m.stocksAfter})',
        );
      }
    },
  );
}
