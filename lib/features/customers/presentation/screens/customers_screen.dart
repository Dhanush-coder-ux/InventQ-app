import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/backend_export_sheet.dart';
import '../../../../core/widgets/bulk_selection_bar.dart';
import '../../../../core/widgets/excel_import_sheet.dart';
import '../../../../core/widgets/stat_card.dart';
import '../../data/models/customer_ledger_model.dart';
import '../../data/models/customer_model.dart';
import '../../data/providers/customer_providers.dart';
import '../../data/repositories/customer_repository.dart';

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  static final _dateFmt = DateFormat('dd MMM yyyy');
  bool _selectionMode = false;
  bool _bulkDeleting = false;
  final Set<String> _selectedIds = {};

  Future<void> _pickDate({required bool isFrom}) async {
    final now = DateTime.now();
    final initial = isFrom
        ? (ref.read(customerFromDateProvider) ?? now)
        : (ref.read(customerToDateProvider) ?? now);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (picked == null || !mounted) return;
    if (isFrom) {
      ref.read(customerFromDateProvider.notifier).state = picked;
    } else {
      ref.read(customerToDateProvider.notifier).state = picked;
    }
  }

  Future<void> _deleteSelected() async {
    if (_selectedIds.isEmpty) return;
    final confirmed = await confirmBulkDeleteDialog(
      context,
      count: _selectedIds.length,
      entityLabel: 'customers',
      note:
          'Customers with pending outstanding dues cannot be deleted until settled.',
    );
    if (!confirmed || !mounted) return;
    setState(() => _bulkDeleting = true);
    try {
      await ref
          .read(customerRepositoryProvider)
          .bulkDeleteCustomers(_selectedIds.toList());
      ref.invalidate(customersListProvider);
      ref.invalidate(customerDirectoryStatsProvider);
      if (mounted) {
        final count = _selectedIds.length;
        setState(() {
          _selectedIds.clear();
          _selectionMode = false;
        });
        ToastService.success('Deleted $count customer(s).');
      }
    } catch (e) {
      if (mounted) {
        ToastService.error('Bulk delete failed: $e');
      }
    } finally {
      if (mounted) setState(() => _bulkDeleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final customersAsync = ref.watch(customersListProvider);
    final statsAsync = ref.watch(customerDirectoryStatsProvider);
    final activeFilter = ref.watch(customerListFilterProvider);
    final fromDate = ref.watch(customerFromDateProvider);
    final toDate = ref.watch(customerToDateProvider);
    final currentCustomers = customersAsync.valueOrNull ?? const <CustomerModel>[];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Customers & Khata'),
        actions: [
          IconButton(
            icon: const Icon(Icons.account_balance_outlined),
            tooltip: 'Balance Summary',
            onPressed: () => context.push('/customers-summary'),
          ),
          IconButton(
            icon: const Icon(Icons.download_outlined),
            tooltip: 'Export Customers',
            onPressed: () => BackendExportSheet.show(
              context,
              servicePath: '/customers',
              title: 'Export Customers',
            ),
          ),
          IconButton(
            icon: const Icon(Icons.upload_file_outlined),
            tooltip: 'Bulk Import',
            onPressed: () => ExcelImportSheet.show(
              context,
              entityType: ImportEntityType.customers,
            ),
          ),
          IconButton(
            icon: Icon(
              _selectionMode
                  ? Icons.close_rounded
                  : Icons.checklist_rtl_rounded,
            ),
            tooltip: _selectionMode ? 'Cancel Selection' : 'Bulk Select',
            onPressed: () => setState(() {
              _selectionMode = !_selectionMode;
              if (!_selectionMode) _selectedIds.clear();
            }),
          ),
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
                          title: 'All Customers',
                          onTap: () => ref.read(customerListFilterProvider.notifier).state = CustomerFilter.all,
                          value: '${stats.totalCount}',
                          subtitle: 'All registered customers',
                          icon: Icons.people_alt_outlined,
                          iconColor: AppColors.primary,
                          iconBgColor: AppColors.primaryLighter,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: StatCard(
                          title: 'Outstanding Due',
                          onTap: () => ref.read(customerListFilterProvider.notifier).state =
                              activeFilter == CustomerFilter.outstanding ? CustomerFilter.all : CustomerFilter.outstanding,
                          value: '${stats.outstandingCount}',
                          subtitle: 'Customers with unpaid balances',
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
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ActionChip(
                            avatar: const Icon(Icons.date_range_outlined, size: 16),
                            label: Text(
                              fromDate == null
                                  ? 'From Date'
                                  : 'From: ${_dateFmt.format(fromDate)}',
                            ),
                            onPressed: () => _pickDate(isFrom: true),
                          ),
                          const SizedBox(width: 8),
                          ActionChip(
                            avatar: const Icon(Icons.event_outlined, size: 16),
                            label: Text(
                              toDate == null
                                  ? 'To Date'
                                  : 'To: ${_dateFmt.format(toDate)}',
                            ),
                            onPressed: () => _pickDate(isFrom: false),
                          ),
                          if (fromDate != null || toDate != null) ...[
                            const SizedBox(width: 6),
                            TextButton(
                              onPressed: () {
                                ref.read(customerFromDateProvider.notifier).state =
                                    null;
                                ref.read(customerToDateProvider.notifier).state =
                                    null;
                              },
                              child: const Text('Clear Dates'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (_selectionMode)
              SliverToBoxAdapter(
                child: BulkSelectionBar(
                  selectedCount: _selectedIds.length,
                  totalCount: currentCustomers.length,
                  entityPluralLabel: 'customers',
                  isDeleting: _bulkDeleting,
                  onSelectAll: () => setState(() {
                    _selectedIds
                      ..clear()
                      ..addAll(currentCustomers.map((c) => c.id));
                  }),
                  onClearSelection: () => setState(() => _selectedIds.clear()),
                  onDeleteSelected: _deleteSelected,
                  onExitSelectionMode: () => setState(() {
                    _selectionMode = false;
                    _selectedIds.clear();
                  }),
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
                    itemBuilder: (context, index) {
                      final customer = customers[index];
                      final isSelected = _selectedIds.contains(customer.id);
                      return _CustomerListCard(
                        customer: customer,
                        selectionMode: _selectionMode,
                        selected: isSelected,
                        onToggleSelect: () => setState(() {
                          if (isSelected) {
                            _selectedIds.remove(customer.id);
                          } else {
                            _selectedIds.add(customer.id);
                          }
                        }),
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
}

class _CustomerListCard extends StatelessWidget {
  final CustomerModel customer;
  final bool selectionMode;
  final bool selected;
  final VoidCallback? onToggleSelect;

  const _CustomerListCard({
    required this.customer,
    this.selectionMode = false,
    this.selected = false,
    this.onToggleSelect,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: selectionMode
          ? onToggleSelect
          : () => context.push('/customers/${customer.id}'),
      child: Row(
        children: [
          if (selectionMode) ...[
            Checkbox(
              value: selected,
              onChanged: (_) => onToggleSelect?.call(),
            ),
            const SizedBox(width: 4),
          ],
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
                      const AttributeBadge.gst(),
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
                  color: customer.hasOutstanding
                      ? PaymentStatusColors.pending.effectiveTableText
                      : PaymentStatusColors.paid.effectiveTableText,
                ),
              ),
              const SizedBox(height: 2),
              StatusBadge(
                label: customer.hasOutstanding ? 'Outstanding' : 'Cleared',
                style: customer.hasOutstanding
                    ? PaymentStatusColors.pending
                    : PaymentStatusColors.paid,
                compact: true,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
