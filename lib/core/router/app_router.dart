import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../config/api_config.dart';
import '../notifications/app_toast.dart';

import '../../features/navigation/presentation/screens/main_shell_screen.dart';
import '../../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../../features/sales/presentation/screens/sales_screen.dart';
import '../../features/sales/presentation/screens/sale_detail_screen.dart';
import '../../features/sales/presentation/screens/return_order_screen.dart';
import '../../features/billing/presentation/screens/billing_screen.dart';
import '../../features/billing/presentation/screens/pos_screen.dart';
import '../../features/orders/presentation/screens/orders_screen.dart';
import '../../features/orders/presentation/screens/order_detail_screen.dart';
import '../../features/orders/presentation/screens/return_requests_screen.dart';
import '../../features/orders/presentation/screens/return_request_detail_screen.dart';
import '../../features/orders/presentation/screens/delivery_verify_screen.dart';
import '../../features/products/presentation/screens/products_screen.dart';
import '../../features/products/presentation/screens/product_detail_screen.dart';
import '../../features/products/presentation/screens/product_form_screen.dart';
import '../../features/inventory/presentation/screens/inventory_screen.dart';
import '../../features/inventory/presentation/screens/stock_adjustment_screen.dart';
import '../../features/inventory/presentation/screens/stock_movement_detail_screen.dart';
import '../../features/inventory/data/models/stock_item_model.dart';
import '../../features/purchases/presentation/screens/purchases_screen.dart';
import '../../features/purchases/presentation/screens/purchase_form_screen.dart';
import '../../features/purchases/presentation/screens/purchase_detail_screen.dart';
import '../../features/purchases/presentation/screens/purchase_order_form_screen.dart';
import '../../features/purchases/presentation/screens/receive_goods_screen.dart';
import '../../features/purchases/presentation/screens/production_form_screen.dart';
import '../../features/customers/presentation/screens/customers_screen.dart';
import '../../features/customers/presentation/screens/customer_balance_summary_screen.dart';
import '../../features/customers/presentation/screens/customer_detail_screen.dart';
import '../../features/customers/presentation/screens/customer_form_screen.dart';
import '../../features/suppliers/presentation/screens/suppliers_screen.dart';
import '../../features/suppliers/presentation/screens/supplier_detail_screen.dart';
import '../../features/suppliers/presentation/screens/supplier_form_screen.dart';
import '../../features/employees/presentation/screens/employees_screen.dart';
import '../../features/employees/presentation/screens/employee_form_screen.dart';
import '../../features/employees/presentation/screens/employee_detail_screen.dart';
import '../../features/employees/presentation/screens/employee_activation_screen.dart';
import '../../features/digital_store/presentation/screens/digital_store_screen.dart';
import '../../features/digital_store/presentation/screens/operating_hours_screen.dart';
import '../../features/digital_store/presentation/screens/delivery_preferences_screen.dart';
import '../../features/digital_store/presentation/screens/setup_digital_store_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../../features/settings/presentation/screens/shop_profile_screen.dart';
import '../../features/settings/presentation/screens/gst_business_settings_screen.dart';
import '../../features/settings/presentation/screens/receipt_printer_settings_screen.dart';
import '../../features/settings/presentation/screens/bill_receipt_settings_screen.dart';
import '../../features/settings/presentation/screens/invoice_template_settings_screen.dart';
import '../../features/settings/presentation/screens/custom_fields_settings_screen.dart';
import '../../features/settings/presentation/screens/dropdown_settings_screen.dart';
import '../../features/settings/presentation/screens/subscription_plans_screen.dart';
import '../../features/settings/presentation/screens/activity_log_screen.dart';
import '../../features/settings/presentation/screens/legal_document_screen.dart';
import '../../features/notifications/presentation/screens/notifications_screen.dart';
import '../../features/auth/presentation/controllers/auth_controller.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/shop_select_screen.dart';
import '../../features/auth/presentation/screens/create_shop_screen.dart';
import '../../features/employees/data/models/role_permission_model.dart';
import '../../features/employees/data/providers/employee_providers.dart';
import '../../features/settings/data/models/settings_model.dart';
import '../../features/settings/data/providers/settings_providers.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'rootNav');
const _sessionLoadingPath = '/session-loading';

/// Bridges Riverpod scope changes to [GoRouter.refreshListenable].
///
/// Scope changes can occur while a frame is being built (for example when an
/// async session bootstrap completes during a build). GoRouter reacts to
/// `notifyListeners` by calling `setState` on its `Router`, so we defer the
/// notification to the end of the current frame when the scheduler is mid-frame.
class _RouterRefreshNotifier extends ChangeNotifier {
  bool _scheduled = false;
  bool _disposed = false;

  void trigger() {
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      if (_scheduled || _disposed) return;
      _scheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _scheduled = false;
        if (!_disposed) notifyListeners();
      });
      return;
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

@visibleForTesting
bool isRouteBlockedForExpiredSubscription(String path) {
  if (path == '/login' ||
      path == '/signup' ||
      path == '/verify-delivery' ||
      path == '/employee-activate' ||
      path == '/terms' ||
      path == '/privacy' ||
      path == '/security' ||
      path == '/deletion-policy' ||
      path == '/account-deletion' ||
      path == '/shop-select' ||
      path == '/create-shop' ||
      path == '/settings/subscription' ||
      path == '/pricing') {
    return false;
  }
  return true;
}

@visibleForTesting
bool isWriteRouteForModule(String path) {
  return path.endsWith('/add') ||
      path.endsWith('/edit') ||
      path == '/stock-adjustment' ||
      path.startsWith('/purchases/grn/receive') ||
      path == '/production-entry/add' ||
      path == '/digital-store/hours' ||
      path == '/digital-store/delivery' ||
      path == '/setup-digital-store';
}

@visibleForTesting
AppModuleKey? requiredModuleForPath(String path) {
  if (path == '/sales' || path.startsWith('/sales/')) return AppModuleKey.sales;
  if (path == '/billing' || path == '/pos') return AppModuleKey.billing;
  if (path == '/orders' || path.startsWith('/orders/')) {
    return AppModuleKey.onlineOrders;
  }
  if (path == '/products' || path.startsWith('/products/')) {
    return AppModuleKey.products;
  }
  if (path == '/inventory' ||
      path == '/stock-adjustment' ||
      path.startsWith('/stock-movement/')) {
    return AppModuleKey.inventory;
  }
  if (path == '/purchases' || path.startsWith('/purchases/')) {
    return AppModuleKey.purchases;
  }
  if (path == '/customers' || path.startsWith('/customers/')) {
    return AppModuleKey.customers;
  }
  if (path == '/suppliers' || path.startsWith('/suppliers/')) {
    return AppModuleKey.suppliers;
  }
  if (path == '/employees' || path.startsWith('/employees/')) {
    return AppModuleKey.employees;
  }
  if (path == '/digital-store' ||
      path.startsWith('/digital-store/') ||
      path == '/setup-digital-store') {
    return AppModuleKey.digitalStore;
  }
  return null;
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.listen<AuthState>(authControllerProvider, (_, _) {
    refreshNotifier.trigger();
  });
  ref.listen<DataSourceMode>(appDataModeProvider, (_, _) {
    refreshNotifier.trigger();
  });
  ref.listen<Set<AppModuleKey>>(allowedModulesProvider, (_, _) {
    refreshNotifier.trigger();
  });
  ref.listen<AsyncValue<SubscriptionState>>(subscriptionStateProvider, (_, _) {
    refreshNotifier.trigger();
  });
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    observers: [ToastNavigationObserver()],
    initialLocation: '/',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final path = state.uri.path;
      final mode = ref.read(appDataModeProvider);
      final previewRole = ref.read(activePreviewRoleProvider);
      final subStatus = ref.read(subscriptionStateProvider).valueOrNull?.status;
      final requiredModule = requiredModuleForPath(path);

      if (mode != DataSourceMode.live) {
        if (path == _sessionLoadingPath) return '/';
        if (subStatus == SubscriptionStatus.expired &&
            isRouteBlockedForExpiredSubscription(path) &&
            path != '/') {
          return '/';
        }
        if (previewRole != null && requiredModule != null) {
          final allowed = ref.read(allowedModulesProvider);
          if (!allowed.contains(requiredModule)) return '/';
          if (isWriteRouteForModule(path) &&
              !ref.read(canWriteModuleProvider(requiredModule))) {
            return requiredModule.routePath;
          }
        }
        return null;
      }

      final auth = ref.read(authControllerProvider);
      final isPublicLegalOrVerify = path == '/verify-delivery' ||
          path == '/employee-activate' ||
          path == '/terms' ||
          path == '/privacy' ||
          path == '/security' ||
          path == '/deletion-policy' ||
          path == '/account-deletion';
      final isAuthRoute = path == '/login' || path == '/signup';
      final isShopSetupRoute =
          path == '/shop-select' || path == '/create-shop';

      if (isPublicLegalOrVerify) {
        return null;
      }
      if (!auth.hasInitialized) {
        if (path == _sessionLoadingPath || isAuthRoute) return null;
        return Uri(
          path: _sessionLoadingPath,
          queryParameters: {'next': state.uri.toString()},
        ).toString();
      }
      if (path == _sessionLoadingPath) {
        final next = Uri.tryParse(state.uri.queryParameters['next'] ?? '');
        if (next == null ||
            next.hasScheme ||
            next.hasAuthority ||
            !next.path.startsWith('/') ||
            next.path == _sessionLoadingPath) {
          return '/';
        }
        return next.toString();
      }

      if (!auth.isAuthenticated && !isAuthRoute) {
        return '/login';
      }

      if (auth.isLoading) return null;
      if (auth.isAuthenticated && isAuthRoute) {
        if (auth.availableShops.isEmpty) return '/create-shop';
        if (auth.currentShop == null) return '/shop-select';
        return '/';
      }

      if (auth.isAuthenticated && !isAuthRoute && !isShopSetupRoute) {
        if (auth.availableShops.isEmpty) return '/create-shop';
        if (auth.currentShop == null) return '/shop-select';

        if (subStatus == SubscriptionStatus.expired &&
            isRouteBlockedForExpiredSubscription(path) &&
            path != '/') {
          return '/';
        }

        if (requiredModule != null) {
          final allowed = ref.read(allowedModulesProvider);
          if (!allowed.contains(requiredModule)) {
            return '/';
          }
          if (isWriteRouteForModule(path) &&
              !ref.read(canWriteModuleProvider(requiredModule))) {
            return requiredModule.routePath;
          }
        }
      }

      return null;
    },
    routes: [
      // Auth & Public Routes
      GoRoute(
        path: _sessionLoadingPath,
        builder: (context, state) => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/signup',
        builder: (context, state) => const LoginScreen(initialSignUp: true),
      ),
      GoRoute(
        path: '/employee-activate',
        builder: (context, state) {
          final token = state.uri.queryParameters['token']?.trim() ?? '';
          return EmployeeActivationScreen(token: token);
        },
      ),
      GoRoute(
        path: '/verify-delivery',
        builder: (context, state) => DeliveryVerifyScreen(
          shopId: state.uri.queryParameters['shopId'] ??
              state.uri.queryParameters['shop_id'] ??
              '',
          orderId: state.uri.queryParameters['orderId'] ??
              state.uri.queryParameters['order_id'] ??
              '',
          initialCode: state.uri.queryParameters['code'],
        ),
      ),
      GoRoute(
        path: '/terms',
        builder: (context, state) =>
            const LegalDocumentScreen(docType: LegalDocType.terms),
      ),
      GoRoute(
        path: '/privacy',
        builder: (context, state) =>
            const LegalDocumentScreen(docType: LegalDocType.privacy),
      ),
      GoRoute(
        path: '/security',
        builder: (context, state) =>
            const LegalDocumentScreen(docType: LegalDocType.security),
      ),
      GoRoute(
        path: '/deletion-policy',
        builder: (context, state) =>
            const LegalDocumentScreen(docType: LegalDocType.deletionPolicy),
      ),
      GoRoute(
        path: '/account-deletion',
        builder: (context, state) =>
            const LegalDocumentScreen(docType: LegalDocType.deletionPolicy),
      ),
      GoRoute(
        path: '/shop-select',
        builder: (context, state) => const ShopSelectScreen(),
      ),
      GoRoute(
        path: '/create-shop',
        builder: (context, state) => const CreateShopScreen(),
      ),

      // App Shell with Stateful Bottom Navigation
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainShellScreen(navigationShell: navigationShell);
        },
        branches: [
          // Branch 0: Home / Dashboard
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const DashboardScreen(),
              ),
            ],
          ),
          // Branch 1: Sales
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/sales',
                builder: (context, state) => const SalesScreen(),
              ),
            ],
          ),
          // Branch 2: Billing POS (Prominent)
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/billing',
                builder: (context, state) => const BillingScreen(),
              ),
            ],
          ),
          // Branch 3: Online Orders
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/orders',
                builder: (context, state) => const OrdersScreen(),
              ),
            ],
          ),
        ],
      ),

      // Additional Secondary / Detail Modules
      GoRoute(
        path: '/pos',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const PosScreen(),
      ),
      GoRoute(
        path: '/sales/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return SaleDetailScreen(saleId: id);
        },
      ),
      GoRoute(
        path: '/sales/:id/return',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return ReturnOrderScreen(saleId: id);
        },
      ),
      GoRoute(
        path: '/orders/returns',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ReturnRequestsScreen(),
      ),
      GoRoute(
        path: '/orders/returns/:requestId',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final requestId = state.pathParameters['requestId']!;
          return ReturnRequestDetailScreen(requestId: requestId);
        },
      ),
      GoRoute(
        path: '/orders/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return OrderDetailScreen(orderId: id);
        },
      ),
      GoRoute(
        path: '/products',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ProductsScreen(),
      ),
      GoRoute(
        path: '/products/add',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ProductFormScreen(),
      ),
      GoRoute(
        path: '/products/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          final tab = int.tryParse(state.uri.queryParameters['tab'] ?? '0') ?? 0;
          return ProductDetailScreen(productId: id, initialTab: tab);
        },
      ),
      GoRoute(
        path: '/products/:id/edit',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          final section = state.uri.queryParameters['section'];
          return ProductFormScreen(productId: id, section: section);
        },
      ),
      GoRoute(
        path: '/inventory',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const InventoryScreen(),
      ),
      GoRoute(
        path: '/stock-adjustment',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final prod = state.extra is StockItemModel ? state.extra as StockItemModel : null;
          return StockAdjustmentScreen(initialProduct: prod);
        },
      ),
      GoRoute(
        path: '/stock-movement/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return StockMovementDetailScreen(movementId: id);
        },
      ),
      GoRoute(
        path: '/purchases',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const PurchasesScreen(),
      ),
      GoRoute(
        path: '/purchases/add',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final supplierId = state.uri.queryParameters['supplierId'];
          return PurchaseFormScreen(initialSupplierId: supplierId);
        },
      ),
      GoRoute(
        path: '/purchases/po/add',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const PurchaseOrderFormScreen(),
      ),
      GoRoute(
        path: '/purchases/production/add',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ProductionFormScreen(),
      ),
      GoRoute(
        path: '/production-entry/add',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ProductionFormScreen(),
      ),
      GoRoute(
        path: '/purchases/po/:id/edit',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return PurchaseOrderFormScreen(poId: id);
        },
      ),
      GoRoute(
        path: '/purchases/grn/receive',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ReceiveGoodsScreen(),
      ),
      GoRoute(
        path: '/purchases/grn/receive/:poId',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final poId = state.pathParameters['poId']!;
          return ReceiveGoodsScreen(poId: poId);
        },
      ),
      GoRoute(
        path: '/purchases/:id/edit',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return PurchaseFormScreen(purchaseId: id);
        },
      ),
      GoRoute(
        path: '/purchases/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return PurchaseDetailScreen(purchaseId: id);
        },
      ),
      GoRoute(
        path: '/customers',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const CustomersScreen(),
      ),
      GoRoute(
        path: '/customers-summary',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const CustomerBalanceSummaryScreen(),
      ),
      GoRoute(
        path: '/customers-Summary',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const CustomerBalanceSummaryScreen(),
      ),
      GoRoute(
        path: '/customers/add',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const CustomerFormScreen(),
      ),
      GoRoute(
        path: '/customers/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return CustomerDetailScreen(customerId: id);
        },
      ),
      GoRoute(
        path: '/customers/:id/edit',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return CustomerFormScreen(customerId: id);
        },
      ),
      GoRoute(
        path: '/suppliers',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const SuppliersScreen(),
      ),
      GoRoute(
        path: '/suppliers/add',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const SupplierFormScreen(),
      ),
      GoRoute(
        path: '/suppliers/:id/edit',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return SupplierFormScreen(supplierId: id);
        },
      ),
      GoRoute(
        path: '/suppliers/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return SupplierDetailScreen(supplierId: id);
        },
      ),
      GoRoute(
        path: '/employees',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const EmployeesScreen(),
      ),
      GoRoute(
        path: '/employees/add',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const EmployeeFormScreen(),
      ),
      GoRoute(
        path: '/employees/:id/edit',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return EmployeeFormScreen(employeeId: id);
        },
      ),
      GoRoute(
        path: '/employees/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return EmployeeDetailScreen(employeeId: id);
        },
      ),
      GoRoute(
        path: '/digital-store',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const DigitalStoreScreen(),
      ),
      GoRoute(
        path: '/setup-digital-store',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final isEdit = state.uri.queryParameters['mode'] == 'edit';
          return SetupDigitalStoreScreen(isEditMode: isEdit);
        },
      ),
      GoRoute(
        path: '/digital-store/hours',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const OperatingHoursScreen(),
      ),
      GoRoute(
        path: '/digital-store/delivery',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const DeliveryPreferencesScreen(),
      ),
      GoRoute(
        path: '/settings',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/settings/shop-profile',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ShopProfileScreen(),
      ),
      GoRoute(
        path: '/settings/business',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const GstBusinessSettingsScreen(),
      ),
      GoRoute(
        path: '/settings/custom-fields',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const CustomFieldsSettingsScreen(),
      ),
      GoRoute(
        path: '/settings/invoice-templates',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const InvoiceTemplateSettingsScreen(),
      ),
      GoRoute(
        path: '/settings/bill-settings',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const BillReceiptSettingsScreen(),
      ),
      GoRoute(
        path: '/settings/printers',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ReceiptPrinterSettingsScreen(),
      ),
      GoRoute(
        path: '/settings/dropdowns',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const DropdownSettingsScreen(),
      ),
      GoRoute(
        path: '/settings/subscription',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const SubscriptionPlansScreen(),
      ),
      GoRoute(
        path: '/pricing',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const SubscriptionPlansScreen(),
      ),
      GoRoute(
        path: '/settings/activity-log',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ActivityLogScreen(),
      ),
      GoRoute(
        path: '/notifications',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const NotificationsScreen(),
      ),
    ],
  );
});
