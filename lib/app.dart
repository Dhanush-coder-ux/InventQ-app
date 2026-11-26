import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/constants/app_constants.dart';
import 'core/providers/shop_scope_provider.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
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
import 'features/settings/data/providers/settings_providers.dart';
import 'features/suppliers/data/providers/supplier_providers.dart';

class InventQApp extends ConsumerWidget {
  const InventQApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<int>(shopScopeEpochProvider, (prev, next) {
      if (prev == next) return;
      ref.invalidate(dashboardControllerProvider);
      ref.invalidate(salesListProvider);
      ref.invalidate(salesKpisProvider);
      ref.invalidate(ordersListProvider);
      ref.invalidate(orderStatusCountsProvider);
      ref.invalidate(returnRequestsListProvider);
      ref.invalidate(allReturnRequestsProvider);
      ref.invalidate(productsListProvider);
      ref.invalidate(productCategoriesProvider);
      ref.invalidate(productBrandsProvider);
      ref.invalidate(productUnitsProvider);
      ref.invalidate(inventorySummaryProvider);
      ref.invalidate(stockListProvider);
      ref.invalidate(stockMovementsProvider);
      ref.invalidate(purchaseListProvider);
      ref.invalidate(purchaseHistoryStatsProvider);
      ref.invalidate(purchaseOrderListProvider);
      ref.invalidate(grnStatsProvider);
      ref.invalidate(purchaseCustomFieldsProvider);
      ref.invalidate(customersListProvider);
      ref.invalidate(customerDirectoryStatsProvider);
      ref.invalidate(customFieldDefinitionsProvider);
      ref.invalidate(customerSearchResultsProvider);
      ref.invalidate(suppliersListProvider);
      ref.invalidate(supplierDirectoryStatsProvider);
      ref.invalidate(supplierCustomFieldDefinitionsProvider);
      ref.invalidate(employeesListProvider);
      ref.invalidate(employeeStatsProvider);
      ref.invalidate(employeeSeatQuotaProvider);
      ref.invalidate(liveAllowedModulesProvider);
      ref.invalidate(posControllerProvider);
      ref.invalidate(digitalStoreProfileProvider);
      ref.invalidate(storeAnnouncementsProvider);
      ref.invalidate(storeReviewsProvider);
      ref.invalidate(storeReviewsSummaryProvider);
      ref.invalidate(storeCatalogEntriesProvider);
      ref.invalidate(gstConfigProvider);
      ref.invalidate(idPrefixesProvider);
      ref.invalidate(customCategoriesProvider);
      ref.invalidate(customUnitsProvider);
      ref.invalidate(subscriptionStateProvider);
      ref.invalidate(auditLogsProvider);
      ref.invalidate(notificationsProvider);
    });

    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: router,
    );
  }
}
