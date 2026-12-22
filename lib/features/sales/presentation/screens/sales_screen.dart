import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../data/providers/sales_list_controller.dart';
import '../widgets/sales_kpi_carousel.dart';
import '../widgets/sale_card.dart';
import '../widgets/sales_export_sheet.dart';
import '../widgets/sales_filter_sheet.dart';

class SalesScreen extends ConsumerWidget {
  const SalesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final salesAsync = ref.watch(salesListProvider);
    final kpisAsync = ref.watch(salesKpisProvider);
    final filters = ref.watch(salesFilterProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Sales & Billing', style: AppTypography.h3),
        centerTitle: false,
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.download_outlined, color: AppColors.textSecondary),
            tooltip: 'Export Sales',
            onPressed: () {
              SalesExportSheet.show(
                context,
                activeFilter: filters,
                visibleSales: salesAsync.valueOrNull ?? const [],
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: AppColors.textSecondary),
            onPressed: () {
              ref.invalidate(salesListProvider);
              ref.invalidate(salesKpisProvider);
            },
          ),
          IconButton(
            icon: Icon(
              Icons.filter_list,
              color: filters.hasActiveFilters ? AppColors.primary : AppColors.textSecondary,
            ),
            onPressed: () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (_) => SalesFilterSheet(
                  initialFilters: filters,
                  onApply: (f) => ref.read(salesFilterProvider.notifier).state = f,
                ),
              );
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(salesListProvider);
          ref.invalidate(salesKpisProvider);
        },
        child: CustomScrollView(
          slivers: [
            // KPI Metrics Header Carousel
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 8),
                child: kpisAsync.when(
                  loading: () => const SizedBox(height: 80, child: Center(child: CircularProgressIndicator())),
                  error: (_, _) => const SizedBox.shrink(),
                  data: (kpis) => SalesKpiCarousel(
                    kpis: kpis,
                    selectedOrigin: filters.origin,
                    returnsSelected: filters.isReturnFilter,
                    onFilter: (origin, returns) {
                      ref.read(salesFilterProvider.notifier).state = filters.copyWith(
                        origin: origin,
                        clearOrigin: origin == null || origin == filters.origin,
                        returnsOnly: returns && !filters.isReturnFilter,
                      );
                    },
                  ),
                ),
              ),
            ),

            // Search Bar
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: AppSearchBar(
                  hint: 'Search by Order ID, customer, phone...',
                  onChanged: (q) {
                    ref.read(salesFilterProvider.notifier).state = filters.copyWith(searchQuery: q);
                  },
                ),
              ),
            ),

            // Origin Quick Filter Chips
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    _filterChip(ref, 'All Sales', filters.origin == null && !filters.isReturnFilter, () {
                      ref.read(salesFilterProvider.notifier).state = filters.copyWith(clearOrigin: true, returnsOnly: false);
                    }),
                    const SizedBox(width: 8),
                    _filterChip(ref, 'Offline Orders', filters.origin == 'OFFLINE', () {
                      ref.read(salesFilterProvider.notifier).state = filters.copyWith(origin: 'OFFLINE', returnsOnly: false);
                    }),
                    const SizedBox(width: 8),
                    _filterChip(ref, 'Online Store', filters.origin == 'ONLINE', () {
                      ref.read(salesFilterProvider.notifier).state = filters.copyWith(origin: 'ONLINE', returnsOnly: false);
                    }),
                    const SizedBox(width: 8),
                    _filterChip(ref, 'Sales Returns', filters.isReturnFilter, () {
                      ref.read(salesFilterProvider.notifier).state = filters.copyWith(clearOrigin: true, returnsOnly: true);
                    }),
                  ],
                ),
              ),
            ),

            // Sales List Stream
            salesAsync.when(
              loading: () => const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(child: Text('Error loading sales: $err', textAlign: TextAlign.center)),
                ),
              ),
              data: (sales) {
                if (sales.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.receipt_long_outlined, size: 48, color: AppColors.textMuted),
                            const SizedBox(height: 12),
                            Text('No Sales Records Found', style: AppTypography.h3, textAlign: TextAlign.center),
                            const SizedBox(height: 4),
                            Text(
                              'Completed billing sales and orders will appear here',
                              style: AppTypography.caption,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                return SliverPadding(
                  padding: const EdgeInsets.all(16),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, idx) {
                        final sale = sales[idx];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: SaleCard(
                            sale: sale,
                            onTap: () => context.push('/sales/${sale.id}'),
                          ),
                        );
                      },
                      childCount: sales.length,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        icon: const Icon(Icons.point_of_sale, color: Colors.white),
        label: Text('Open Billing', style: AppTypography.bodySmall.copyWith(color: Colors.white, fontWeight: FontWeight.bold)),
        onPressed: () => context.push('/pos'),
      ),
    );
  }

  Widget _filterChip(WidgetRef ref, String label, bool isSelected, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => onTap(),
    );
  }
}
