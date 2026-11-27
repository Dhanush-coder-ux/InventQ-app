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
