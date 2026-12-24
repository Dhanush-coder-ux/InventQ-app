import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../core/widgets/backend_export_sheet.dart';
import '../../../../core/widgets/bulk_selection_bar.dart';
import '../../../../core/widgets/excel_import_sheet.dart';
import '../../../../core/widgets/stat_card.dart';
import '../../data/models/supplier_model.dart';
import '../../data/providers/supplier_providers.dart';
import '../../data/repositories/supplier_repository.dart';
import '../widgets/supplier_record_payment_sheet.dart';

class SuppliersScreen extends ConsumerStatefulWidget {
  const SuppliersScreen({super.key});

  @override
  ConsumerState<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends ConsumerState<SuppliersScreen> {
  bool _selectionMode = false;
  bool _bulkDeleting = false;
  final Set<String> _selectedIds = {};

  Future<void> _deleteSelected() async {
    if (_selectedIds.isEmpty) return;
    final confirmed = await confirmBulkDeleteDialog(
      context,
      count: _selectedIds.length,
      entityLabel: 'suppliers',
      note:
          'Suppliers with outstanding payables cannot be deleted until settled.',
    );
    if (!confirmed || !mounted) return;
    setState(() => _bulkDeleting = true);
    try {
      await ref
          .read(supplierRepositoryProvider)
          .bulkDeleteSuppliers(_selectedIds.toList());
      ref.invalidate(suppliersListProvider);
      ref.invalidate(supplierDirectoryStatsProvider);
      if (mounted) {
        final count = _selectedIds.length;
        setState(() {
          _selectedIds.clear();
          _selectionMode = false;
        });
        ToastService.success('Deleted $count supplier(s).');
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
    final filter = ref.watch(supplierFilterProvider);
    final suppliersAsync = ref.watch(suppliersListProvider);
    final statsAsync = ref.watch(supplierDirectoryStatsProvider);
    final currentSuppliers = suppliersAsync.valueOrNull ?? const <SupplierModel>[];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Suppliers & Vendors'),
        actions: [
          IconButton(
            icon: const Icon(Icons.download_outlined),
            tooltip: 'Export Suppliers',
            onPressed: () => BackendExportSheet.show(
              context,
              servicePath: '/suppliers',
              title: 'Export Suppliers',
            ),
          ),
          IconButton(
            icon: const Icon(Icons.upload_file_outlined),
            tooltip: 'Bulk Import',
            onPressed: () => ExcelImportSheet.show(
              context,
              entityType: ImportEntityType.suppliers,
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
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.tune_rounded),
                tooltip: 'Filters',
                onPressed: () => _openFilterSheet(context, ref),
              ),
              if (filter.activeFilterCount > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${filter.activeFilterCount}',
                      style: AppTypography.caption.copyWith(color: Colors.white, fontSize: 9),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/suppliers/add'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Supplier'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(suppliersListProvider);
          ref.invalidate(supplierDirectoryStatsProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
          children: [
            // KPI Row
            statsAsync.when(
              data: (stats) => Row(
                children: [
                  Expanded(
                    child: StatCard(
                      title: 'All Suppliers',
                      value: '${stats.totalCount}',
                      icon: Icons.local_shipping_outlined,
                      subtitle: 'Registered vendors',
                      onTap: () => ref.read(supplierFilterProvider.notifier).state =
                          filter.copyWith(status: SupplierStatusFilter.all),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: StatCard(
                      title: 'Outstanding Due',
                      value: '${stats.outstandingCount}',
                      icon: Icons.account_balance_wallet_outlined,
                      iconColor: AppColors.error,
                      iconBgColor: AppColors.errorBg,
                      subtitle: 'Suppliers with unpaid balances',
                      onTap: () => ref.read(supplierFilterProvider.notifier).state =
                          filter.copyWith(
                        status: filter.status == SupplierStatusFilter.outstanding
                            ? SupplierStatusFilter.all
                            : SupplierStatusFilter.outstanding,
                      ),
                    ),
                  ),
                ],
              ),
              loading: () => const SizedBox(height: 92),
              error: (_, _) => const SizedBox.shrink(),
            ),
            const SizedBox(height: AppSpacing.md),

            // Search Bar
            AppSearchBar(
              hint: 'Search supplier, phone, GST or city...',
              onChanged: (q) => ref.read(supplierFilterProvider.notifier).state =
                  filter.copyWith(searchQuery: q),
              onClear: () => ref.read(supplierFilterProvider.notifier).state =
                  filter.copyWith(searchQuery: ''),
            ),
            const SizedBox(height: AppSpacing.sm),

            // Quick status chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ...SupplierStatusFilter.values.map((st) {
                    final selected = filter.status == st;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(st.label),
                        selected: selected,
                        onSelected: (_) => ref.read(supplierFilterProvider.notifier).state =
                            filter.copyWith(status: st),
                      ),
                    );
                  }),
                  if (filter.type != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InputChip(
                        label: Text(filter.type!.label),
                        onDeleted: () => ref.read(supplierFilterProvider.notifier).state =
                            filter.copyWith(clearType: true),
                      ),
                    ),
                ],
              ),
            ),
            if (_selectionMode) ...[
              const SizedBox(height: AppSpacing.xs),
              BulkSelectionBar(
                selectedCount: _selectedIds.length,
                totalCount: currentSuppliers.length,
                entityPluralLabel: 'suppliers',
                isDeleting: _bulkDeleting,
                onSelectAll: () => setState(() {
                  _selectedIds
                    ..clear()
                    ..addAll(currentSuppliers.map((s) => s.id));
                }),
                onClearSelection: () => setState(() => _selectedIds.clear()),
                onDeleteSelected: _deleteSelected,
                onExitSelectionMode: () => setState(() {
                  _selectionMode = false;
                  _selectedIds.clear();
                }),
              ),
            ],
            const SizedBox(height: AppSpacing.md),

            // Supplier List
            suppliersAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => AppEmptyState(
                icon: Icons.error_outline_rounded,
                title: 'Failed to load suppliers',
                description: '$err',
              ),
              data: (suppliers) {
                if (suppliers.isEmpty) {
                  return AppEmptyState(
                    icon: Icons.local_shipping_outlined,
                    title: 'No suppliers found',
                    description: 'Try clearing filters or add a new vendor/supplier.',
                    actionText: 'Add Supplier',
                    onActionPressed: () => context.push('/suppliers/add'),
                  );
                }

                return Column(
                  children: suppliers.map((s) {
                    final isSelected = _selectedIds.contains(s.id);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: _SupplierCard(
                        supplier: s,
                        selectionMode: _selectionMode,
                        selected: isSelected,
                        onToggleSelect: () => setState(() {
                          if (isSelected) {
                            _selectedIds.remove(s.id);
                          } else {
                            _selectedIds.add(s.id);
                          }
                        }),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openFilterSheet(BuildContext context, WidgetRef ref) {
    final current = ref.read(supplierFilterProvider);
    SupplierStatusFilter status = current.status;
    SupplierType? type = current.type;
    DateTime? fromDate = current.fromDate;
    DateTime? toDate = current.toDate;
    final cityCtrl = TextEditingController(text: current.city ?? '');
    final stateCtrl = TextEditingController(text: current.state ?? '');

    AppBottomSheet.show(
      context: context,
      title: 'Filter Suppliers',
      child: StatefulBuilder(
        builder: (ctx, setModalState) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Balance Status', style: AppTypography.label),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: SupplierStatusFilter.values.map((s) {
                    return ChoiceChip(
                      label: Text(s.label),
                      selected: status == s,
                      onSelected: (_) => setModalState(() => status = s),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Text('Supplier Type', style: AppTypography.label),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('All Types'),
                      selected: type == null,
                      onSelected: (_) => setModalState(() => type = null),
                    ),
                    ...SupplierType.values.map((t) {
                      return ChoiceChip(
                        label: Text(t.label),
                        selected: type == t,
                        onSelected: (_) => setModalState(() => type = t),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: 'City',
                        hint: 'e.g. Bengaluru',
                        controller: cityCtrl,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppTextField(
                        label: 'State',
                        hint: 'e.g. Karnataka',
                        controller: stateCtrl,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text('Created Date Range', style: AppTypography.label),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.calendar_today_outlined, size: 15),
                        label: Text(
                          fromDate != null
                              ? DateFormat('dd MMM yyyy').format(fromDate!)
                              : 'From Date',
                        ),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: fromDate ?? DateTime.now(),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) {
                            setModalState(() => fromDate = picked);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.event_outlined, size: 15),
                        label: Text(
                          toDate != null
                              ? DateFormat('dd MMM yyyy').format(toDate!)
                              : 'To Date',
                        ),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: toDate ?? fromDate ?? DateTime.now(),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) {
                            setModalState(() => toDate = picked);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        text: 'Reset',
                        variant: AppButtonVariant.outline,
                        onPressed: () {
                          ref.read(supplierFilterProvider.notifier).state =
                              SupplierFilterModel(searchQuery: current.searchQuery);
                          Navigator.pop(ctx);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AppButton(
                        text: 'Apply Filters',
                        onPressed: () {
                          ref.read(supplierFilterProvider.notifier).state = current.copyWith(
                            status: status,
                            type: type,
                            clearType: type == null,
                            city: cityCtrl.text.trim(),
                            clearCity: cityCtrl.text.trim().isEmpty,
                            state: stateCtrl.text.trim(),
                            clearState: stateCtrl.text.trim().isEmpty,
                            fromDate: fromDate,
                            clearFromDate: fromDate == null,
                            toDate: toDate,
                            clearToDate: toDate == null,
                          );
                          Navigator.pop(ctx);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    ).whenComplete(() {
      cityCtrl.dispose();
      stateCtrl.dispose();
    });
  }
}

class _SupplierCard extends ConsumerWidget {
  final SupplierModel supplier;
  final bool selectionMode;
  final bool selected;
  final VoidCallback? onToggleSelect;

  const _SupplierCard({
    required this.supplier,
    this.selectionMode = false,
    this.selected = false,
    this.onToggleSelect,
  });

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppCard(
      onTap: selectionMode
          ? onToggleSelect
          : () => context.push('/suppliers/${supplier.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (selectionMode) ...[
                Checkbox(
                  value: selected,
                  onChanged: (_) => onToggleSelect?.call(),
                ),
                const SizedBox(width: 4),
              ],
              CircleAvatar(
                radius: 20,
                backgroundColor: AppColors.primaryLighter,
                child: Text(
                  supplier.initials,
                  style: AppTypography.buttonSmall.copyWith(color: AppColors.primary),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      supplier.name,
                      style: AppTypography.h4,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 4,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (supplier.uiId.isNotEmpty)
                          Text(
                            '${supplier.uiId} ·',
                            style: AppTypography.caption.copyWith(
                              fontFamily: AppTypography.fontMono,
                            ),
                          ),
                        if (supplier.phone.isNotEmpty)
                          Text(supplier.phone, style: AppTypography.caption),
                        if (supplier.address.shortLocation.isNotEmpty)
                          Text(
                            '· ${supplier.address.shortLocation}',
                            style: AppTypography.caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                    if (supplier.email != null &&
                        supplier.email!.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Text(
                          supplier.email!.trim(),
                          style: AppTypography.caption.copyWith(fontSize: 11),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 0,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 115),
                  child: StatusBadge(
                    label: supplier.type.label,
                    style: DigitalStoreStatusColors.onStore,
                    compact: true,
                    showDot: false,
                  ),
                ),
              ),
            ],
          ),
          if (supplier.contactPerson != null &&
              supplier.contactPerson!.name.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              [
                'POC: ${supplier.contactPerson!.name.trim()}',
                if ((supplier.contactPerson!.mobileNumber ?? '').trim().isNotEmpty)
                  supplier.contactPerson!.mobileNumber!.trim(),
                if ((supplier.contactPerson!.email ?? '').trim().isNotEmpty)
                  supplier.contactPerson!.email!.trim(),
              ].join(' · '),
              style: AppTypography.caption.copyWith(
                color: AppColors.textSecondary,
                fontSize: 11,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (supplier.gstNumber != null &&
              supplier.gstNumber!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'GSTIN: ${supplier.gstNumber}',
              style: AppTypography.caption.copyWith(fontFamily: 'monospace'),
            ),
          ],
          const Divider(height: 18),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Outstanding Payable', style: AppTypography.caption),
                    const SizedBox(height: 2),
                    Text(
                      _inr.format(supplier.outstanding),
                      style: AppTypography.monoBold.copyWith(
                        color: supplier.hasOutstanding ? AppColors.error : AppColors.success,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton.icon(
                      onPressed: supplier.isActive
                          ? () => context.push(
                              '/purchases/add?supplierId=${supplier.id}',
                            )
                          : null,
                      icon: const Icon(Icons.add_shopping_cart_rounded, size: 16),
                      label: Text(supplier.isActive ? 'Purchase' : 'Inactive'),
                    ),
                    if (supplier.hasOutstanding)
                      TextButton.icon(
                        onPressed: () => SupplierRecordPaymentSheet.show(
                          context,
                          supplierId: supplier.id,
                          supplierName: supplier.name,
                        ),
                        icon: const Icon(Icons.payments_outlined, size: 16),
                        label: const Text('Pay'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
