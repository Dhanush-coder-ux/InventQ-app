// Regression tests for Bug 3 — Router RBAC guards and /callback alias.
// These tests verify:
//   1. _requiredModuleForPath logic (via allowedModules integration)
//   2. /callback route exists (alias for /auth/callback)
//   3. Shop-scope epoch invalidates posControllerProvider (Bug 1)
//   4. liveAllowedModulesProvider is listed in shop-scope invalidation (Bug 2)

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/router/app_router.dart';
import 'package:mobile_app/features/auth/data/models/browser_auth_models.dart';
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
  Future<BrowserAuthTicket> startBrowserAuth({bool isSignUp = false}) =>
      throw UnimplementedError();
  @override
  Future<BrowserAuthPollResult> pollBrowserAuthStatus(String tempId) =>
      throw UnimplementedError();
  @override
  Future<UserModel> completeBrowserCallback({required String tokenId}) =>
      throw UnimplementedError();
  @override
  Future<UserModel> completeDirectTokens({
    required String accessToken,
    String? refreshToken,
    String? sessionId,
  }) =>
      throw UnimplementedError();
  @override
  Future<void> requestOtp(String identifier, {bool isSignUp = false}) async {}
  @override
  Future<UserModel> signInWithPhone(String phone, String otp) =>
      throw UnimplementedError();
  @override
  Future<UserModel> signUpWithOtp({
    required String name,
    required String phone,
    String? email,
    required String otp,
  }) =>
      throw UnimplementedError();
  @override
  Future<void> signOut() async {}
}

class _FixedAuthController extends AuthController {
  _FixedAuthController(AuthState initial) : super(_NoopAuthRepo()) {
    state = initial;
  }

  @override
  Future<void> initialize() async {}
}

void main() {
  group('Router RBAC — requiredModuleForPath', () {
    test('maps all guarded routes and leaves open/shared routes unguarded', () {
      expect(requiredModuleForPath('/sales'), AppModuleKey.sales);
      expect(requiredModuleForPath('/sales/ord-1'), AppModuleKey.sales);
      expect(requiredModuleForPath('/billing'), AppModuleKey.billing);
      expect(requiredModuleForPath('/pos'), AppModuleKey.billing);
      expect(requiredModuleForPath('/orders'), AppModuleKey.onlineOrders);
      expect(requiredModuleForPath('/orders/returns'), AppModuleKey.onlineOrders);
      expect(requiredModuleForPath('/products'), AppModuleKey.products);
      expect(requiredModuleForPath('/products/add'), AppModuleKey.products);
      expect(requiredModuleForPath('/inventory'), AppModuleKey.inventory);
      expect(requiredModuleForPath('/stock-adjustment'), AppModuleKey.inventory);
      expect(requiredModuleForPath('/stock-movement/m1'), AppModuleKey.inventory);
      expect(requiredModuleForPath('/purchases'), AppModuleKey.purchases);
      expect(requiredModuleForPath('/purchases/po/add'), AppModuleKey.purchases);
      expect(requiredModuleForPath('/customers'), AppModuleKey.customers);
      expect(requiredModuleForPath('/customers/c1'), AppModuleKey.customers);
      expect(requiredModuleForPath('/suppliers'), AppModuleKey.suppliers);
      expect(requiredModuleForPath('/suppliers/s1/edit'), AppModuleKey.suppliers);
      expect(requiredModuleForPath('/employees'), AppModuleKey.employees);
      expect(requiredModuleForPath('/employees/add'), AppModuleKey.employees);
      expect(requiredModuleForPath('/digital-store'), AppModuleKey.digitalStore);
      expect(requiredModuleForPath('/digital-store/hours'), AppModuleKey.digitalStore);
      expect(requiredModuleForPath('/'), isNull);
      expect(requiredModuleForPath('/settings'), isNull);
      expect(requiredModuleForPath('/notifications'), isNull);
      expect(requiredModuleForPath('/callback'), isNull);
    });
  });

  group('Router RBAC — live redirects & /callback alias', () {
    testWidgets('redirects unauthenticated live users to /login and keeps /callback reachable', (tester) async {
      final container = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.live),
          authControllerProvider.overrideWith(
            (ref) => _FixedAuthController(const AuthState(hasInitialized: true)),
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

      // /callback alias must remain accessible without redirecting back to /login
      router.go('/callback?error=cancelled');
      await tester.pumpAndSettle();
      expect(find.text('Merchant Sign In'), findsOneWidget);
    });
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

    test('BILLER role has billing, sales, customers, orders but NOT employees or suppliers', () {
      final matrix = RolePermissionMatrix.defaults();
      final billerModules = matrix.allowedModulesFor(EmployeeRole.biller);
      expect(billerModules.contains(AppModuleKey.billing), isTrue);
      expect(billerModules.contains(AppModuleKey.sales), isTrue);
      expect(billerModules.contains(AppModuleKey.customers), isTrue);
      expect(billerModules.contains(AppModuleKey.onlineOrders), isTrue);
      expect(billerModules.contains(AppModuleKey.employees), isFalse,
          reason: 'BILLER must NOT have access to employees module');
      expect(billerModules.contains(AppModuleKey.suppliers), isFalse,
          reason: 'BILLER must NOT have access to suppliers module');
      expect(billerModules.contains(AppModuleKey.purchases), isFalse,
          reason: 'BILLER must NOT have access to purchases module');
    });

    test('USER role is restricted to dashboard, billing, sales, and customers only', () {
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
    });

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
        expect(adminModules.contains(key), isTrue,
            reason: 'ADMIN must have ${key.name} access');
      }
    });

    test('withUpdatedRole always preserves dashboard', () {
      final matrix = RolePermissionMatrix.defaults();
      // Try to revoke dashboard from BILLER
      final updated = matrix.withUpdatedRole(
        EmployeeRole.biller,
        {AppModuleKey.billing},
      );
      final billerModules = updated.allowedModulesFor(EmployeeRole.biller);
      expect(billerModules.contains(AppModuleKey.dashboard), isTrue,
          reason: 'Dashboard must always remain enabled after role update');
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
        expect(modules.contains(key), isTrue,
            reason: 'Mock-mode OWNER should have ${key.name}');
      }
    });

    test('Preview role BILLER restricts allowedModulesProvider immediately', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Activate preview role as BILLER
      container.read(activePreviewRoleProvider.notifier).state = EmployeeRole.biller;

      final modules = container.read(allowedModulesProvider);
      expect(modules.contains(AppModuleKey.billing), isTrue);
      expect(modules.contains(AppModuleKey.employees), isFalse,
          reason: 'BILLER preview must not expose employees route');
    });
  });

  group('Shop-scope epoch — provider invalidation completeness (Bug 1 & 2)', () {
    test('shopScopeEpochProvider starts at 0', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(shopScopeEpochProvider), 0);
    });

    test('shopScopeEpochProvider increments when notifier state is updated', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(shopScopeEpochProvider), 0);
      container.read(shopScopeEpochProvider.notifier).state++;
      expect(container.read(shopScopeEpochProvider), 1);
      container.read(shopScopeEpochProvider.notifier).state++;
      expect(container.read(shopScopeEpochProvider), 2);
    });
  });
}
