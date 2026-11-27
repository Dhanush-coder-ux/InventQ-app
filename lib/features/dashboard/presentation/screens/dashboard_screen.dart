import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../employees/data/models/role_permission_model.dart';
import '../../../employees/data/providers/employee_providers.dart';
import '../../data/providers/dashboard_provider.dart';
import '../widgets/dashboard_header.dart';
import '../widgets/period_filter_bar.dart';
import '../widgets/kpi_cards_section.dart';
import '../widgets/inventory_overview_card.dart';
import '../widgets/financial_overview_card.dart';
import '../widgets/revenue_trend_chart_card.dart';
import '../widgets/payment_methods_chart_card.dart';
import '../widgets/category_sales_chart_card.dart';
import '../widgets/business_intelligence_section.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allowedModules = ref.watch(allowedModulesProvider);
    final hasDashboardAccess = allowedModules.contains(AppModuleKey.dashboard);
    if (!hasDashboardAccess) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: const [
              DashboardHeader(),
              Expanded(
                child: AppEmptyState(
                  icon: Icons.lock_outline_rounded,
                  title: 'Dashboard Restricted',
                  description:
                      'Your role does not currently have access to analytics & KPI metrics.',
                ),
              ),
            ],
          ),
        ),
      );
    }

    final dashboardAsync = ref.watch(dashboardControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Top Persistent Header (Store switcher, greetings, notifications, refresh)
            const DashboardHeader(),

            // Scrollable Content with Pull-To-Refresh
            Expanded(
              child: RefreshIndicator(
                color: AppColors.primary,
                backgroundColor: AppColors.surface,
                onRefresh: () async {
                  await ref.read(dashboardControllerProvider.notifier).refresh();
                },
                child: dashboardAsync.when(
                  loading: () => LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: constraints.maxHeight),
                        child: const Center(
                          child: AppLoadingIndicator(message: 'Loading dashboard intelligence...'),
                        ),
                      ),
                    ),
                  ),
                  error: (error, _) => LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: constraints.maxHeight),
                        child: AppEmptyState(
                          icon: Icons.error_outline_rounded,
                          title: 'Unable to Load Dashboard',
                          description: error.toString(),
                          actionText: 'Retry',
                          onActionPressed: () {
                            ref.read(dashboardControllerProvider.notifier).refresh();
                          },
                        ),
                      ),
                    ),
                  ),
                  data: (data) => SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Quick Search Bar with Barcode Scanner
                        AppSearchBar(
                          hint: 'Search products, invoices, customers...',
                          onScanBarcode: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Barcode scanner active - Point at product SKU'),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: AppSpacing.sm),

                        // Time Period Filter (Today / This Week / This Month / This Year)
                        const PeriodFilterBar(),
                        const SizedBox(height: AppSpacing.md),

                        // Primary Business KPI Cards
                        KpiCardsSection(kpis: data.kpis),
                        const SizedBox(height: AppSpacing.lg),

                        // Revenue and Profit Trends Line/Area Chart
                        RevenueTrendChartCard(
                          trendPoints: data.trendPoints,
                          period: data.period,
                        ),
                        const SizedBox(height: AppSpacing.lg),

                        // Inventory Health Overview Card
                        InventoryOverviewCard(inventory: data.inventory),
                        const SizedBox(height: AppSpacing.lg),

                        // Financial Receivables & Payables Overview Card
                        FinancialOverviewCard(financial: data.financial),
                        const SizedBox(height: AppSpacing.lg),

                        // Payment Methods Distribution (Donut Chart)
                        PaymentMethodsChartCard(paymentMethods: data.paymentBreakdown),
                        const SizedBox(height: AppSpacing.lg),

                        // Category-wise Sales Distribution
                        CategorySalesChartCard(categories: data.categorySales),
                        const SizedBox(height: AppSpacing.xl),

                        // Business Intelligence Tabs (Top Products, Low Stock, Recent Sales, Customers, Purchases)
                        BusinessIntelligenceSection(
                          topProducts: data.topProducts,
                          lowStockItems: data.lowStockItems,
                          recentSales: data.recentSales,
                          topCustomers: data.topCustomers,
                          recentPurchases: data.recentPurchases,
                          topSuppliers: data.topSuppliers,
                        ),
                        const SizedBox(height: AppSpacing.xxl),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
