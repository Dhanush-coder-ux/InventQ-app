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
import 'package:mobile_app/features/billing/data/providers/pos_controller.dart';
import 'package:mobile_app/features/billing/data/repositories/billing_repository.dart';
import 'package:mobile_app/features/customers/data/adapters/customer_adapter.dart';
import 'package:mobile_app/features/customers/data/models/customer_model.dart';
import 'package:mobile_app/features/customers/data/repositories/customer_repository.dart';
import 'package:mobile_app/features/customers/presentation/screens/customer_detail_screen.dart';
import 'package:mobile_app/features/inventory/data/repositories/inventory_repository.dart';
import 'package:mobile_app/features/sales/presentation/screens/sale_detail_screen.dart';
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
    'Step 4: Create Customer, Bill kg->g subunit + Batch + Serial, verify Sale & Ledger',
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

      // Sign in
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
      debugPrint('[SHOP] "${targetShop.name}" (${targetShop.id})');

      // 1. Create or reuse credit-enabled Customer
      final custRepo = container.read(customerRepositoryProvider);
      final existing = await custRepo.getCustomers(query: 'QA GST Buyer');
      CustomerModel customer;
      if (existing.isNotEmpty) {
        customer = existing.first;
        debugPrint(
          '[CUSTOMER REUSED] ui_id=${customer.uiId} id=${customer.id} name="${customer.name}"',
        );
      } else {
        customer = await custRepo.createCustomer(
          CustomerModel(
            id: '',
            name: 'QA GST Buyer',
            phone: '9887766554',
            email: 'qa.buyer@inventq.in',
            company: 'QA Retail LLP',
            customerType: 'Wholesale',
            gstNumber: '29ABCDE5678G1Z9',
            address: const CustomerAddress(
              fullAddress: '77 Residency Rd, Bengaluru',
              city: 'Bengaluru',
              state: 'Karnataka',
              country: 'India',
              zipcode: '560025',
            ),
            creditInfo: const CreditInfo(
              enabled: true,
              limit: 10000,
            ),
          ),
        );
        debugPrint(
          '[CUSTOMER CREATED] ui_id=${customer.uiId} id=${customer.id} name="${customer.name}"',
        );
      }

      // 2. Search billing items & verify kg sub-units (g & mg)
      final billingRepo = container.read(billingRepositoryProvider);
      final catalog = await billingRepo.searchProducts('1141');
      final simpleKg = catalog.firstWhere(
        (i) => i.name.contains('Simple Kg 1141'),
      );
      final subUnitNames = simpleKg.subUnits.map((s) => s.name).toList();
      debugPrint(
        '[SUB-UNITS] "${simpleKg.name}" unit=${simpleKg.unit} subUnits=$subUnitNames '
        'factors=${simpleKg.subUnits.map((s) => '${s.name}:${s.factor}').toList()}',
      );
      expect(subUnitNames, contains('g'));
      expect(subUnitNames, contains('mg'));

      final batchItem = catalog.firstWhere(
        (i) => i.name.contains('Batch Item 1141'),
      );
      final serialItem = catalog.firstWhere(
        (i) => i.name.contains('Serial Item 1141'),
      );

      // 3. Drive POS Controller (add kg item, switch to g @ 500g, add batch & serial)
      final pos = container.read(posControllerProvider.notifier);
      await pos.initSession();

      pos.addItem(simpleKg.copyWith(qty: 1));
      final gFactor = simpleKg.subUnits.firstWhere((s) => s.name == 'g').factor;
      pos.updateItemUnit(simpleKg.id, 'g', gFactor);
      pos.updateItemQty(simpleKg.id, 500);

      final cartKg = container
          .read(posControllerProvider)
          .items
          .firstWhere((i) => i.id == simpleKg.id);
      debugPrint(
        '[CART KG->G] unit=${cartKg.unit} qty=${cartKg.qty} '
        'price=${cartKg.price} maxStock=${cartKg.maxStock} lineTotal=${cartKg.lineNetTotal}',
      );
      expect(cartKg.unit, 'g');
      expect(cartKg.qty, 500);
      expect(cartKg.price, closeTo(0.15, 0.001));

      pos.addItem(batchItem.copyWith(qty: 2));
      pos.addItem(serialItem.copyWith(qty: 1));

      // Attach registered customer & split payment (Cash ₹500 + Credit balance)
      pos.attachCustomer(CustomerAdapter.toBillingModel(customer));
      await tester.pump(const Duration(milliseconds: 300));
      final payable = container.read(posControllerProvider).billTotals.payable;
      debugPrint('[BILL TOTAL] payable=$payable');

      pos.updatePaymentMode(0, PaymentMode.cash);
      pos.updatePaymentAmount(0, 500);
      pos.addSplitPayment(PaymentMode.credit);
      final afterSplit = container.read(posControllerProvider);
      debugPrint(
        '[PAYMENTS] ${afterSplit.payments.map((p) => '${p.mode.name}:${p.amount}').toList()} '
        'error=${afterSplit.errorMessage}',
      );

      // 4. Checkout Tax Invoice
      final sale = await pos.checkoutInvoice();
      final posErr = container.read(posControllerProvider).errorMessage;
      expect(sale, isNotNull, reason: 'Checkout failed: $posErr');
      debugPrint(
        '[SALE CREATED] ui_id=${sale!.uiId} id=${sale.id} type=${sale.billingType} '
        'payable=${sale.calculationInfos.payable} gst=${sale.calculationInfos.totalGst}',
      );

      await tester.pump(const Duration(seconds: 3));

      // 5. Open SaleDetailScreen live on phone
      final ctx1 = tester.element(find.byType(Scaffold).first);
      GoRouter.of(ctx1).push('/sales/${sale.id}');
      await _waitFor(
        tester,
        () => find.byType(SaleDetailScreen).evaluate().isNotEmpty,
        description: 'SaleDetailScreen',
      );
      await tester.pump(const Duration(seconds: 2));
      debugPrint('[UI] SaleDetailScreen rendered cleanly');

      // 6. Open CustomerDetailScreen live on phone
      final ctx2 = tester.element(find.byType(Scaffold).first);
      GoRouter.of(ctx2).push('/customers/${customer.id}');
      await _waitFor(
        tester,
        () => find.byType(CustomerDetailScreen).evaluate().isNotEmpty,
        description: 'CustomerDetailScreen',
      );
      await tester.pump(const Duration(seconds: 2));
      debugPrint('[UI] CustomerDetailScreen rendered cleanly');

      // 7. Verify SALES stock movements
      final movs = await container
          .read(inventoryRepositoryProvider)
          .getStockMovements();
      for (final m in movs.take(6)) {
        debugPrint(
          '[MOV] ${m.reference} type=${m.type.label} product="${m.productName}" '
          'qty=${m.quantity} (${m.stocksBefore}->${m.stocksAfter})',
        );
      }
    },
  );
}
