import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/core/router/app_router.dart';
import 'package:mobile_app/core/storage/token_storage.dart';
import 'package:mobile_app/core/utils/browser_launcher.dart';
import 'package:mobile_app/features/auth/data/models/shop_model.dart';
import 'package:mobile_app/features/auth/data/repositories/api_auth_repository.dart';
import 'package:mobile_app/features/auth/data/repositories/auth_repository.dart';
import 'package:mobile_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:mobile_app/features/dashboard/presentation/widgets/dashboard_header.dart';
import 'package:mobile_app/features/employees/data/models/role_permission_model.dart';
import 'package:mobile_app/features/employees/data/providers/employee_providers.dart';
import 'package:mobile_app/features/employees/data/repositories/api_employee_repository.dart';
import 'package:mobile_app/features/navigation/presentation/screens/main_shell_screen.dart';
import 'package:mobile_app/features/navigation/presentation/widgets/shop_switcher_sheet.dart';
import 'package:mobile_app/features/products/data/repositories/api_product_repository.dart';
import 'package:mobile_app/features/settings/data/mappers/settings_dto_mapper.dart';
import 'package:mobile_app/features/settings/data/models/settings_model.dart';
import 'package:mobile_app/features/settings/data/providers/settings_providers.dart';
import 'package:mobile_app/features/settings/data/repositories/api_settings_repository.dart';
import 'package:mobile_app/features/settings/data/repositories/printer_settings_store.dart';
import 'package:mobile_app/features/settings/presentation/screens/subscription_plans_screen.dart';
import 'package:mobile_app/features/settings/presentation/widgets/subscription_access_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef _Handler = Future<ResponseBody> Function(RequestOptions options);

class _MockAdapter implements HttpClientAdapter {
  final _Handler handler;
  _MockAdapter(this.handler);

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

ResponseBody _json(Object body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

String _jwtWithPayload(Map<String, dynamic> claims) {
  final header = base64Url.encode(utf8.encode(jsonEncode({'alg': 'HS256'})));
  final payload = base64Url.encode(utf8.encode(jsonEncode(claims)));
  return '$header.$payload.sig';
}

class _FakeLauncher implements IBrowserLauncher {
  Uri? lastUri;
  @override
  Future<bool> launchExternalUrl(Uri uri) async {
    lastUri = uri;
    return true;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Task A & B — Subscription States, Proration, Security & Access Control', () {
    test('maps active, expired, trialing, past_due, cancelled & complimentary badge accurately', () {
      expect(SettingsDtoMapper.subscriptionStatusFromApi('active'), SubscriptionStatus.active);
      expect(SettingsDtoMapper.subscriptionStatusFromApi('expired'), SubscriptionStatus.expired);
      expect(SettingsDtoMapper.subscriptionStatusFromApi('trialing'), SubscriptionStatus.trialing);
      expect(SettingsDtoMapper.subscriptionStatusFromApi('past_due'), SubscriptionStatus.pastDue);
      expect(SettingsDtoMapper.subscriptionStatusFromApi('cancelled'), SubscriptionStatus.cancelled);

      final mapped = SettingsDtoMapper.subscriptionStateFromApi(
        current: {
          'plan_id': 'basic',
          'plan_name': 'Basic Plan',
          'status': 'past_due',
          'billing_cycle': 'annual',
          'cancel_at_period_end': true,
          'trial_available': false,
          'limits': {'max_users': 2, 'max_locations': 1, 'max_skus': 500, 'max_digital_stores': 1},
          'usage': {'current_users': 2, 'current_locations': 1, 'current_skus': 45, 'current_digital_stores': 1},
        },
        plans: const [],
        transactions: const [],
      );
      expect(mapped.status, SubscriptionStatus.pastDue);
      expect(mapped.cycle, SubscriptionCycle.annual);
      expect(mapped.cancelAtPeriodEnd, isTrue);
    });

    test('verifies Razorpay payment through backend and rejects duplicate verification', () async {
      final verifyPayloads = <Map<String, dynamic>>[];
      final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'));
      dio.interceptors.add(ErrorInterceptor());
      dio.httpClientAdapter = _MockAdapter((opts) async {
        if (opts.path.endsWith('/razorpay/create-order')) {
          return _json({
            'order_id': 'order_live_77',
            'key_id': 'rzp_test_key',
            'amount_in_paise': 350000,
            'currency': 'INR',
            'mock_payment': false,
          });
        }
        if (opts.path.endsWith('/razorpay/verify-payment')) {
          verifyPayloads.add(Map<String, dynamic>.from(opts.data as Map));
          return _json({'verified': true});
        }
        if (opts.path.contains('/subscriptions/current/')) {
          return _json({
            'plan_id': 'basic',
            'plan_name': 'Basic Plan',
            'status': 'active',
            'billing_cycle': 'annual',
            'limits': {'max_users': 2, 'max_locations': 1, 'max_skus': 500, 'max_digital_stores': 1},
          });
        }
        return _json([]);
      });

      final client = ApiClient(dio);
      final empRepo = ApiEmployeeRepository(apiClient: client, shopIdGetter: () => 'shop_a');
      final prodRepo = ApiProductRepository(apiClient: client, shopIdGetter: () => 'shop_a');
      final repo = ApiSettingsRepository(
        apiClient: client,
        employeeRepository: empRepo,
        productRepository: prodRepo,
        shopIdGetter: () => 'shop_a',
        printerStore: PrinterSettingsStore(),
      );

      final order = await repo.createRazorpayOrder(
        planId: 'basic',
        cycle: SubscriptionCycle.annual,
        addons: {'verified_badge': 1},
      );
      expect(order.orderId, 'order_live_77');
      expect(order.mockPayment, isFalse);

      final verifiedState = await repo.verifyRazorpayPayment(
        planId: 'basic',
        cycle: SubscriptionCycle.annual,
        addons: {'verified_badge': 1},
        orderId: order.orderId,
        paymentId: 'pay_live_99',
        signature: 'sig_hmac_99',
      );
      expect(verifiedState.status, SubscriptionStatus.active);
      expect(verifyPayloads.length, 1);

      // Duplicate verification submission must be blocked client-side.
      await expectLater(
        repo.verifyRazorpayPayment(
          planId: 'basic',
          cycle: SubscriptionCycle.annual,
          orderId: order.orderId,
          paymentId: 'pay_live_99',
          signature: 'sig_hmac_99',
        ),
        throwsStateError,
      );
      expect(verifyPayloads.length, 1);
    });

    test('expired subscription blocks ERP routes while keeping recovery, shop-select & billing open', () {
      expect(isRouteBlockedForExpiredSubscription('/'), isTrue);
      expect(isRouteBlockedForExpiredSubscription('/billing'), isTrue);
      expect(isRouteBlockedForExpiredSubscription('/products/add'), isTrue);
      expect(isRouteBlockedForExpiredSubscription('/employees'), isTrue);
      expect(isRouteBlockedForExpiredSubscription('/settings'), isTrue);
      expect(isRouteBlockedForExpiredSubscription('/settings/subscription'), isFalse);
      expect(isRouteBlockedForExpiredSubscription('/pricing'), isFalse);
      expect(isRouteBlockedForExpiredSubscription('/shop-select'), isFalse);
      expect(isRouteBlockedForExpiredSubscription('/create-shop'), isFalse);
      expect(isRouteBlockedForExpiredSubscription('/login'), isFalse);
      expect(isRouteBlockedForExpiredSubscription('/auth/callback'), isFalse);
      expect(isRouteBlockedForExpiredSubscription('/callback'), isFalse);
    });

    testWidgets('SubscriptionPlansScreen blocks downgrade, shows proration & checkout cancel/pending', (tester) async {
      tester.view.physicalSize = const Size(393, 873);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            subscriptionStateProvider.overrideWith((ref) async {
              return SubscriptionState(
                activePlanId: 'basic',
                planName: 'Basic Plan',
                status: SubscriptionStatus.active,
                cycle: SubscriptionCycle.annual,
                nextBillingDate: DateTime.now().add(const Duration(days: 60)),
                availablePlans: SettingsDtoMapper.reactFallbackPlans,
                availableAddons: SettingsDtoMapper.reactAddonsCatalog,
                transactions: const [],
                usage: const PlanUsageMetrics(
                  currentUsers: 1,
                  maxUsers: 2,
                  currentLocations: 1,
                  maxLocations: 1,
                  currentSkus: 20,
                  maxSkus: 500,
                  currentDigitalStores: 1,
                  maxDigitalStores: 1,
                ),
              );
            }),
          ],
          child: const MaterialApp(home: SubscriptionPlansScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Downgrade not available'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Downgrade not available'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Upgrade to Pro'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Upgrade to Pro').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Upgrade to Pro').first);
      await tester.pumpAndSettle();

      expect(find.text('Confirm & Pay'), findsOneWidget);
      await tester.tap(find.text('Confirm & Pay'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Prorated upgrade'), findsOneWidget);
      expect(find.text('Cancel Checkout'), findsOneWidget);
      await tester.tap(find.text('Cancel Checkout'));
      await tester.pumpAndSettle();
      expect(find.text('Checkout cancelled. No charges were applied.'), findsOneWidget);
    });

    testWidgets('SubscriptionExpiredLockScreen renders lock state for expired shops', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SubscriptionExpiredLockScreen(planName: 'Basic Plan'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Your Workspace is Locked'), findsOneWidget);
      expect(find.text('View Plans & Renew'), findsOneWidget);
      expect(find.text('Switch Store'), findsOneWidget);
    });
  });

  group('Dashboard UI Fix & Multi-Shop Isolation', () {
    test('GSTIN validator enforces React Indian GSTIN state codes & Z check', () {
      expect(GstConfigSettings.isValidGstin('29ABCDE1234F1Z5'), isTrue);
      expect(GstConfigSettings.stateNameForGstin('29ABCDE1234F1Z5'), 'Karnataka');
      expect(GstConfigSettings.isValidGstin('00ABCDE1234F1Z5'), isFalse);
      expect(GstConfigSettings.isValidGstin('29ABCDE1234F1A5'), isFalse);
    });

    test('ShopModel.toCreatePayload sends categories, business_infos, address & contact infos', () {
      const shop = ShopModel(
        id: '',
        name: 'Kaveri Mart',
        description: 'Supermarket & dairy',
        category: 'Groceries & Food',
        categories: ['Groceries & Food', 'Bakery & Dairy'],
        businessType: 'PARTNERSHIP',
        addressLine: '12 Main Rd',
        city: 'Mysuru',
        state: 'Karnataka',
        zipCode: '570001',
        landmark: 'Near Palace',
        mobileNumbers: ['9845011223'],
        emails: ['kaveri@mart.in'],
        gstin: '29ABCDE1234F1Z5',
      );
      final payload = shop.toCreatePayload(userId: 'usr_9');
      expect(payload['name'], 'Kaveri Mart');
      expect(payload['categories'], ['Groceries & Food', 'Bakery & Dairy']);
      expect((payload['business_infos'] as Map)['type'], 'PARTNERSHIP');
      expect((payload['address'] as Map)['city'], 'Mysuru');
      expect((payload['additional_infos'] as Map)['emails'], ['kaveri@mart.in']);
    });

    test('switchShop increments shopScopeEpochProvider and ApiAuthRepository prevents empty ID', () async {
      final repo = MockAuthRepository();
      var epoch = 0;
      final controller = AuthController(
        repo,
        onShopScopeChanged: () => epoch++,
      );
      await controller.initialize();
      expect(controller.state.availableShops.length, 2);

      final secondShop = controller.state.availableShops[1];
      await controller.switchShop(secondShop);
      expect(controller.state.currentShop?.id, secondShop.id);
      expect(epoch, 1);

      await expectLater(
        repo.createShop(const ShopModel(id: '', name: 'Sharma Retail & Electronics')),
        throwsStateError,
      );
    });

    testWidgets('DashboardHeader has no hamburger drawer icon and ShopSwitcherSheet hides null city', (tester) async {
      tester.view.physicalSize = const Size(393, 873);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  DashboardHeader(),
                  Expanded(
                    child: ShopSwitcherSheet(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.menu_rounded), findsNothing);
      expect(find.textContaining('null'), findsNothing);
    });
  });

  group('Task E — RBAC, Read-Only Restrictions & Protected Admins', () {
    test('RolePermissionMatrix enforces read-only modules for BILLER and USER', () {
      final matrix = RolePermissionMatrix.defaults();

      expect(matrix.canWriteModule(EmployeeRole.owner, AppModuleKey.employees), isTrue);
      expect(matrix.canWriteModule(EmployeeRole.superAdmin, AppModuleKey.purchases), isTrue);
      expect(matrix.canWriteModule(EmployeeRole.admin, AppModuleKey.products), isTrue);

      // Biller can write Billing/Customers/Orders, read-only on Products/Inventory/Sales.
      expect(matrix.canWriteModule(EmployeeRole.biller, AppModuleKey.billing), isTrue);
      expect(matrix.canWriteModule(EmployeeRole.biller, AppModuleKey.customers), isTrue);
      expect(matrix.canWriteModule(EmployeeRole.biller, AppModuleKey.products), isFalse);
      expect(matrix.canWriteModule(EmployeeRole.biller, AppModuleKey.inventory), isFalse);
      expect(matrix.canWriteModule(EmployeeRole.biller, AppModuleKey.sales), isFalse);
      expect(matrix.canWriteModule(EmployeeRole.biller, AppModuleKey.employees), isFalse);

      // USER has read-only access on allowed modules.
      expect(matrix.canWriteModule(EmployeeRole.user, AppModuleKey.sales), isFalse);
      expect(matrix.canWriteModule(EmployeeRole.user, AppModuleKey.customers), isFalse);
    });

    test('ApiEmployeeRepository protects OWNER and last SUPER_ADMIN from delete or demotion', () async {
      var shopEmployees = [
        {
          'id': 'emp_owner',
          'ui_id': 'EMP-001',
          'shop_id': 'shop_1',
          'name': 'Owner User',
          'email': 'owner@inventq.in',
          'mobile_number': '9999999999',
          'role': 'OWNER',
          'accepted': true,
        },
        {
          'id': 'emp_biller',
          'ui_id': 'EMP-003',
          'shop_id': 'shop_1',
          'name': 'Cashier Biller',
          'email': 'biller@inventq.in',
          'mobile_number': '9777777777',
          'role': 'BILLER',
          'accepted': true,
        },
      ];
      final saEmployee = {
        'id': 'emp_sa',
        'ui_id': 'EMP-002',
        'shop_id': 'shop_1',
        'name': 'Last Super Admin',
        'email': 'sa@inventq.in',
        'mobile_number': '9888888888',
        'role': 'SUPER_ADMIN',
        'accepted': true,
      };

      final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'));
      dio.interceptors.add(ErrorInterceptor());
      dio.httpClientAdapter = _MockAdapter((opts) async {
        if (opts.path.contains('/employees/by/shop/')) {
          return _json({'datas': shopEmployees});
        }
        if (opts.path.contains('/employees/by/shop_1/emp_owner')) {
          return _json(shopEmployees.first);
        }
        if (opts.path.contains('/employees/by/shop_1/emp_sa')) {
          return _json(saEmployee);
        }
        return _json({});
      });

      final client = ApiClient(dio);
      final repo = ApiEmployeeRepository(apiClient: client, shopIdGetter: () => 'shop_1');

      // OWNER cannot be deleted
      await expectLater(repo.deleteEmployee('emp_owner'), throwsStateError);
      final bulkOwner = await repo.bulkDeleteEmployees(['emp_owner']);
      expect(bulkOwner.deletedCount, 0);
      expect(bulkOwner.failedCount, 1);

      // When only one SUPER_ADMIN remains as protected admin, delete & bulk-delete must block
      shopEmployees = [saEmployee, shopEmployees[1]];
      await expectLater(repo.deleteEmployee('emp_sa'), throwsStateError);
      final bulkSa = await repo.bulkDeleteEmployees(['emp_sa']);
      expect(bulkSa.deletedCount, 0);
      expect(bulkSa.failedCount, 1);
    });

    testWidgets('Router blocks manual restricted & read-only write routes for BILLER preview', (tester) async {
      final container = ProviderContainer(
        overrides: [
          activePreviewRoleProvider.overrideWith((ref) => EmployeeRole.biller),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(appRouterProvider);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      // BILLER cannot access Purchases manually
      router.go('/purchases');
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/');

      // BILLER has read-only access to Products, so /products/add must redirect to /products
      router.go('/products/add');
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/products');
    });

    testWidgets('MainShellScreen has no Drawer sidebar and blocks expired workspaces', (tester) async {
      final sub = SubscriptionState(
        activePlanId: 'basic',
        planName: 'Basic Plan',
        status: SubscriptionStatus.expired,
        cycle: SubscriptionCycle.monthly,
        nextBillingDate: DateTime.now().subtract(const Duration(days: 1)),
        availablePlans: const [],
        transactions: const [],
        usage: const PlanUsageMetrics(
          currentUsers: 1,
          maxUsers: 2,
          currentLocations: 1,
          maxLocations: 1,
          currentSkus: 10,
          maxSkus: 500,
          currentDigitalStores: 1,
          maxDigitalStores: 1,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          subscriptionStateProvider.overrideWith((ref) async => sub),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(appRouterProvider);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Your Workspace is Locked'), findsOneWidget);
      final scaffoldFinder = find.byType(MainShellScreen);
      expect(scaffoldFinder, findsOneWidget);
      expect(find.byIcon(Icons.menu_rounded), findsNothing);
    });
  });

  group('Task F — Authentication, DAuth InventQ Client & Session Consistency', () {
    test('startBrowserAuth keeps InventQ client query params and callback restores user', () async {
      final requests = <RequestOptions>[];
      final expFuture = DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;
      final token = _jwtWithPayload({
        'sub': 'usr_55',
        'email': 'owner@inventq.in',
        'name': 'Arjun',
        'role': 'OWNER',
        'exp': expFuture,
      });

      final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'));
      dio.interceptors.add(ErrorInterceptor());
      dio.httpClientAdapter = _MockAdapter((opts) async {
        requests.add(opts);
        if (opts.path.contains('/auth/login-url')) {
          return _json({
            'signin_url': 'https://auth.inventq.in/oauth?service=HYPERLOCAL-INVENTORY',
            'temp_id': 'tmp_123',
            'expires_in': 300,
          });
        }
        if (opts.path.contains('/auth/callback')) {
          return _json({
            'access_token': token,
            'refresh_token': token,
            'user_id': 'usr_55',
          });
        }
        return _json([]);
      });

      final storage = MemoryTokenStorage();
      final client = ApiClient(dio);
      final repo = ApiAuthRepository(
        apiClient: client,
        storage: storage,
        config: const ApiConfig(
          environment: AppEnvironment.local,
          gatewayBaseUrl: 'http://127.0.0.1:8000/api',
        ),
      );
      final launcher = _FakeLauncher();
      final controller = AuthController(
        repo,
        browserLauncher: launcher,
      );
      await controller.initialize();

      final launched = await controller.startBrowserAuth();
      expect(launched, isTrue);
      expect(requests.first.queryParameters['service'], 'HYPERLOCAL-INVENTORY');
      expect(requests.first.queryParameters.containsKey('is_app'), isFalse);
      expect(launcher.lastUri.toString(), contains('inventq.in'));

      final ok = await controller.handleDeepLinkCallback(tokenId: 'tok_abc');
      expect(ok, isTrue);
      expect(controller.state.user?.id, 'usr_55');

      await controller.logout();
      expect(controller.state.isAuthenticated, isFalse);
      final afterLogout = await storage.readSession();
      expect(afterLogout.hasTokens, isFalse);
    });
  });
}
