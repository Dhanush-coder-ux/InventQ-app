import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/bulk_selection_bar.dart';
import '../../../../core/widgets/stat_card.dart';
import '../../data/models/customer_ledger_model.dart';
import '../../data/models/customer_model.dart';
import '../../data/providers/customer_providers.dart';
import '../../data/repositories/customer_repository.dart';
import '../widgets/collect_payment_sheet.dart';

/// React `CustomerBalanceSummary` parity screen (`/customers-summary`):
/// 4 KPI cards, status + date filters, column visibility persistence,
/// multi-select bulk deletion, and inline Pay / View / Edit / Delete actions.
class CustomerBalanceSummaryScreen extends ConsumerStatefulWidget {
  const CustomerBalanceSummaryScreen({super.key});

  @override
  ConsumerState<CustomerBalanceSummaryScreen> createState() =>
      _CustomerBalanceSummaryScreenState();
}

class _CustomerBalanceSummaryScreenState
    extends ConsumerState<CustomerBalanceSummaryScreen> {
  static const _prefsKey = 'customer_table_columns';
  static final _inr =
      NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);
  static final _inrCompact =
      NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
  static final _dateFmt = DateFormat('dd MMM yyyy');

  static const _columnLabels = <String, String>{
    'phone': 'Mobile / Contact',
    'company': 'Company',
    'customerType': 'Customer Type',
    'creditLimit': 'Credit Limit',
    'availableCredit': 'Available Credit',
    'totalSpent': 'Total Spent',
    'gst': 'GSTIN',
  };

  Set<String> _visibleColumns = {
    'phone',
    'creditLimit',
    'availableCredit',
    'totalSpent',
  };

  bool _selectionMode = false;
  bool _bulkDeleting = false;
  final Set<String> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    _loadVisibleColumns();
  }

  Future<void> _loadVisibleColumns() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_prefsKey);
      if (saved != null && saved.isNotEmpty && mounted) {
        setState(() => _visibleColumns = saved.toSet());
      }
    } catch (_) {
      // Fallback to default columns if preferences are unavailable.
    }
  }

  Future<void> _saveVisibleColumns(Set<String> next) async {
    setState(() => _visibleColumns = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefsKey, next.toList());
    } catch (_) {
      // Ignore storage failures safely.
    }
  }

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

  Future<void> _openColumnSelector() async {
    final draft = Set<String>.from(_visibleColumns);
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Visible Columns'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: _columnLabels.entries.map((entry) {
                return CheckboxListTile(
                  value: draft.contains(entry.key),
                  title: Text(entry.value),
                  controlAffinity: ListTileControlAffinity.leading,
                  onChanged: (checked) {
                    setDialogState(() {
                      if (checked == true) {
                        draft.add(entry.key);
                      } else {
                        draft.remove(entry.key);
                      }
                    });
                  },
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                _saveVisibleColumns(draft);
                Navigator.of(ctx).pop();
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _collectPayment(CustomerModel customer) async {
    if (!customer.hasOutstanding) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CollectPaymentSheet(customer: customer),
    );
    ref.invalidate(customersListProvider);
    ref.invalidate(customerDirectoryStatsProvider);
  }

  Future<void> _deleteSingle(CustomerModel customer) async {
    if (customer.hasOutstanding) {
      ToastService.error('Clear ₹${customer.outstanding.toStringAsFixed(2)} outstanding before deleting ${customer.name}.');
      return;
    }
    final confirmed = await confirmBulkDeleteDialog(
      context,
      count: 1,
      entityLabel: 'customer (${customer.name})',
    );
    if (!confirmed || !mounted) return;
    try {
      await ref.read(customerRepositoryProvider).deleteCustomer(customer.id);
      ref.invalidate(customersListProvider);
      ref.invalidate(customerDirectoryStatsProvider);
      if (mounted) {
        ToastService.success('${customer.name} deleted.');
      }
    } catch (e) {
      if (mounted) {
        ToastService.error('Delete failed: $e');
      }
    }
  }

  Future<void> _deleteSelected() async {
    if (_selectedIds.isEmpty) return;
    final confirmed = await confirmBulkDeleteDialog(
      context,
      count: _selectedIds.length,
      entityLabel: 'customers',
      note:
          'Customers with pending outstanding balances cannot be deleted until settled.',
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
    final currentCustomers =
        customersAsync.valueOrNull ?? const <CustomerModel>[];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Customer Balance Summary'),
        actions: [
          IconButton(
            icon: const Icon(Icons.view_column_outlined),
            tooltip: 'Configure Columns',
            onPressed: _openColumnSelector,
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
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(customersListProvider);
          ref.invalidate(customerDirectoryStatsProvider);
        },
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: statsAsync.when(
                  loading: () => const SizedBox(
                    height: 168,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (_, _) => const SizedBox.shrink(),
                  data: (stats) => Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: StatCard(
                              title: 'Total Customers',
                              onTap: () => ref.read(customerListFilterProvider.notifier).state = CustomerFilter.all,
                              value: '${stats.totalCount}',
                              subtitle: 'Active ledger directory',
                              icon: Icons.people_alt_outlined,
                              iconColor: AppColors.primary,
                              iconBgColor: AppColors.primaryLighter,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: StatCard(
                              title: 'Active Customers',
                              onTap: () => ref.read(customerListFilterProvider.notifier).state =
                                  activeFilter == CustomerFilter.active ? CustomerFilter.all : CustomerFilter.active,
                              value: '${stats.activeCount}',
                              icon: Icons.people_outline,
                              iconColor: AppColors.success,
                              iconBgColor: AppColors.successBg,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: StatCard(
                              title: 'Outstanding Customers',
                              titleMaxLines: 2,
                              onTap: () => ref.read(customerListFilterProvider.notifier).state =
                                  activeFilter == CustomerFilter.outstanding ? CustomerFilter.all : CustomerFilter.outstanding,
                              value: '${stats.outstandingCount}',
                              icon: Icons.account_balance_wallet_outlined,
                              iconColor: AppColors.info,
                              iconBgColor: AppColors.infoBg,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: StatCard(
                              title: 'Outstanding Balance',
                              onTap: () => ref.read(customerListFilterProvider.notifier).state =
                                  activeFilter == CustomerFilter.outstanding ? CustomerFilter.all : CustomerFilter.outstanding,
                              value: stats.totalOutstanding == null ? '—' : _inrCompact.format(stats.totalOutstanding),
                              icon: Icons.credit_score_outlined,
                              iconColor: AppColors.success,
                              iconBgColor: AppColors.successBg,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppSearchBar(
                      hint: 'Search name, phone, ID or GST...',
                      onChanged: (val) => ref
                          .read(customerListQueryProvider.notifier)
                          .state = val,
                      onClear: () => ref
                          .read(customerListQueryProvider.notifier)
                          .state = '',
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
                            avatar: const Icon(Icons.date_range_outlined,
                                size: 16),
                            label: Text(
                              fromDate == null
                                  ? 'From Date'
                                  : 'From: ${_dateFmt.format(fromDate)}',
                            ),
                            onPressed: () => _pickDate(isFrom: true),
                          ),
                          const SizedBox(width: 8),
                          ActionChip(
                            avatar:
                                const Icon(Icons.event_outlined, size: 16),
                            label: Text(
                              toDate == null
                                  ? 'To Date'
                                  : 'To: ${_dateFmt.format(toDate)}',
                            ),
                            onPressed: () => _pickDate(isFrom: false),
                          ),
                          if (fromDate != null ||
                              toDate != null ||
                              activeFilter != CustomerFilter.all ||
                              ref.read(customerListQueryProvider).isNotEmpty) ...[
                            const SizedBox(width: 6),
                            TextButton(
                              onPressed: () {
                                ref
                                    .read(customerFromDateProvider.notifier)
                                    .state = null;
                                ref
                                    .read(customerToDateProvider.notifier)
                                    .state = null;
                                ref
                                    .read(customerListFilterProvider.notifier)
                                    .state = CustomerFilter.all;
                                ref
                                    .read(customerListQueryProvider.notifier)
                                    .state = '';
                              },
                              child: const Text('Reset'),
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
                  onClearSelection: () =>
                      setState(() => _selectedIds.clear()),
                  onDeleteSelected: _deleteSelected,
                  onExitSelectionMode: () => setState(() {
                    _selectionMode = false;
                    _selectedIds.clear();
                  }),
                ),
              ),
            customersAsync.when(
              loading: () => const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => SliverFillRemaining(
                hasScrollBody: false,
                child: AppEmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Failed to load summary',
                  description: '$err',
                  actionText: 'Retry',
                  onActionPressed: () => ref.invalidate(customersListProvider),
                ),
              ),
              data: (customers) {
                if (customers.isEmpty) {
                  return const SliverFillRemaining(
                    hasScrollBody: false,
                    child: AppEmptyState(
                      icon: Icons.account_balance_outlined,
                      title: 'No matching customer balances',
                      description: 'Adjust filters or date range to view dues.',
                    ),
                  );
                }
                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  sliver: SliverList.separated(
                    itemCount: customers.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      final customer = customers[index];
                      final isSelected = _selectedIds.contains(customer.id);
                      return _SummaryCustomerCard(
                        customer: customer,
                        inr: _inr,
                        visibleColumns: _visibleColumns,
                        selectionMode: _selectionMode,
                        selected: isSelected,
                        onToggleSelect: () => setState(() {
                          if (isSelected) {
                            _selectedIds.remove(customer.id);
                          } else {
                            _selectedIds.add(customer.id);
                          }
                        }),
                        onPay: () => _collectPayment(customer),
                        onView: () =>
                            context.push('/customers/${customer.id}'),
                        onEdit: () =>
                            context.push('/customers/${customer.id}/edit'),
                        onDelete: () => _deleteSingle(customer),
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

class _SummaryCustomerCard extends StatelessWidget {
  final CustomerModel customer;
  final NumberFormat inr;
  final Set<String> visibleColumns;
  final bool selectionMode;
  final bool selected;
  final VoidCallback onToggleSelect;
  final VoidCallback onPay;
  final VoidCallback onView;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _SummaryCustomerCard({
    required this.customer,
    required this.inr,
    required this.visibleColumns,
    required this.selectionMode,
    required this.selected,
    required this.onToggleSelect,
    required this.onPay,
    required this.onView,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final details = <String>[
      if (visibleColumns.contains('phone') &&
          customer.displayContact.isNotEmpty)
        customer.displayContact,
      if (visibleColumns.contains('company') &&
          (customer.company?.isNotEmpty ?? false))
        customer.company!,
      if (visibleColumns.contains('customerType'))
        'Type: ${customer.customerType}',
      if (visibleColumns.contains('gst') && customer.gstNumber != null)
        'GST: ${customer.gstNumber}',
    ];

    return AppCard(
      onTap: selectionMode ? onToggleSelect : onView,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (selectionMode) ...[
                Checkbox(value: selected, onChanged: (_) => onToggleSelect()),
                const SizedBox(width: 4),
              ],
              CircleAvatar(
                radius: 18,
                backgroundColor: AppColors.primaryLighter,
                child: Text(
                  customer.initials,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customer.name,
                      style: AppTypography.h4,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      details.isEmpty
                          ? customer.uiId
                          : '${customer.uiId} · ${details.join(' · ')}',
                      style: AppTypography.caption,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    inr.format(customer.outstanding),
                    style: AppTypography.monoBold.copyWith(
                      color: customer.hasOutstanding
                          ? PaymentStatusColors.pending.effectiveTableText
                          : PaymentStatusColors.paid.effectiveTableText,
                    ),
                  ),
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
          if (visibleColumns.contains('creditLimit') ||
              visibleColumns.contains('availableCredit') ||
              visibleColumns.contains('totalSpent')) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                if (visibleColumns.contains('creditLimit') &&
                    customer.creditInfo.enabled)
                  Text(
                    'Limit: ${inr.format(customer.creditInfo.limit)}',
                    style: AppTypography.caption,
                  ),
                if (visibleColumns.contains('availableCredit') &&
                    customer.creditInfo.enabled)
                  Text(
                    'Avail: ${inr.format(customer.availableCredit)}',
                    style: AppTypography.caption,
                  ),
                if (visibleColumns.contains('totalSpent'))
                  Text(
                    'Spent: ${inr.format(customer.totalSpent)}',
                    style: AppTypography.caption,
                  ),
              ],
            ),
          ],
          const Divider(height: 16),
          Row(
            children: [
              FilledButton.tonalIcon(
                onPressed: customer.hasOutstanding ? onPay : null,
                icon: const Icon(Icons.payments_outlined, size: 16),
                label: const Text('Pay'),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit'),
              ),
              const Spacer(),
              IconButton(
                tooltip: customer.hasOutstanding
                    ? 'Clear due before deleting'
                    : 'Delete customer',
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: customer.hasOutstanding
                      ? AppColors.textMuted
                      : AppColors.error,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
