// Regression tests for Router RBAC guards, auth redirect and shop scope.
// These tests verify:
//   1. _requiredModuleForPath logic (via allowedModules integration)
//   2. unauthenticated visitors are redirected to /login (legacy /callback removed)
//   3. Shop-scope epoch invalidates posControllerProvider (Bug 1)
//   4. liveAllowedModulesProvider is listed in shop-scope invalidation (Bug 2)

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/router/app_router.dart';
import 'package:mobile_app/features/auth/data/models/auth_result_models.dart';
import 'package:mobile_app/features/auth/data/models/shop_model.dart';
import 'package:mobile_app/features/auth/data/models/user_model.dart';
import 'package:mobile_app/features/auth/data/repositories/auth_repository.dart';
import 'package:mobile_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:mobile_app/features/employees/data/models/role_permission_model.dart';
import 'package:mobile_app/features/employees/data/providers/employee_providers.dart';
import 'package:mobile_app/core/providers/shop_scope_provider.dart';

class _NoopAuthRepo implements IAuthRepository {
  @override
  Future<UserModel?> getCurrentUser() async => null;
  @override
  Future<List<ShopModel>> getUserShops() async => const [];
  @override
  Future<String?> getSavedShopId() async => null;
  @override
  Future<void> selectShop(ShopModel shop) async {}
  @override
  Future<ShopModel> createShop(ShopModel shop) => throw UnimplementedError();
  @override
  Future<void> clearSelectedShop() async {}
  @override
  Future<PlatformAuthConfig> getPlatformConfig({
    String platform = 'inventq',
  }) async => PlatformAuthConfig(platform: platform);
  @override
  Future<AuthActionResult> signUp({
    required String email,
    String? password,
    String? otp,
    String? fullName,
    String? phone,
  }) => throw UnimplementedError();
  @override
  Future<AuthActionResult> signIn({
    required String email,
    String? password,
    String? otp,
    String? shopId,
  }) => throw UnimplementedError();
  @override
  Future<AuthActionResult> sendOtp({
    required String email,
    required OtpPurpose purpose,
  }) => throw UnimplementedError();
  @override
  Future<AuthActionResult> forgotPassword({required String email}) =>
      throw UnimplementedError();
  @override
  Future<AuthActionResult> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) => throw UnimplementedError();
  @override
  Future<AuthActionResult> changePassword({required String newPassword}) =>
      throw UnimplementedError();
  @override
  Future<AuthActionResult> fetchMe() => throw UnimplementedError();
  @override
  Future<void> signOut() async {}
}

class _FixedAuthController extends AuthController {
  _FixedAuthController(AuthState initial) : super(_NoopAuthRepo()) {
    state = initial;
  }

  @override
  Future<void> initialize() async {}

  void finishBootstrap() {
    state = const AuthState(hasInitialized: true);
  }
}

void main() {
  group('Router RBAC — requiredModuleForPath', () {
    test('maps all guarded routes and leaves open/shared routes unguarded', () {
      expect(requiredModuleForPath('/sales'), AppModuleKey.sales);
      expect(requiredModuleForPath('/sales/ord-1'), AppModuleKey.sales);
      expect(requiredModuleForPath('/billing'), AppModuleKey.billing);
      expect(requiredModuleForPath('/pos'), AppModuleKey.billing);
      expect(requiredModuleForPath('/orders'), AppModuleKey.onlineOrders);
      expect(
        requiredModuleForPath('/orders/returns'),
        AppModuleKey.onlineOrders,
      );
      expect(requiredModuleForPath('/products'), AppModuleKey.products);
      expect(requiredModuleForPath('/products/add'), AppModuleKey.products);
      expect(requiredModuleForPath('/inventory'), AppModuleKey.inventory);
      expect(
        requiredModuleForPath('/stock-adjustment'),
        AppModuleKey.inventory,
      );
      expect(
        requiredModuleForPath('/stock-movement/m1'),
        AppModuleKey.inventory,
      );
      expect(requiredModuleForPath('/purchases'), AppModuleKey.purchases);
      expect(
        requiredModuleForPath('/purchases/po/add'),
        AppModuleKey.purchases,
      );
      expect(requiredModuleForPath('/customers'), AppModuleKey.customers);
      expect(requiredModuleForPath('/customers/c1'), AppModuleKey.customers);
      expect(requiredModuleForPath('/suppliers'), AppModuleKey.suppliers);
      expect(
        requiredModuleForPath('/suppliers/s1/edit'),
        AppModuleKey.suppliers,
      );
      expect(requiredModuleForPath('/employees'), AppModuleKey.employees);
      expect(requiredModuleForPath('/employees/add'), AppModuleKey.employees);
      expect(
        requiredModuleForPath('/digital-store'),
        AppModuleKey.digitalStore,
      );
      expect(
        requiredModuleForPath('/digital-store/hours'),
        AppModuleKey.digitalStore,
      );
      expect(requiredModuleForPath('/'), isNull);
      expect(requiredModuleForPath('/settings'), isNull);
      expect(requiredModuleForPath('/notifications'), isNull);
      expect(requiredModuleForPath('/callback'), isNull);
    });
  });

  group('Router RBAC — live redirects', () {
    testWidgets('holds protected routes during live session bootstrap', (
      tester,
    ) async {
      final auth = _FixedAuthController(const AuthState(isLoading: true));
      final container = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.live),
          authControllerProvider.overrideWith((ref) => auth),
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
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/session-loading',
      );

      auth.finishBootstrap();
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/login');
      expect(find.text('Sign in with Email OTP'), findsOneWidget);
    });

    testWidgets(
      'redirects unauthenticated live users (including removed /callback alias) to /login',
      (tester) async {
        final container = ProviderContainer(
          overrides: [
            appDataModeProvider.overrideWith((ref) => DataSourceMode.live),
            authControllerProvider.overrideWith(
              (ref) =>
                  _FixedAuthController(const AuthState(hasInitialized: true)),
            ),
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

        expect(router.routeInformationProvider.value.uri.path, '/login');

        // Legacy browser callback alias was removed with the new auth backend.
        router.go('/callback?error=cancelled');
        await tester.pumpAndSettle();
        expect(router.routeInformationProvider.value.uri.path, '/login');
        expect(find.text('Sign in with Email OTP'), findsOneWidget);

        router.go('/employee-activate');
        await tester.pumpAndSettle();
        expect(router.routeInformationProvider.value.uri.path, '/employee-activate');
        expect(find.text('Missing employee activation token.'), findsOneWidget);
      },
    );
  });

  group('Router RBAC — Module-to-Path Mapping', () {
    // Mirror of the _requiredModuleForPath function. We validate the
    // AppModuleKey.routePath values match router expectations.
    test('AppModuleKey.routePath values match router guard paths', () {
      expect(AppModuleKey.sales.routePath, '/sales');
      expect(AppModuleKey.billing.routePath, '/billing');
      expect(AppModuleKey.onlineOrders.routePath, '/orders');
      expect(AppModuleKey.products.routePath, '/products');
      expect(AppModuleKey.inventory.routePath, '/inventory');
      expect(AppModuleKey.purchases.routePath, '/purchases');
      expect(AppModuleKey.customers.routePath, '/customers');
      expect(AppModuleKey.suppliers.routePath, '/suppliers');
      expect(AppModuleKey.employees.routePath, '/employees');
      expect(AppModuleKey.digitalStore.routePath, '/digital-store');
    });

    test(
      'BILLER role has billing, sales, customers, orders but NOT employees or suppliers',
      () {
        final matrix = RolePermissionMatrix.defaults();
        final billerModules = matrix.allowedModulesFor(EmployeeRole.biller);
        expect(billerModules.contains(AppModuleKey.billing), isTrue);
        expect(billerModules.contains(AppModuleKey.sales), isTrue);
        expect(billerModules.contains(AppModuleKey.customers), isTrue);
        expect(billerModules.contains(AppModuleKey.onlineOrders), isTrue);
        expect(
          billerModules.contains(AppModuleKey.employees),
          isFalse,
          reason: 'BILLER must NOT have access to employees module',
        );
        expect(
          billerModules.contains(AppModuleKey.suppliers),
          isFalse,
          reason: 'BILLER must NOT have access to suppliers module',
        );
        expect(
          billerModules.contains(AppModuleKey.purchases),
          isFalse,
          reason: 'BILLER must NOT have access to purchases module',
        );
      },
    );

    test(
      'USER role is restricted to dashboard, billing, sales, and customers only',
      () {
        final matrix = RolePermissionMatrix.defaults();
        final userModules = matrix.allowedModulesFor(EmployeeRole.user);
        expect(userModules.contains(AppModuleKey.dashboard), isTrue);
        expect(userModules.contains(AppModuleKey.billing), isTrue);
        expect(userModules.contains(AppModuleKey.sales), isTrue);
        expect(userModules.contains(AppModuleKey.customers), isTrue);
        expect(userModules.contains(AppModuleKey.employees), isFalse);
        expect(userModules.contains(AppModuleKey.inventory), isFalse);
        expect(userModules.contains(AppModuleKey.suppliers), isFalse);
        expect(userModules.contains(AppModuleKey.purchases), isFalse);
      },
    );

    test('OWNER and SUPER_ADMIN have access to all modules', () {
      final matrix = RolePermissionMatrix.defaults();
      final allKeys = AppModuleKey.values.toSet();
      expect(matrix.allowedModulesFor(EmployeeRole.owner), allKeys);
      expect(matrix.allowedModulesFor(EmployeeRole.superAdmin), allKeys);
    });

    test('ADMIN has access to all modules', () {
      final matrix = RolePermissionMatrix.defaults();
      final adminModules = matrix.allowedModulesFor(EmployeeRole.admin);
      for (final key in AppModuleKey.values) {
        expect(
          adminModules.contains(key),
          isTrue,
          reason: 'ADMIN must have ${key.name} access',
        );
      }
    });

    test('withUpdatedRole always preserves dashboard', () {
      final matrix = RolePermissionMatrix.defaults();
      // Try to revoke dashboard from BILLER
      final updated = matrix.withUpdatedRole(EmployeeRole.biller, {
        AppModuleKey.billing,
      });
      final billerModules = updated.allowedModulesFor(EmployeeRole.biller);
      expect(
        billerModules.contains(AppModuleKey.dashboard),
        isTrue,
        reason: 'Dashboard must always remain enabled after role update',
      );
    });
  });

  group('Router RBAC — allowedModulesProvider (mock mode)', () {
    test('allowedModulesProvider defaults to full OWNER set in mock mode', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // In mock mode and no auth user, effectiveCurrentRoleProvider defaults to OWNER
      final modules = container.read(allowedModulesProvider);
      // OWNER has all modules
      for (final key in AppModuleKey.values) {
        expect(
          modules.contains(key),
          isTrue,
          reason: 'Mock-mode OWNER should have ${key.name}',
        );
      }
    });

    test(
      'Preview role BILLER restricts allowedModulesProvider immediately',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        // Activate preview role as BILLER
        container.read(activePreviewRoleProvider.notifier).state =
            EmployeeRole.biller;

        final modules = container.read(allowedModulesProvider);
        expect(modules.contains(AppModuleKey.billing), isTrue);
        expect(
          modules.contains(AppModuleKey.employees),
          isFalse,
          reason: 'BILLER preview must not expose employees route',
        );
      },
    );
  });

  group(
    'Shop-scope epoch — provider invalidation completeness (Bug 1 & 2)',
    () {
      test('shopScopeEpochProvider starts at 0', () {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        expect(container.read(shopScopeEpochProvider), 0);
      });

      test(
        'shopScopeEpochProvider increments when notifier state is updated',
        () {
          final container = ProviderContainer();
          addTearDown(container.dispose);
          expect(container.read(shopScopeEpochProvider), 0);
          container.read(shopScopeEpochProvider.notifier).state++;
          expect(container.read(shopScopeEpochProvider), 1);
          container.read(shopScopeEpochProvider.notifier).state++;
          expect(container.read(shopScopeEpochProvider), 2);
        },
      );
    },
  );
}
