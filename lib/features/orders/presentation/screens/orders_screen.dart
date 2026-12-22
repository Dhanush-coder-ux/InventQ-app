import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/backend_export_sheet.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../data/models/order_filter_model.dart';
import '../../data/providers/order_providers.dart';
import '../widgets/order_card.dart';
import '../widgets/order_date_filter_sheet.dart';
import '../widgets/order_status_ui.dart';
import '../widgets/return_request_card.dart';

class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openDateFilter(OrderFilterModel currentFilter) async {
    final res = await OrderDateFilterSheet.show(
      context: context,
      initialStart: currentFilter.fromDate,
      initialEnd: currentFilter.toDate,
      initialPreset: currentFilter.datePresetLabel,
    );
    if (res == null) return;
    if (res.startDate == null || res.endDate == null) {
      ref.read(orderFilterProvider.notifier).state =
          currentFilter.copyWith(clearDates: true);
    } else {
      ref.read(orderFilterProvider.notifier).state = currentFilter.copyWith(
        fromDate: res.startDate,
        toDate: res.endDate,
        datePresetLabel: res.presetLabel,
      );
    }
  }

  void _refreshAll() {
    ref.invalidate(ordersListProvider);
    ref.invalidate(orderStatusCountsProvider);
    ref.invalidate(returnRequestsListProvider);
    ref.invalidate(allReturnRequestsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(orderFilterProvider);
    final countsAsync = ref.watch(orderStatusCountsProvider);
    final counts = countsAsync.valueOrNull ?? const <String, int>{};
    final isReturnTab = filter.tab == OrderPipelineTab.returnRequests;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async => _refreshAll(),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Header + Date Filter + Return Requests Shortcut
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Digital Store Orders', style: AppTypography.h3),
                          Text(
                            'Manage online fulfillment & returns',
                            style: AppTypography.caption,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Export Orders',
                      onPressed: () => BackendExportSheet.show(
                        context,
                        servicePath: '/orders',
                        title: 'Export Orders',
                      ),
                      icon: const Icon(
                        Icons.download_outlined,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Return Requests Dashboard',
                      onPressed: () => context.push('/orders/returns'),
                      icon: const Icon(
                        Icons.assignment_return_outlined,
                        color: AppColors.primary,
                      ),
                    ),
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
                      onPressed: _refreshAll,
                      icon: const Icon(
                        Icons.refresh_rounded,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Search Bar
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: AppSearchBar(
                  controller: _searchController,
                  hint: 'Search Order ID, customer, phone, item...',
                  onChanged: (val) {
                    ref.read(orderFilterProvider.notifier).state =
                        filter.copyWith(searchQuery: val);
                  },
                ),
              ),
            ),

            // Active Date Chip
            if (filter.hasDateFilter)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: Row(
                    children: [
                      Chip(
                        avatar: const Icon(Icons.date_range_outlined,
                            size: 15, color: AppColors.primary),
                        label: Text(
                          filter.datePresetLabel ?? 'Date Filtered',
                          style: AppTypography.captionBold
                              .copyWith(color: AppColors.primary),
                        ),
                        backgroundColor: AppColors.primaryLighter,
                        deleteIcon: const Icon(Icons.close, size: 15),
                        onDeleted: () {
                          ref.read(orderFilterProvider.notifier).state =
                              filter.copyWith(clearDates: true);
                        },
                      ),
                    ],
                  ),
                ),
              ),

            // Pipeline Status Tabs
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Row(
                  children: OrderPipelineTab.values.map((tab) {
                    final isSelected = filter.tab == tab;
                    final count = counts[tab.key];
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        selected: isSelected,
                        showCheckmark: false,
                        label: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              tab.label,
                              style: AppTypography.captionBold.copyWith(
                                color: isSelected
                                    ? AppColors.chipSelectedText
                                    : AppColors.chipUnselectedText,
                              ),
                            ),
                            if (count != null) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? AppColors.bluePrimary
                                      : AppColors.surfaceMuted,
                                  borderRadius:
                                      BorderRadius.circular(AppRadii.full),
                                ),
                                child: Text(
                                  '$count',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: isSelected
                                        ? Colors.white
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        onSelected: (_) {
                          ref.read(orderFilterProvider.notifier).state =
                              filter.copyWith(tab: tab);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),

            // Content Area
            if (isReturnTab)
              _buildReturnRequestsSliver()
            else
              _buildOrdersSliver(filter),

            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    );
  }

  Widget _buildOrdersSliver(OrderFilterModel filter) {
    final ordersAsync = ref.watch(ordersListProvider);

    return ordersAsync.when(
      loading: () => const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: AppLoadingIndicator(message: 'Loading online orders...'),
        ),
      ),
      error: (err, _) => SliverFillRemaining(
        hasScrollBody: false,
        child: AppEmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Failed to Load Orders',
          description: err.toString(),
          actionText: 'Retry',
          onActionPressed: _refreshAll,
        ),
      ),
      data: (orders) {
        if (orders.isEmpty) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: AppEmptyState(
              icon: Icons.inbox_outlined,
              title: 'No Orders Found',
              description: filter.hasActiveFilters
                  ? 'Try clearing your search or status filter.'
                  : 'Online orders from your Digital Store will appear here.',
              actionText: filter.hasActiveFilters ? 'Clear Filters' : null,
              onActionPressed: filter.hasActiveFilters
                  ? () {
                      _searchController.clear();
                      ref.read(orderFilterProvider.notifier).state =
                          const OrderFilterModel();
                    }
                  : null,
            ),
          );
        }

        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.separated(
            itemCount: orders.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final order = orders[index];
              return OrderCard(
                order: order,
                onTap: () => context.push('/orders/${order.id}'),
                onStatusChange: (nextStatus) =>
                    OrderUiActions.handleStatusTransition(
                  context: context,
                  ref: ref,
                  order: order,
                  nextStatus: nextStatus,
                ),
                onVerifyDelivery: order.showDeliveryVerify
                    ? () => OrderUiActions.openVerifyDelivery(
                          context: context,
                          order: order,
                        )
                    : null,
                onRequestReturn: !order.status.isReturnDisallowed
                    ? () => OrderUiActions.openCreateReturnRequest(
                          context: context,
                          order: order,
                        )
                    : null,
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildReturnRequestsSliver() {
    final returnsAsync = ref.watch(allReturnRequestsProvider);

    return returnsAsync.when(
      loading: () => const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: AppLoadingIndicator(message: 'Loading return requests...'),
        ),
      ),
      error: (err, _) => SliverFillRemaining(
        hasScrollBody: false,
        child: AppEmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Failed to Load Return Requests',
          description: err.toString(),
          actionText: 'Retry',
          onActionPressed: _refreshAll,
        ),
      ),
      data: (list) {
        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              // Banner linking to full Return Management Dashboard
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warningBg,
                  borderRadius: BorderRadius.circular(AppRadii.card),
                  border: Border.all(
                    color: AppColors.warning.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.assignment_return_outlined,
                        color: Color(0xFFB45309), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Customer Return Requests',
                        style: AppTypography.h4.copyWith(
                          color: const Color(0xFF92400E),
                        ),
                      ),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFD97706),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      onPressed: () => context.push('/orders/returns'),
                      child: const Text(
                        'Dashboard →',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              if (list.isEmpty)
                const AppEmptyState(
                  icon: Icons.assignment_return_outlined,
                  title: 'No Return Requests',
                  description:
                      'Customer return requests from Digital Store orders will appear here.',
                )
              else
                ...list.map(
                  (req) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ReturnRequestCard(
                      request: req,
                      onTap: () => context.push('/orders/returns/${req.id}'),
                      onViewOrder: () => context.push('/orders/${req.orderId}'),
                    ),
                  ),
                ),
            ]),
          ),
        );
      },
    );
  }
}
