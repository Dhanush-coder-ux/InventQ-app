import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/stat_card.dart';
import '../../data/models/order_filter_model.dart';
import '../../data/providers/order_providers.dart';
import '../widgets/order_date_filter_sheet.dart';
import '../widgets/order_status_ui.dart';
import '../widgets/return_request_card.dart';

class ReturnRequestsScreen extends ConsumerStatefulWidget {
  const ReturnRequestsScreen({super.key});

  @override
  ConsumerState<ReturnRequestsScreen> createState() =>
      _ReturnRequestsScreenState();
}

class _ReturnRequestsScreenState extends ConsumerState<ReturnRequestsScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refresh() {
    ref.invalidate(returnRequestsListProvider);
    ref.invalidate(allReturnRequestsProvider);
  }

  Future<void> _openDateFilter(ReturnRequestFilterModel filter) async {
    final res = await OrderDateFilterSheet.show(
      context: context,
      initialStart: filter.fromDate,
      initialEnd: filter.toDate,
      initialPreset: filter.datePresetLabel,
    );
    if (res == null) return;
    if (res.startDate == null || res.endDate == null) {
      ref.read(returnRequestsFilterProvider.notifier).state =
          filter.copyWith(clearDates: true);
    } else {
      ref.read(returnRequestsFilterProvider.notifier).state = filter.copyWith(
        fromDate: res.startDate,
        toDate: res.endDate,
        datePresetLabel: res.presetLabel,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(returnRequestsFilterProvider);
    final kpis = ref.watch(returnRequestsKpisProvider);
    final requestsAsync = ref.watch(returnRequestsListProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Return Requests', style: AppTypography.h3),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Filter by Date',
            onPressed: () => _openDateFilter(filter),
            icon: Icon(
              Icons.calendar_today_outlined,
              size: 20,
              color: filter.hasDateFilter
                  ? AppColors.primary
                  : AppColors.textSecondary,
            ),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _refresh,
            icon: const Icon(
              Icons.refresh_rounded,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => _refresh(),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // KPI StatCard Carousel
            SliverToBoxAdapter(
              child: SizedBox(
                height: 152,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                  children: [
                    SizedBox(
                      width: 155,
                      child: StatCard(
                        title: 'TOTAL REQUESTS',
                        value: '${kpis.total}',
                        subtitle: kpis.totalRefundSum > 0
                            ? formatOrderCurrency(kpis.totalRefundSum)
                            : null,
                        icon: Icons.assignment_return_outlined,
                        onTap: () => ref
                            .read(returnRequestsFilterProvider.notifier)
                            .state = filter.copyWith(statusFilter: 'ALL'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 145,
                      child: StatCard(
                        title: 'PENDING REVIEW',
                        value: '${kpis.pending}',
                        icon: Icons.pending_actions_outlined,
                        iconColor: const Color(0xFFB45309),
                        iconBgColor: AppColors.warningBg,
                        onTap: () => ref
                            .read(returnRequestsFilterProvider.notifier)
                            .state = filter.copyWith(statusFilter: 'PENDING'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 140,
                      child: StatCard(
                        title: 'ACCEPTED',
                        value: '${kpis.accepted}',
                        icon: Icons.check_circle_outline_rounded,
                        iconColor: AppColors.success,
                        iconBgColor: AppColors.successBg,
                        onTap: () => ref
                            .read(returnRequestsFilterProvider.notifier)
                            .state = filter.copyWith(statusFilter: 'ACCEPTED'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 140,
                      child: StatCard(
                        title: 'REJECTED',
                        value: '${kpis.rejected}',
                        icon: Icons.cancel_outlined,
                        iconColor: AppColors.error,
                        iconBgColor: AppColors.errorBg,
                        onTap: () => ref
                            .read(returnRequestsFilterProvider.notifier)
                            .state = filter.copyWith(statusFilter: 'REJECTED'),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Search Bar
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                child: AppSearchBar(
                  controller: _searchController,
                  hint: 'Search order ID, customer, item...',
                  onChanged: (q) => ref
                      .read(returnRequestsFilterProvider.notifier)
                      .state = filter.copyWith(searchQuery: q),
                ),
              ),
            ),

            // Status Filter Chips
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Row(
                  children: [
                    _statusChip('All Requests', 'ALL', kpis.total, filter),
                    const SizedBox(width: 8),
                    _statusChip('Pending', 'PENDING', kpis.pending, filter),
                    const SizedBox(width: 8),
                    _statusChip('Accepted', 'ACCEPTED', kpis.accepted, filter),
                    const SizedBox(width: 8),
                    _statusChip('Rejected', 'REJECTED', kpis.rejected, filter),
                  ],
                ),
              ),
            ),

            // Requests List
            requestsAsync.when(
              loading: () => const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: AppLoadingIndicator(
                    message: 'Loading return requests...',
                  ),
                ),
              ),
              error: (err, _) => SliverFillRemaining(
                hasScrollBody: false,
                child: AppEmptyState(
                  icon: Icons.error_outline,
                  title: 'Failed to Load Requests',
                  description: err.toString(),
                  actionText: 'Retry',
                  onActionPressed: _refresh,
                ),
              ),
              data: (list) {
                if (list.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: AppEmptyState(
                      icon: Icons.inbox_outlined,
                      title: 'No Return Requests Found',
                      description: filter.hasActiveFilters
                          ? 'No return requests match the current filters.'
                          : 'No return requests have been submitted yet.',
                      actionText:
                          filter.hasActiveFilters ? 'Clear Filters' : null,
                      onActionPressed: filter.hasActiveFilters
                          ? () {
                              _searchController.clear();
                              ref
                                  .read(returnRequestsFilterProvider.notifier)
                                  .state = const ReturnRequestFilterModel();
                            }
                          : null,
                    ),
                  );
                }

                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  sliver: SliverList.separated(
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final req = list[index];
                      return ReturnRequestCard(
                        request: req,
                        onTap: () => context.push('/orders/returns/${req.id}'),
                        onViewOrder: () =>
                            context.push('/orders/${req.orderId}'),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusChip(
    String label,
    String value,
    int count,
    ReturnRequestFilterModel filter,
  ) {
    final selected = filter.statusFilter == value;
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      backgroundColor: Colors.white,
      selectedColor: AppColors.blueLighter,
      side: BorderSide(
        color: selected ? AppColors.bluePrimary : AppColors.border,
      ),
      label: Text(
        '$label ($count)',
        style: AppTypography.captionBold.copyWith(
          color: selected ? AppColors.bluePrimary : AppColors.textSecondary,
        ),
      ),
      onSelected: (_) {
        ref.read(returnRequestsFilterProvider.notifier).state =
            filter.copyWith(statusFilter: value);
      },
    );
  }
}
