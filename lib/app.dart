import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'core/config/app_config.dart';
import 'core/notifications/app_toast.dart';
import 'core/providers/shop_scope_provider.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_spacing.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/app_typography.dart';
import 'features/auth/presentation/controllers/auth_controller.dart';
import 'features/billing/data/providers/customer_controller.dart';
import 'features/billing/data/providers/pos_controller.dart';
import 'features/customers/data/providers/customer_providers.dart';
import 'features/dashboard/data/providers/dashboard_provider.dart';
import 'features/digital_store/data/providers/digital_store_providers.dart';
import 'features/employees/data/providers/employee_providers.dart';
import 'features/inventory/data/providers/inventory_controller.dart';
import 'features/notifications/data/providers/notification_providers.dart';
import 'features/orders/data/providers/order_providers.dart';
import 'features/products/presentation/controllers/product_controller.dart';
import 'features/purchases/data/providers/purchase_providers.dart';
import 'features/sales/data/providers/sales_list_controller.dart';
import 'features/settings/data/models/settings_model.dart';
import 'features/settings/data/providers/settings_providers.dart';
import 'features/suppliers/data/providers/supplier_providers.dart';

class InventQApp extends ConsumerWidget {
  const InventQApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<int>(shopScopeEpochProvider, (prev, next) {
      if (prev == next) return;
      ref.invalidate(dashboardControllerProvider);
      ref.invalidate(dashboardPeriodProvider);
      ref.invalidate(dashboardCustomRangeProvider);
      ref.invalidate(dashboardSupplierIdProvider);
      ref.invalidate(salesListProvider);
      ref.invalidate(salesKpisProvider);
      ref.invalidate(salesFilterProvider);
      ref.invalidate(ordersListProvider);
      ref.invalidate(orderStatusCountsProvider);
      ref.invalidate(orderFilterProvider);
      ref.invalidate(orderActionsControllerProvider);
      ref.invalidate(returnRequestsListProvider);
      ref.invalidate(allReturnRequestsProvider);
      ref.invalidate(returnRequestsFilterProvider);
      ref.invalidate(productsListProvider);
      ref.invalidate(productFilterProvider);
      ref.invalidate(productActionControllerProvider);
      ref.invalidate(productCategoriesProvider);
      ref.invalidate(productBrandsProvider);
      ref.invalidate(productUnitsProvider);
      ref.invalidate(inventorySummaryProvider);
      ref.invalidate(stockListProvider);
      ref.invalidate(stockFilterProvider);
      ref.invalidate(stockMovementsProvider);
      ref.invalidate(movementFilterProvider);
      ref.invalidate(stockAdjustmentControllerProvider);
      ref.invalidate(purchaseListProvider);
      ref.invalidate(purchaseFilterProvider);
      ref.invalidate(purchaseHistoryStatsProvider);
      ref.invalidate(purchaseOrderListProvider);
      ref.invalidate(poSearchQueryProvider);
      ref.invalidate(poStatusFilterProvider);
      ref.invalidate(grnStatsProvider);
      ref.invalidate(purchaseCustomFieldsProvider);
      ref.invalidate(purchaseDraftsProvider);
      ref.invalidate(customersListProvider);
      ref.invalidate(customerListQueryProvider);
      ref.invalidate(customerListFilterProvider);
      ref.invalidate(customerFromDateProvider);
      ref.invalidate(customerToDateProvider);
      ref.invalidate(customerDirectoryStatsProvider);
      ref.invalidate(customFieldDefinitionsProvider);
      ref.invalidate(customerSearchQueryProvider);
      ref.invalidate(customerSearchResultsProvider);
      ref.invalidate(customerCreateControllerProvider);
      ref.invalidate(suppliersListProvider);
      ref.invalidate(supplierFilterProvider);
      ref.invalidate(supplierDirectoryStatsProvider);
      ref.invalidate(supplierCustomFieldDefinitionsProvider);
      ref.invalidate(employeesListProvider);
      ref.invalidate(employeeStatsProvider);
      ref.invalidate(employeeSeatQuotaProvider);
      ref.invalidate(employeeFilterProvider);
      ref.read(activePreviewRoleProvider.notifier).state = null;
      ref.invalidate(liveAllowedModulesProvider);
      ref.invalidate(posControllerProvider);
      ref.invalidate(digitalStoreProfileProvider);
      ref.invalidate(storeAnnouncementsProvider);
      ref.invalidate(announcementStatusFilterProvider);
      ref.invalidate(announcementSearchProvider);
      ref.invalidate(storeReviewsProvider);
      ref.invalidate(storeReviewsSummaryProvider);
      ref.invalidate(storeCatalogEntriesProvider);
      ref.invalidate(storeProductFilterProvider);
      ref.invalidate(storeProductSearchProvider);
      ref.invalidate(gstConfigProvider);
      ref.invalidate(receiptTemplateProvider);
      ref.invalidate(printersListProvider);
      ref.invalidate(idPrefixesProvider);
      ref.invalidate(customCategoriesProvider);
      ref.invalidate(categoryItemsProvider);
      ref.invalidate(customUnitsProvider);
      ref.invalidate(unitItemsProvider);
      ref.invalidate(shopProfileProvider);
      ref.invalidate(shopFollowersProvider);
      ref.invalidate(invoiceTemplateProvider);
      ref.invalidate(subscriptionStateProvider);
      ref.invalidate(auditModuleFilterProvider);
      ref.invalidate(auditActionFilterProvider);
      ref.invalidate(auditSearchQueryProvider);
      ref.invalidate(auditLogsProvider);
      ref.invalidate(notificationsProvider);
      ref.read(settingsDataVersionProvider.notifier).state++;
    });

    final router = ref.watch(appRouterProvider);
    final showSessionExpired = ref.watch(
      authControllerProvider.select((s) => s.sessionExpiredPrompt),
    );

    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: router,
      builder: (context, child) => HardwareKeyboardShortcutHost(
        router: router,
        child: SessionExpiryModalHost(
          visible: showSessionExpired,
          onRestartSession: () async {
            await ref.read(authControllerProvider.notifier).restartExpiredSession();
          },
          onLogout: () async {
            await ref.read(authControllerProvider.notifier).logout();
          },
          child: AppToastHost(
            navigation: router.routerDelegate,
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

/// Global hardware keyboard dispatcher that executes registered navigation/POS
/// shortcuts when an external USB/Bluetooth keyboard is attached.
class HardwareKeyboardShortcutHost extends ConsumerStatefulWidget {
  final GoRouter router;
  final Widget child;

  const HardwareKeyboardShortcutHost({
    super.key,
    required this.router,
    required this.child,
  });

  @override
  ConsumerState<HardwareKeyboardShortcutHost> createState() =>
      _HardwareKeyboardShortcutHostState();
}

class _HardwareKeyboardShortcutHostState
    extends ConsumerState<HardwareKeyboardShortcutHost> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKeyEvent);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKeyEvent);
    super.dispose();
  }

  String _comboForEvent(KeyDownEvent event) {
    final kb = HardwareKeyboard.instance;
    final parts = <String>[
      if (kb.isControlPressed || kb.isMetaPressed) 'ctrl',
      if (kb.isAltPressed) 'alt',
      if (kb.isShiftPressed) 'shift',
    ];
    final key = event.logicalKey;
    String? keyName;
    if (key == LogicalKeyboardKey.comma) {
      keyName = ',';
    } else if (key == LogicalKeyboardKey.slash) {
      keyName = '/';
    } else if (key == LogicalKeyboardKey.escape) {
      keyName = 'esc';
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      keyName = 'enter';
    } else {
      final label = key.keyLabel.trim().toLowerCase();
      if (label.isNotEmpty &&
          label != 'control left' &&
          label != 'control right' &&
          label != 'alt left' &&
          label != 'alt right' &&
          label != 'shift left' &&
          label != 'shift right' &&
          label != 'meta left' &&
          label != 'meta right') {
        keyName = label;
      }
    }
    if (keyName == null) return '';
    if (parts.isEmpty) return keyName;
    return '${parts.join('+')}+$keyName';
  }

  bool _isTextInputFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _onKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) return false;
    final enabled = ref.read(shortcutsEnabledProvider).valueOrNull ?? true;
    if (!enabled) return false;

    final combo = _comboForEvent(event);
    if (combo.isEmpty) return false;

    final shortcuts =
        ref.read(keyboardShortcutsProvider).valueOrNull ?? const <KeyboardShortcutItem>[];
    final matched = shortcuts
        .where((s) => s.currentKey.trim().toLowerCase() == combo)
        .firstOrNull;
    if (matched == null) return false;

    if (!matched.allowInInputs && _isTextInputFocused()) {
      return false;
    }

    switch (matched.id) {
      case 'nav_dashboard':
        widget.router.go('/');
        return true;
      case 'nav_products':
        widget.router.go('/products');
        return true;
      case 'nav_inventory':
        widget.router.go('/inventory');
        return true;
      case 'nav_customers':
        widget.router.go('/customers');
        return true;
      case 'nav_suppliers':
        widget.router.go('/suppliers');
        return true;
      case 'nav_orders':
        widget.router.go('/orders');
        return true;
      case 'nav_sales':
        widget.router.go('/sales');
        return true;
      case 'nav_billing':
      case 'bill_clean_mode':
        widget.router.go('/pos');
        return true;
      case 'nav_settings':
        widget.router.go('/settings');
        return true;
      case 'prod_add_new':
        widget.router.go('/products/add');
        return true;
      case 'inventory_movement':
        widget.router.go('/stock-adjustment');
        return true;
      case 'bill_new':
        ref.read(posControllerProvider.notifier).cancelCurrentSessionAndReset();
        widget.router.go('/billing');
        return true;
      case 'close_overlay':
        if (widget.router.canPop()) {
          widget.router.pop();
          return true;
        }
        return false;
      default:
        return false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Interactive session expiry prompt overlay allowing merchants to restart
/// sign-in or log out cleanly when refresh tokens fail permanently.
class SessionExpiryModalHost extends StatelessWidget {
  final bool visible;
  final VoidCallback onRestartSession;
  final VoidCallback onLogout;
  final Widget child;

  const SessionExpiryModalHost({
    super.key,
    required this.visible,
    required this.onRestartSession,
    required this.onLogout,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (!visible) return child;
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: Material(
            color: Colors.black54,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: const BoxDecoration(
                                  color: AppColors.warningBg,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.lock_clock_rounded,
                                  color: AppColors.warning,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Session Expired',
                                  style: AppTypography.h4,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Your security session has expired or was signed out on another device. Restart your session to continue safely.',
                            style: AppTypography.bodySmall.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              TextButton(
                                onPressed: onLogout,
                                child: const Text('Log Out'),
                              ),
                              FilledButton(
                                onPressed: onRestartSession,
                                child: const Text('Restart Session'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
