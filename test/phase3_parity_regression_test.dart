import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/notifications/app_toast.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/interceptors/auth_context_interceptor.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/core/router/app_router.dart';
import 'package:mobile_app/core/storage/token_storage.dart';
import 'package:mobile_app/features/auth/data/models/shop_model.dart';
import 'package:mobile_app/features/auth/data/repositories/api_auth_repository.dart';
import 'package:mobile_app/features/auth/data/repositories/auth_repository.dart';
import 'package:mobile_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:mobile_app/features/dashboard/presentation/widgets/dashboard_header.dart';
import 'package:mobile_app/features/employees/data/models/employee_model.dart';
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

    test('subscription mutations are unsupported by the inventq backend', () async {
      final calls = <String>[];
      final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8080/api/v1'));
      dio.interceptors.add(ErrorInterceptor());
      dio.httpClientAdapter = _MockAdapter((opts) async {
        calls.add('${opts.method} ${opts.path}');
        return _json([]);
      });

      final client = ApiClient(dio);
      final repo = ApiSettingsRepository(
        apiClient: client,
        employeeRepository: ApiEmployeeRepository(
          apiClient: client,
          shopIdGetter: () => 'shop_a',
        ),
        productRepository: ApiProductRepository(
          apiClient: client,
          shopIdGetter: () => 'shop_a',
        ),
        shopIdGetter: () => 'shop_a',
        printerStore: PrinterSettingsStore(),
      );

      Matcher unsupported() =>
          isA<ApiException>().having((e) => e.statusCode, 'status', 501);

      await expectLater(
        repo.createRazorpayOrder(
          planId: 'basic',
          cycle: SubscriptionCycle.annual,
          addons: {'verified_badge': 1},
        ),
        throwsA(unsupported()),
      );
      await expectLater(
        repo.verifyRazorpayPayment(
          planId: 'basic',
          cycle: SubscriptionCycle.annual,
          orderId: 'order_live_77',
          paymentId: 'pay_live_99',
          signature: 'sig_hmac_99',
        ),
        throwsA(unsupported()),
      );
      await expectLater(
        repo.switchPlan('basic', SubscriptionCycle.monthly),
        throwsA(unsupported()),
      );
      await expectLater(repo.toggleCancelRenewal(), throwsA(unsupported()));
      await expectLater(repo.startFreeTrial(), throwsA(unsupported()));

      expect(calls, isEmpty);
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
      expect(isRouteBlockedForExpiredSubscription('/signup'), isFalse);
      expect(isRouteBlockedForExpiredSubscription('/terms'), isFalse);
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
          child: MaterialApp(
            builder: (_, child) => AppToastHost(child: child!),
            home: const SubscriptionPlansScreen(),
          ),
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

    test('ShopModel.toCreatePayload matches inventq-shop-service ShopCreateRequest', () {
      const shop = ShopModel(
        id: '',
        name: 'Kaveri Mart',
        category: 'grocery',
        categories: ['grocery', 'bakery'],
        addressLine: '12 Main Rd',
        city: 'Mysuru',
        state: 'Karnataka',
        mobileNumbers: ['9845011223'],
        gstin: '29abcde1234f1z5',
      );
      final payload = shop.toCreatePayload(userId: 'usr_9');
      expect(payload, {
        'name': 'Kaveri Mart',
        'user_id': 'usr_9',
        'city': 'Mysuru',
        'category': 'grocery',
        'categories': ['grocery', 'bakery'],
        'address': '12 Main Rd',
        'phone': '9845011223',
        'is_active': true,
        'is_gst_registered': true,
        'gst_number': '29ABCDE1234F1Z5',
        'has_verified_badge': false,
        'has_digital_store': false,
      });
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

    test('ApiEmployeeRepository rejects deletes and protects the last SUPER_ADMIN from demotion', () async {
      var shopEmployees = [
        {
          'id': 'emp_sa',
          'ui_id': 'EMP-002',
          'shop_id': 'shop_1',
          'full_name': 'Last Super Admin',
          'email': 'sa@inventq.in',
          'phone': '9888888888',
          'role': 'SUPER_ADMIN',
          'city': 'Chennai',
        },
      ];

      final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8080/api/v1'));
      dio.interceptors.add(ErrorInterceptor());
      dio.httpClientAdapter = _MockAdapter((opts) async {
        if (opts.method == 'GET' && opts.path == '/employees/shop/shop_1') {
          return _json({
            'shop_id': 'shop_1',
            'count': shopEmployees.length,
            'items': shopEmployees,
          });
        }
        if (opts.method == 'GET' && opts.path == '/employees/emp_sa') {
          return _json(shopEmployees.first);
        }
        if (opts.method == 'PATCH' && opts.path == '/employees/emp_sa') {
          return _json({...shopEmployees.first, 'role': 'ADMIN'});
        }
        return _json({});
      });

      final client = ApiClient(dio);
      final repo = ApiEmployeeRepository(
        apiClient: client,
        shopIdGetter: () => 'shop_1',
        shopCityGetter: () => 'Chennai',
      );

      await expectLater(
        repo.deleteEmployee('emp_sa'),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        repo.bulkDeleteEmployees(['emp_sa']),
        throwsA(isA<ApiException>()),
      );

      final now = DateTime(2026, 1, 1);
      EmployeeModel emp(EmployeeRole role, String name) => EmployeeModel(
            id: 'emp_sa',
            uiId: 'EMP-002',
            shopId: 'shop_1',
            shopName: 'Alpha Store',
            name: name,
            email: 'sa@inventq.in',
            mobileNumber: '9888888888',
            role: role,
            joinedDate: now,
            createdAt: now,
            updatedAt: now,
          );

      // Only one protected admin remains -> demotion blocked.
      await expectLater(
        repo.updateEmployee(emp(EmployeeRole.admin, 'Demote Last')),
        throwsStateError,
      );

      // With a second protected admin, demotion is allowed.
      shopEmployees = [
        ...shopEmployees,
        {
          'id': 'emp_sa2',
          'shop_id': 'shop_1',
          'full_name': 'Second Super Admin',
          'email': 'sa2@inventq.in',
          'phone': '9777777777',
          'role': 'SUPER_ADMIN',
          'city': 'Chennai',
        },
      ];
      final updated = await repo.updateEmployee(emp(EmployeeRole.admin, 'Now Admin'));
      expect(updated.role, EmployeeRole.admin);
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

  group('Task F — Authentication & Session Consistency', () {
    test('signIn persists session, attaches Bearer only, and logout clears local storage', () async {
      final requests = <RequestOptions>[];
      final expFuture = DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;
      final token = _jwtWithPayload({
        'sub': 'usr_55',
        'email': 'owner@inventq.in',
        'name': 'Arjun',
        'role': 'OWNER',
        'exp': expFuture,
      });
      const base = 'http://127.0.0.1:8080/api/v1';

      final storage = MemoryTokenStorage();
      final refreshDio = Dio(BaseOptions(baseUrl: base))
        ..httpClientAdapter = _MockAdapter((opts) async {
          requests.add(opts);
          return _json({'detail': 'unexpected refresh'}, statusCode: 500);
        });

      final dio = Dio(BaseOptions(baseUrl: base));
      dio.interceptors.addAll([
        AuthContextInterceptor(
          storage: storage,
          refreshDio: refreshDio,
          retryClientProvider: () => dio,
        ),
        ErrorInterceptor(),
      ]);
      dio.httpClientAdapter = _MockAdapter((opts) async {
        requests.add(opts);
        if (opts.path == '/auth/signin') {
          return _json({
            'access_token': token,
            'refresh_token': 'ref_55',
            'user': {
              'id': 'usr_55',
              'email': 'owner@inventq.in',
              'full_name': 'Arjun',
              'role': 'OWNER',
            },
          });
        }
        if (opts.path == '/shops/user/usr_55') {
          expect(opts.headers['Authorization'], 'Bearer $token');
          return _json({
            'items': [
              {'id': 'shop_55', 'name': 'Arjun Store'},
            ],
          });
        }
        return _json({'detail': 'Not Found'}, statusCode: 404);
      });

      final repo = ApiAuthRepository(apiClient: ApiClient(dio), storage: storage);
      final controller = AuthController(repo);
      addTearDown(controller.dispose);
      await controller.initialize();

      final result = await controller.signIn(
        email: 'owner@inventq.in',
        password: 'secret123',
      );
      expect(result, isNotNull);
      expect(controller.state.user?.id, 'usr_55');
      expect(controller.state.currentShop?.id, 'shop_55');

      final signInReq = requests.firstWhere((r) => r.path == '/auth/signin');
      expect(signInReq.data, {
        'platform': 'inventq',
        'email': 'owner@inventq.in',
        'password': 'secret123',
      });
      expect(signInReq.headers['Authorization'], isNull);

      await controller.logout();
      expect(controller.state.isAuthenticated, isFalse);
      final afterLogout = await storage.readSession();
      expect(afterLogout.hasTokens, isFalse);
      expect(requests.where((r) => r.path.contains('/auth/revoke')), isEmpty);
    });
  });
}
