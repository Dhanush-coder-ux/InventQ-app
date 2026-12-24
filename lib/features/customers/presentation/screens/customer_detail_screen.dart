import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../billing/data/providers/customer_controller.dart';
import '../../data/models/custom_field.dart';
import '../../data/models/customer_model.dart';
import '../../data/providers/customer_providers.dart';
import '../../data/repositories/customer_repository.dart';
import '../../data/utils/customer_outstanding_calculator.dart';
import '../widgets/collect_payment_sheet.dart';

class CustomerDetailScreen extends ConsumerStatefulWidget {
  final String customerId;

  const CustomerDetailScreen({super.key, required this.customerId});

  @override
  ConsumerState<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends ConsumerState<CustomerDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  String _ledgerSearch = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.invalidate(customerDetailProvider(widget.customerId));
      ref.invalidate(customerOrdersProvider(widget.customerId));
      ref.invalidate(customerLedgerProvider(widget.customerId));
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _confirmDelete(CustomerModel customer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Customer'),
        content: Text(
          'Are you sure you want to delete ${customer.name}? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await ref.read(customerRepositoryProvider).deleteCustomer(customer.id);
    ref.invalidate(customersListProvider);
    ref.invalidate(customerDirectoryStatsProvider);
    ref.invalidate(customerSearchResultsProvider);

    if (mounted) {
      ToastService.success('${customer.name} deleted');
      context.pop();
    }
  }

  Future<void> _editCustomFieldValue(
    CustomerModel customer,
    CustomFieldDefinition def,
    String currentVal,
  ) async {
    String draft = currentVal;
    final controller = TextEditingController(text: currentVal);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Edit ${def.labelName}'),
          content: def.type == CustomFieldType.boolean
              ? SwitchListTile(
                  title: Text(def.labelName),
                  value: draft.toLowerCase() == 'true',
                  onChanged: (val) => setDialogState(() => draft = val ? 'true' : 'false'),
                )
              : (def.type == CustomFieldType.select && def.options.isNotEmpty)
                  ? DropdownButtonFormField<String>(
                      initialValue: def.options.contains(draft) ? draft : null,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: def.labelName,
                        border: const OutlineInputBorder(),
                      ),
                      items: def.options
                          .map((o) => DropdownMenuItem(value: o, child: Text(o)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => draft = v);
                      },
                    )
                  : TextField(
                      controller: controller,
                      keyboardType: def.type == CustomFieldType.number
                          ? TextInputType.number
                          : TextInputType.text,
                      decoration: InputDecoration(
                        labelText: def.labelName,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (v) => draft = v,
                    ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(
                ctx,
                (def.type == CustomFieldType.boolean ||
                        (def.type == CustomFieldType.select &&
                            def.options.isNotEmpty))
                    ? draft
                    : controller.text.trim(),
              ),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (saved == null) return;

    await ref.read(customerRepositoryProvider).upsertCustomFieldValues(
      customer.id,
      [CustomFieldValue(fieldId: def.id, label: def.labelName, value: saved)],
    );
    ref.invalidate(customerDetailProvider(customer.id));
    ref.invalidate(customFieldDefinitionsProvider);
  }

  Future<void> _confirmToggleActive(CustomerModel customer) async {
    final nextActive = !customer.isActive;
    final action = nextActive ? 'Activate' : 'Deactivate';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$action Customer?'),
        content: Text(
          nextActive
              ? 'Allow "${customer.name}" to be selected again in Billing and orders?'
              : 'Deactivating "${customer.name}" prevents selecting them in Billing.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor:
                  nextActive ? AppColors.primary : AppColors.warning,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(customerRepositoryProvider)
          .setCustomerActive(customer.id, nextActive);
      ref.invalidate(customerDetailProvider(customer.id));
      ref.invalidate(customersListProvider);
      ref.invalidate(customerDirectoryStatsProvider);
      ref.invalidate(customerSearchResultsProvider);
      if (mounted) {
        ToastService.success(
          nextActive
              ? '${customer.name} activated'
              : '${customer.name} deactivated',
        );
      }
    } catch (e) {
      if (mounted) {
        ToastService.error('Could not update status: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final customerAsync = ref.watch(customerDetailProvider(widget.customerId));

    return customerAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('Customer')),
        body: Center(child: Text('Error: $err')),
      ),
      data: (customer) {
        if (customer == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Customer')),
            body: const Center(child: Text('Customer not found')),
          );
        }

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    customer.uiId.isNotEmpty
                        ? customer.uiId
                        : 'Customer Profile',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (!customer.isActive) ...[
                  const SizedBox(width: 6),
                  const AppBadge(
                    label: 'Inactive',
                    type: AppBadgeType.error,
                  ),
                ],
              ],
            ),
            actions: [
              IconButton(
                icon: Icon(
                  customer.isActive
                      ? Icons.person_off_outlined
                      : Icons.person_add_alt_1_outlined,
                  color: customer.isActive
                      ? AppColors.warning
                      : AppColors.success,
                ),
                tooltip: customer.isActive
                    ? 'Deactivate Customer'
                    : 'Activate Customer',
                onPressed: () => _confirmToggleActive(customer),
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'Edit Customer',
                onPressed: () => context.push('/customers/${customer.id}/edit'),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, color: AppColors.error),
                tooltip: 'Delete Customer',
                onPressed: () => _confirmDelete(customer),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Outstanding Balance', style: AppTypography.caption),
                        Text(
                          '₹${customer.outstanding.toStringAsFixed(2)}',
                          style: AppTypography.monoBold.copyWith(
                            fontSize: 18,
                            color: customer.hasOutstanding
                                ? AppColors.error
                                : AppColors.success,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: AppButton(
                      text: 'Record Payment',
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      variant: AppButtonVariant.primary,
                      onPressed: customer.hasOutstanding
                          ? () => showModalBottomSheet<bool>(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: Colors.transparent,
                                builder: (_) => CollectPaymentSheet(customer: customer),
                              )
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
          body: Column(
            children: [
              // Profile Header
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: AppColors.primaryLighter,
                          child: Text(
                            customer.initials,
                            style: AppTypography.h3.copyWith(color: AppColors.primary),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      customer.name,
                                      style: AppTypography.h3,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  AppBadge(
                                    label: customer.customerType,
                                    type: AppBadgeType.info,
                                    showDot: false,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                customer.displayContact,
                                style: AppTypography.bodySmall.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              if (customer.gstNumber != null)
                                Text(
                                  'GSTIN: ${customer.gstNumber}',
                                  style: AppTypography.caption.copyWith(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TabBar(
                      controller: _tabController,
                      labelColor: AppColors.primary,
                      unselectedLabelColor: AppColors.textSecondary,
                      indicatorColor: AppColors.primary,
                      tabs: const [
                        Tab(text: 'Overview'),
                        Tab(text: 'Sales'),
                        Tab(text: 'Payment Ledger'),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildOverviewTab(customer),
                    _buildSalesTab(customer),
                    _buildLedgerTab(customer),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildOverviewTab(CustomerModel customer) {
    final defsAsync = ref.watch(customFieldDefinitionsProvider);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Credit & Account Summary
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Text('Credit & Account Summary', style: AppTypography.h4),
                    AppBadge(
                      label: customer.creditInfo.enabled ? 'Credit Enabled' : 'Cash Only',
                      type: customer.creditInfo.enabled
                          ? AppBadgeType.success
                          : AppBadgeType.neutral,
                      showDot: false,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  _metricBox('Total Spent', '₹${customer.totalSpent.toStringAsFixed(2)}'),
                  _metricBox(
                    'Credit Limit',
                    customer.creditInfo.enabled
                        ? '₹${customer.creditInfo.limit.toStringAsFixed(0)}'
                        : '—',
                  ),
                  _metricBox(
                    'Available Credit',
                    customer.creditInfo.enabled
                        ? '₹${customer.availableCredit.toStringAsFixed(0)}'
                        : '—',
                    valueColor: AppColors.success,
                  ),
                ],
              ),
              if (customer.creditInfo.enabled) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Payment Terms: ${customer.creditInfo.terms.replaceAll('_', ' ')}',
                  style: AppTypography.caption,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Contact & Business Info
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Contact & Business Identity', style: AppTypography.h4),
              const SizedBox(height: AppSpacing.sm),
              _infoRow('Full Name', customer.name),
              _infoRow('Customer ID', customer.uiId),
              _infoRow('Mobile Number', customer.phone ?? '—'),
              _infoRow('Email Address', customer.email ?? '—'),
              if (customer.company != null) _infoRow('Company', customer.company!),
              _infoRow('GST Number', customer.gstNumber ?? '—'),
              if (customer.createdAt != null)
                _infoRow(
                  'Registered On',
                  DateFormat('dd MMM yyyy').format(customer.createdAt!),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Address Card
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Registered Address', style: AppTypography.h4),
              const SizedBox(height: AppSpacing.sm),
              _infoRow(
                'Address',
                customer.address.fullAddress.isNotEmpty
                    ? customer.address.fullAddress
                    : 'No address provided',
              ),
              _infoRow('City', customer.address.city.isNotEmpty ? customer.address.city : '—'),
              _infoRow('State', customer.address.state.isNotEmpty ? customer.address.state : '—'),
              _infoRow(
                'Zip Code',
                customer.address.zipcode.isNotEmpty ? customer.address.zipcode : '—',
              ),
              _infoRow('Country', customer.address.country),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Custom Fields Card
        defsAsync.when(
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
          data: (defs) {
            if (defs.isEmpty) return const SizedBox.shrink();
            return AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Additional Information', style: AppTypography.h4),
                  const SizedBox(height: AppSpacing.sm),
                  ...defs.map((def) {
                    final match = customer.customFields.where((v) => v.fieldId == def.id);
                    final val = match.isNotEmpty ? match.first.value : '';
                    final display = def.type == CustomFieldType.boolean
                        ? (val.toLowerCase() == 'true' ? 'Yes' : 'No')
                        : (val.isNotEmpty ? val : 'Tap to set');

                    return InkWell(
                      onTap: () => _editCustomFieldValue(customer, def, val),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                def.labelName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.bodySmall,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      display,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.bodyMedium.copyWith(
                                        color: val.isNotEmpty
                                            ? AppColors.textPrimary
                                            : AppColors.textMuted,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const Icon(Icons.edit_outlined, size: 14, color: AppColors.textMuted),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            );
          },
        ),

        if (customer.notes != null || customer.creditInfo.notes != null) ...[
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Internal Notes', style: AppTypography.h4),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  customer.notes ?? customer.creditInfo.notes ?? '',
                  style: AppTypography.bodySmall.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSalesTab(CustomerModel customer) {
    final ordersAsync = ref.watch(customerOrdersProvider(customer.id));

    return ordersAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error loading sales: $err')),
      data: (orders) {
        if (orders.isEmpty) {
          return const AppEmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'No sales recorded yet',
            description: 'Invoices and Billing receipts for this customer will appear here.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: orders.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
          itemBuilder: (context, idx) {
            final sale = orders[idx];
            return AppCard(
              onTap: () => context.push('/sales/${sale.id}'),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sale.uiId,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.monoBold.copyWith(color: AppColors.primary),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          DateFormat('dd MMM yyyy · hh:mm a').format(sale.date),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${sale.items.length} items · ${sale.paymentInfos.keys.join(', ')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '₹${sale.calculationInfos.payable.toStringAsFixed(2)}',
                        style: AppTypography.monoBold,
                      ),
                      const SizedBox(height: 4),
                      StatusBadge(
                        label: sale.status,
                        style: sale.status.toUpperCase() == 'REFUNDED' ||
                                sale.status.toUpperCase().contains('RETURN')
                            ? MetaLabelColors.salesReturned
                            : sale.status.toUpperCase() == 'PENDING'
                                ? PaymentStatusColors.pending
                                : PurchaseStatusColors.completed,
                        compact: true,
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLedgerTab(CustomerModel customer) {
    final ordersAsync = ref.watch(customerOrdersProvider(customer.id));
    final ledgerAsync = ref.watch(customerLedgerProvider(customer.id));

    return ledgerAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error loading ledger: $err')),
      data: (history) {
        final orders = ordersAsync.valueOrNull ?? const [];
        final orderUiIdById = {
          for (final o in orders)
            if (o.id.isNotEmpty && o.uiId.isNotEmpty) o.id: o.uiId,
        };
        final computedMap = CustomerOutstandingCalculator.computeLedgerRows(
          customerOrders: orders,
          clearingHistory: history,
        );

        final filtered = history.where((h) {
          if (_ledgerSearch.trim().isEmpty) return true;
          final q = _ledgerSearch.trim().toLowerCase();
          return (h.invoiceNo?.toLowerCase().contains(q) ?? false) ||
              h.notes.toLowerCase().contains(q) ||
              h.paymentMethod.toLowerCase().contains(q);
        }).toList();

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: AppSearchBar(
                      hint: 'Search invoice, mode, notes...',
                      onChanged: (v) => setState(() => _ledgerSearch = v),
                      onClear: () => setState(() => _ledgerSearch = ''),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppBadge(
                    label: '${filtered.length}',
                    type: AppBadgeType.neutral,
                    showDot: false,
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? const AppEmptyState(
                      icon: Icons.account_balance_outlined,
                      title: 'No ledger entries',
                      description: 'Credit bills, refunds, and collected payments appear here.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (context, idx) {
                        final entry = filtered[idx];
                        final row = computedMap[entry.id];
                        final displayAmount = row?.displayAmount ?? entry.clearedAmount ?? 0.0;
                        final invOutstanding =
                            row?.invoiceOutstanding ?? entry.outstandingAfter;
                        final isCreditOrRefund = entry.isRefund ||
                            entry.paymentMethod.toUpperCase().contains('CREDIT');

                        return AppCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      entry.invoiceNo ??
                                          (entry.entityId != null
                                              ? orderUiIdById[entry.entityId!]
                                              : null) ??
                                          entry.entityId ??
                                          '—',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.monoBold.copyWith(
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  StatusBadge(
                                    label: entry.paymentMethod.replaceAll('_', ' '),
                                    style: entry.isRefund
                                        ? MetaLabelColors.salesReturned
                                        : (isCreditOrRefund
                                            ? PaymentStatusColors.pending
                                            : PaymentStatusColors.paid),
                                    compact: true,
                                    showDot: false,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      DateFormat('dd MMM yyyy · hh:mm a')
                                          .format(entry.createdAt),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.caption,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Amount: ₹${displayAmount.toStringAsFixed(2)}',
                                    style: AppTypography.monoBold.copyWith(
                                      color: entry.isRefund
                                          ? AppColors.error
                                          : AppColors.success,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      entry.notes,
                                      style: AppTypography.caption,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Due: ₹${invOutstanding.toStringAsFixed(2)}',
                                    style: AppTypography.caption.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _metricBox(String label, String value, {Color? valueColor}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.caption,
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTypography.monoBold.copyWith(
              fontSize: 14,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: AppTypography.caption),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
