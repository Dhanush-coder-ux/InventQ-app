import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mobile_app/app.dart';
import 'package:mobile_app/core/widgets/app_button.dart';
import 'package:mobile_app/core/widgets/app_text_field.dart';
import 'package:mobile_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:mobile_app/features/auth/presentation/screens/create_shop_screen.dart';
import 'package:mobile_app/features/auth/presentation/screens/login_screen.dart';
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
  const shopNameArg = String.fromEnvironment('TEST_SHOP_NAME');
  const gstinArg = String.fromEnvironment(
    'TEST_GSTIN',
    defaultValue: '29ABCDE1234F1Z5',
  );

  testWidgets('Step 1: Sign in and create a GST shop on device', (
    tester,
  ) async {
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
    debugPrint('[STEP 1] LoginScreen visible');

    // Fill email & password
    final emailField = find.widgetWithText(AppTextField, 'Email *');
    final passField = find.widgetWithText(AppTextField, 'Password *');
    expect(emailField, findsOneWidget);
    expect(passField, findsOneWidget);

    await tester.enterText(
      find.descendant(of: emailField, matching: find.byType(TextFormField)),
      email,
    );
    await tester.enterText(
      find.descendant(of: passField, matching: find.byType(TextFormField)),
      password,
    );
    await tester.pump();

    final signInBtn = find.widgetWithText(AppButton, 'Sign In to Store');
    await tester.ensureVisible(signInBtn);
    await tester.tap(signInBtn);
    debugPrint('[STEP 2] Tapped Sign In to Store');

    await _waitFor(
      tester,
      () {
        final auth = container.read(authControllerProvider);
        return auth.isAuthenticated &&
            find.byType(LoginScreen).evaluate().isEmpty;
      },
      timeout: const Duration(seconds: 30),
      description: 'authentication redirect',
    );
    final authAfterLogin = container.read(authControllerProvider);
    debugPrint(
      '[STEP 2 OK] Authenticated user=${authAfterLogin.user?.email} '
      'shops=${authAfterLogin.availableShops.length}',
    );

    // Navigate to /create-shop if not already there
    if (find.byType(CreateShopScreen).evaluate().isEmpty) {
      final ctx = tester.element(find.byType(Scaffold).first);
      GoRouter.of(ctx).push('/create-shop');
      await _waitFor(
        tester,
        () => find.byType(CreateShopScreen).evaluate().isNotEmpty,
        description: 'CreateShopScreen',
      );
    }
    debugPrint('[STEP 3] CreateShopScreen visible');

    // Wait for business categories to load from backend
    await _waitFor(
      tester,
      () => find.text('Select categories').evaluate().isNotEmpty,
      timeout: const Duration(seconds: 20),
      description: 'business categories loaded',
    );

    final stamp = DateTime.now();
    final shopName = shopNameArg.isNotEmpty
        ? shopNameArg
        : 'InventQ GST QA ${stamp.hour.toString().padLeft(2, '0')}${stamp.minute.toString().padLeft(2, '0')}${stamp.second.toString().padLeft(2, '0')}';

    Future<void> fillLabeled(String label, String value) async {
      final field = find.widgetWithText(AppTextField, label);
      await tester.ensureVisible(field);
      await tester.pump();
      await tester.enterText(
        find.descendant(of: field, matching: find.byType(TextFormField)),
        value,
      );
      await tester.pump();
    }

    await fillLabeled('Store Name *', shopName);
    await fillLabeled(
      'Business Description (Optional)',
      'Step-by-step live GST shop QA test',
    );

    // Select first business category
    final catInput = find.text('Select categories');
    await tester.ensureVisible(catInput);
    await tester.tap(catInput);
    await _waitFor(
      tester,
      () => find.byType(CheckboxListTile).evaluate().isNotEmpty,
      description: 'category checklist sheet',
    );
    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, 'Apply'));
    await _waitFor(
      tester,
      () => find.widgetWithText(AppButton, 'Apply').evaluate().isEmpty,
      description: 'category sheet closed',
    );
    debugPrint('[STEP 3 OK] Selected business category');

    // Fill contact & location fields
    await fillLabeled('Street / Full Address *', '42 100 Ft Rd, Indiranagar');
    await fillLabeled('PIN Code *', '560038');
    await fillLabeled('Landmark', 'Near Metro Station');
    await fillLabeled('City / Locality *', 'Bengaluru');
    await fillLabeled('State *', 'Karnataka');
    await fillLabeled('Store Phone', '9876543210');
    await fillLabeled('Contact Email', email);

    // Enable GST Registered Entity
    final gstSwitch = find.widgetWithText(
      SwitchListTile,
      'GST Registered Entity',
    );
    await tester.ensureVisible(gstSwitch);
    await tester.pump();
    await tester.tap(gstSwitch);
    await tester.pump(const Duration(milliseconds: 300));
    await _waitFor(
      tester,
      () => find.widgetWithText(AppTextField, '15-Digit GSTIN *').evaluate().isNotEmpty,
      description: '15-Digit GSTIN field visible',
    );
    await fillLabeled('15-Digit GSTIN *', gstinArg);
    debugPrint('[STEP 4] Enabled GST and entered GSTIN=$gstinArg');

    // Hide keyboard before launching
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 300));

    final launchBtn = find.widgetWithText(AppButton, 'Launch Store');
    await tester.ensureVisible(launchBtn);
    await tester.pump();
    await tester.tap(launchBtn);
    debugPrint('[STEP 5] Tapped Launch Store');

    // Wait for created shop to become active
    await _waitFor(
      tester,
      () {
        final auth = container.read(authControllerProvider);
        return auth.currentShop?.name == shopName;
      },
      timeout: const Duration(seconds: 30),
      description: 'created GST shop active',
    );

    final created = container.read(authControllerProvider).currentShop!;
    debugPrint(
      '[SUCCESS] Created GST shop id=${created.id} name="${created.name}" '
      'gstin="${created.gstin}" city="${created.city}" state="${created.state}" '
      'categories=${created.categories}',
    );
    expect(created.gstin, gstinArg.toUpperCase());
    expect(created.name, shopName);

    // Leave the created dashboard visible for 3 seconds on phone
    await tester.pump(const Duration(seconds: 3));
  });
}
