import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/stat_card.dart';
import '../../data/models/customer_ledger_model.dart';
import '../../data/models/customer_model.dart';
import '../../data/providers/customer_providers.dart';

class CustomersScreen extends ConsumerWidget {
  const CustomersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customersAsync = ref.watch(customersListProvider);
    final statsAsync = ref.watch(customerDirectoryStatsProvider);
    final activeFilter = ref.watch(customerListFilterProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Customers & Khata'),
        actions: [
          IconButton(
            icon: const Icon(Icons.person_add_alt_1_rounded),
            tooltip: 'Add Customer',
            onPressed: () => context.push('/customers/add'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/customers/add'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add Customer'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(customersListProvider);
          ref.invalidate(customerDirectoryStatsProvider);
        },
        child: CustomScrollView(
          slivers: [
            // KPI Summary Strip
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: statsAsync.when(
                  loading: () => const SizedBox(
                    height: 92,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (_, _) => const SizedBox.shrink(),
                  data: (stats) => Row(
                    children: [
                      Expanded(
                        child: StatCard(
                          title: 'Total Customers',
                          value: '${stats.totalCount}',
                          subtitle: '${stats.creditEnabledCount} credit accounts',
                          icon: Icons.people_alt_outlined,
                          iconColor: AppColors.primary,
                          iconBgColor: AppColors.primaryLighter,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: StatCard(
                          title: 'Total Outstanding',
                          value: '₹${stats.totalOutstanding.toStringAsFixed(0)}',
                          subtitle: '${stats.outstandingCount} pending dues',
                          icon: Icons.account_balance_wallet_outlined,
                          iconColor: AppColors.error,
                          iconBgColor: AppColors.errorBg,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Search & Filter Chips
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppSearchBar(
                      hint: 'Search name, phone, ID or GST...',
                      onChanged: (val) =>
                          ref.read(customerListQueryProvider.notifier).state = val,
                      onClear: () =>
                          ref.read(customerListQueryProvider.notifier).state = '',
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: CustomerFilter.values.map((f) {
                          final selected = activeFilter == f;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: Text(f.label),
                              selected: selected,
                              onSelected: (_) => ref
                                  .read(customerListFilterProvider.notifier)
                                  .state = f,
                              selectedColor: AppColors.primaryLighter,
                              checkmarkColor: AppColors.primary,
                              labelStyle: AppTypography.caption.copyWith(
                                color: selected ? AppColors.primary : AppColors.textSecondary,
                                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Customer List
            customersAsync.when(
              loading: () => const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => SliverFillRemaining(
                hasScrollBody: false,
                child: AppEmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Failed to Load Customers',
                  description: err.toString(),
                  actionText: 'Retry',
                  onActionPressed: () => ref.invalidate(customersListProvider),
                ),
              ),
              data: (customers) {
                if (customers.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: AppEmptyState(
                      icon: Icons.person_search_rounded,
                      title: 'No customers found',
                      description: 'Try adjusting your search or filter, or add a new customer.',
                      actionText: 'Add Customer',
                      onActionPressed: () => context.push('/customers/add'),
                    ),
                  );
                }

                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                  sliver: SliverList.separated(
                    itemCount: customers.length,
                    separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) =>
                        _CustomerListCard(customer: customers[index]),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomerListCard extends StatelessWidget {
  final CustomerModel customer;

  const _CustomerListCard({required this.customer});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: () => context.push('/customers/${customer.id}'),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: AppColors.primaryLighter,
            child: Text(
              customer.initials,
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      customer.name,
                      style: AppTypography.h4,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (customer.gstNumber != null)
                      const AppBadge(
                        label: 'GST',
                        type: AppBadgeType.info,
                        showDot: false,
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${customer.uiId} · ${customer.displayContact}',
                  style: AppTypography.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (customer.creditInfo.enabled) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Limit: ₹${customer.creditInfo.limit.toStringAsFixed(0)} · Avail: ₹${customer.availableCredit.toStringAsFixed(0)}',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '₹${customer.outstanding.toStringAsFixed(2)}',
                style: AppTypography.monoBold.copyWith(
                  color: customer.hasOutstanding ? AppColors.error : AppColors.success,
                ),
              ),
              const SizedBox(height: 2),
              AppBadge(
                label: customer.hasOutstanding ? 'Outstanding' : 'Cleared',
                type: customer.hasOutstanding
                    ? AppBadgeType.error
                    : AppBadgeType.success,
                showDot: false,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
