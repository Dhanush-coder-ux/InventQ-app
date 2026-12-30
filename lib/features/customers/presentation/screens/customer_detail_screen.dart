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
  ConsumerState<CustomerDetailScreen> createState() =>
      _CustomerDetailScreenState();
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
                  onChanged: (val) =>
                      setDialogState(() => draft = val ? 'true' : 'false'),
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
              backgroundColor: nextActive
                  ? AppColors.primary
                  : AppColors.warning,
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
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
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

        final ordersForBalance =
            ref.watch(customerOrdersProvider(customer.id)).valueOrNull ??
            const [];
        final nonCancelledOrders = ordersForBalance.where(
          (o) => o.status.trim().toUpperCase() != 'CANCELLED',
        );
        final hasOrderRemaining = nonCancelledOrders.any(
          (o) => o.remainingAmount != null,
        );
        final computedOutstanding = hasOrderRemaining
            ? nonCancelledOrders.fold<double>(
                0.0,
                (s, o) => s + (o.remainingAmount ?? 0.0),
              )
            : customer.outstanding;
        final canPay = computedOutstanding > 0.009 || customer.hasOutstanding;
        final inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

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
                  const AppBadge(label: 'Inactive', type: AppBadgeType.error),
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
                        Text(
                          'Outstanding Balance',
                          style: AppTypography.caption,
                        ),
                        Text(
                          inr.format(computedOutstanding),
                          style: AppTypography.monoBold.copyWith(
                            fontSize: 18,
                            color: computedOutstanding > 0.009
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
                      onPressed: canPay
                          ? () => showModalBottomSheet<bool>(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) =>
                                  CollectPaymentSheet(customer: customer),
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
                            style: AppTypography.h3.copyWith(
                              color: AppColors.primary,
                            ),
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
                      label: customer.creditInfo.enabled
                          ? 'Credit Enabled'
                          : 'Cash Only',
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
                  _metricBox(
                    'Total Spent',
                    '₹${customer.totalSpent.toStringAsFixed(2)}',
                  ),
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
              if (customer.company != null)
                _infoRow('Company', customer.company!),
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
              _infoRow(
                'City',
                customer.address.city.isNotEmpty ? customer.address.city : '—',
              ),
              _infoRow(
                'State',
                customer.address.state.isNotEmpty
                    ? customer.address.state
                    : '—',
              ),
              _infoRow(
                'Zip Code',
                customer.address.zipcode.isNotEmpty
                    ? customer.address.zipcode
                    : '—',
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
                    final match = customer.customFields.where(
                      (v) => v.fieldId == def.id,
                    );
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
                                  const Icon(
                                    Icons.edit_outlined,
                                    size: 14,
                                    color: AppColors.textMuted,
                                  ),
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
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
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
    final inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

    return ordersAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error loading sales: $err')),
      data: (orders) {
        if (orders.isEmpty) {
          return const AppEmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'No sales recorded yet',
            description:
                'Invoices and Billing receipts for this customer will appear here.',
          );
        }
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Order History',
                      style: AppTypography.captionBold.copyWith(
                        color: AppColors.textSecondary,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  AppBadge(
                    label:
                        '${orders.length} Order${orders.length == 1 ? '' : 's'}',
                    type: AppBadgeType.neutral,
                    showDot: false,
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                itemCount: orders.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.sm),
                itemBuilder: (context, idx) {
                  final sale = orders[idx];
                  final isInvoice =
                      sale.billingType.toUpperCase() == 'INVOICE' ||
                      (sale.invoiceNo != null && sale.invoiceNo!.isNotEmpty);
                  final isOnline = sale.origin.toUpperCase().contains('ONLINE');
                  final hasReturns =
                      sale.returns.isNotEmpty ||
                      sale.items.any(
                        (it) =>
                            it.returnedQuantity > 0 ||
                            it.status?.toUpperCase() == 'REFUNDED' ||
                            it.status?.toUpperCase() == 'EXCHANGED',
                      ) ||
                      sale.status.toUpperCase().contains('RETURN');
                  final refundedCount = sale.items
                      .where((it) => it.status?.toUpperCase() == 'REFUNDED')
                      .length;
                  final exchangedCount = sale.items
                      .where((it) => it.status?.toUpperCase() == 'EXCHANGED')
                      .length;
                  final hasDiscount =
                      sale.calculationInfos.totalDiscountGiven > 0 ||
                      sale.items.any((it) => it.discountAmount > 0);
                  final statusUpper = sale.status.toUpperCase();
                  final statusStyle =
                      statusUpper == 'REFUNDED' ||
                          statusUpper.contains('RETURN') ||
                          statusUpper == 'CANCELLED'
                      ? MetaLabelColors.salesReturned
                      : statusUpper == 'PENDING'
                      ? PaymentStatusColors.pending
                      : PurchaseStatusColors.completed;

                  final totalQty = sale.totalUnits;
                  final qtyText =
                      (totalQty - totalQty.roundToDouble()).abs() < 0.001
                      ? totalQty.round().toString()
                      : totalQty.toStringAsFixed(2);

                  return AppCard(
                    padding: EdgeInsets.zero,
                    onTap: () => context.push('/sales/${sale.id}'),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(
                            color: hasReturns
                                ? AppColors.error
                                : AppColors.primary,
                            width: 3.5,
                          ),
                        ),
                      ),
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Top row: Order ID / Date vs Amount / Status
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          sale.uiId,
                                          style: AppTypography.monoBold
                                              .copyWith(
                                                color: AppColors.primary,
                                                fontSize: 13.5,
                                              ),
                                        ),
                                        if (isInvoice)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF3E8FF),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                              border: Border.all(
                                                color: const Color(0xFFD8B4FE),
                                              ),
                                            ),
                                            child: const Text(
                                              'Invoice',
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w700,
                                                color: Color(0xFF7E22CE),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      DateFormat(
                                        'dd MMM yyyy · hh:mm a',
                                      ).format(sale.date),
                                      style: AppTypography.caption.copyWith(
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    inr.format(sale.calculationInfos.payable),
                                    style: AppTypography.monoBold.copyWith(
                                      fontSize: 14.5,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  StatusBadge(
                                    label: sale.status,
                                    style: statusStyle,
                                    compact: true,
                                  ),
                                ],
                              ),
                            ],
                          ),
                          // Tags row: Returned, Exchanged, Discounted
                          if (hasReturns ||
                              refundedCount > 0 ||
                              exchangedCount > 0 ||
                              hasDiscount) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                if (hasReturns)
                                  const StatusBadge(
                                    label: 'Returned',
                                    style: MetaLabelColors.salesReturned,
                                    compact: true,
                                    showDot: false,
                                  ),
                                if (refundedCount > 0)
                                  StatusBadge(
                                    label: '$refundedCount Refunded',
                                    style: PaymentStatusColors.pending,
                                    compact: true,
                                    showDot: false,
                                  ),
                                if (exchangedCount > 0)
                                  StatusBadge(
                                    label: '$exchangedCount Exchanged',
                                    style: MetaLabelColors.salesReturned,
                                    compact: true,
                                    showDot: false,
                                  ),
                                if (hasDiscount)
                                  const AppBadge(
                                    label: 'Discounted',
                                    type: AppBadgeType.success,
                                    showDot: false,
                                  ),
                              ],
                            ),
                          ],
                          const Divider(height: 16),
                          // Footer row: Origin, Payment Modes, Item count / Qty
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              AppBadge(
                                label: isOnline ? 'Online' : 'Offline',
                                type: isOnline
                                    ? AppBadgeType.info
                                    : AppBadgeType.neutral,
                                showDot: false,
                              ),
                              ...sale.paymentInfos.keys.map(
                                (mode) => AppBadge(
                                  label: mode.replaceAll('_', ' '),
                                  type: mode.toUpperCase().contains('CREDIT')
                                      ? AppBadgeType.warning
                                      : AppBadgeType.success,
                                  showDot: false,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Text(
                                  '${sale.items.length} ${sale.items.length == 1 ? 'item' : 'items'} · $qtyText qty',
                                  style: AppTypography.captionBold.copyWith(
                                    fontSize: 10.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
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

        final inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
        final seenIds = <String>{};
        final deduped =
            history.where((h) => h.id.isEmpty || seenIds.add(h.id)).toList()
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        final filtered = deduped.where((h) {
          if (_ledgerSearch.trim().isEmpty) return true;
          final q = _ledgerSearch.trim().toLowerCase();
          final resolvedRef =
              (h.invoiceNo ??
                      (h.entityId != null
                          ? orderUiIdById[h.entityId!]
                          : null) ??
                      '')
                  .toLowerCase();
          final rowAmt =
              (computedMap[h.id]?.displayAmount ?? h.clearedAmount ?? 0.0)
                  .toString();
          final methods =
              '${h.paymentInfos.map((p) => p.method.toLowerCase()).join(' ')} ${h.paymentMethod.toLowerCase()}';
          final amounts =
              '${h.paymentInfos.map((p) => p.amount.toString()).join(' ')} ${h.clearedAmount ?? h.paidAmount ?? 0.0} $rowAmt';
          return resolvedRef.contains(q) ||
              h.notes.toLowerCase().contains(q) ||
              methods.contains(q) ||
              amounts.contains(q);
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
                      description:
                          'Credit bills, refunds, and collected payments appear here.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (context, idx) {
                        final entry = filtered[idx];
                        final row = computedMap[entry.id];
                        final displayAmount =
                            row?.displayAmount ?? entry.clearedAmount ?? 0.0;
                        final invOutstanding =
                            row?.invoiceOutstanding ?? entry.outstandingAfter;

                        // Match React Customerdetail.tsx displayNotes normalization
                        var displayNotes = entry.notes.trim().isNotEmpty
                            ? entry.notes.trim()
                            : (entry.isRefund ? 'Customer refund' : '—');
                        displayNotes = displayNotes
                            .replaceAll(
                              RegExp(
                                r'\s*\((?:Return|Exchange):\s*[^)]+\)',
                                caseSensitive: false,
                              ),
                              '',
                            )
                            .replaceAllMapped(RegExp(r'([0-9]+\.[0-9]+)'), (m) {
                              final parsed = double.tryParse(m.group(1)!);
                              return parsed == null
                                  ? m.group(1)!
                                  : parsed.toStringAsFixed(2);
                            });

                        // Match React payment method inference & label cleanup
                        var methodStr = entry.paymentInfos.isNotEmpty
                            ? entry.paymentInfos.map((p) => p.method).join(', ')
                            : entry.paymentMethod;
                        final lowerNotes = displayNotes.toLowerCase();
                        if (methodStr.trim().isEmpty ||
                            methodStr.trim().toUpperCase() == 'CASH') {
                          if (lowerNotes.contains('(on credit)') ||
                              lowerNotes.contains('on credit') ||
                              lowerNotes.contains('on_credit')) {
                            methodStr = 'ON_CREDIT';
                          } else if (methodStr.trim().isEmpty) {
                            methodStr = 'CASH';
                          }
                        }
                        final methodLabel = methodStr
                            .replaceAll(
                              RegExp(r'_REFUND$', caseSensitive: false),
                              '',
                            )
                            .replaceAll(
                              RegExp(r'REFUND', caseSensitive: false),
                              '',
                            )
                            .replaceAll('_', ' ')
                            .trim();
                        final finalMethodLabel = methodLabel.isEmpty
                            ? 'CASH'
                            : methodLabel;
                        final isCreditOrRefund =
                            entry.isRefund ||
                            methodStr.toUpperCase().contains('ON_CREDIT') ||
                            methodStr.toUpperCase().contains('CREDIT');

                        return AppCard(
                          padding: EdgeInsets.zero,
                          onTap:
                              (entry.entityId != null &&
                                  orderUiIdById.containsKey(entry.entityId!))
                              ? () => context.push('/sales/${entry.entityId!}')
                              : null,
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border(
                                left: BorderSide(
                                  color: entry.isRefund
                                      ? AppColors.error
                                      : (isCreditOrRefund
                                            ? AppColors.warning
                                            : AppColors.success),
                                  width: 3.5,
                                ),
                              ),
                            ),
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Header: Ref / Invoice No + Payment Mode Badge
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            (entry.entityId != null
                                                    ? orderUiIdById[entry
                                                          .entityId!]
                                                    : null) ??
                                                entry.invoiceNo ??
                                                entry.entityName ??
                                                'Payment Entry',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTypography.monoBold
                                                .copyWith(
                                                  color: AppColors.primary,
                                                  fontSize: 13.5,
                                                ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            DateFormat(
                                              'dd MMM yyyy · hh:mm a',
                                            ).format(entry.createdAt),
                                            style: AppTypography.caption
                                                .copyWith(
                                                  color: AppColors.textMuted,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    StatusBadge(
                                      label: finalMethodLabel,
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
                                const SizedBox(height: 10),
                                // Structured 2-column metrics: Amount | Invoice Outstanding
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceSubtle,
                                    borderRadius: BorderRadius.circular(
                                      AppRadii.sm,
                                    ),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'AMOUNT',
                                              style: AppTypography.caption
                                                  .copyWith(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w700,
                                                    color: AppColors.textMuted,
                                                    letterSpacing: 0.4,
                                                  ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              inr.format(displayAmount),
                                              style: AppTypography.monoBold
                                                  .copyWith(
                                                    fontSize: 14,
                                                    color: entry.isRefund
                                                        ? AppColors.error
                                                        : AppColors.success,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        width: 1,
                                        height: 28,
                                        color: AppColors.border,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              'INVOICE OUTSTANDING',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.caption
                                                  .copyWith(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w700,
                                                    color: AppColors.textMuted,
                                                    letterSpacing: 0.4,
                                                  ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              inr.format(invOutstanding),
                                              style: AppTypography.monoBold
                                                  .copyWith(
                                                    fontSize: 14,
                                                    color:
                                                        invOutstanding > 0.009
                                                        ? AppColors.warning
                                                        : AppColors.textPrimary,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                // Notes
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Notes: ',
                                      style: AppTypography.captionBold.copyWith(
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        displayNotes,
                                        style: AppTypography.caption.copyWith(
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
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
              style: AppTypography.bodySmall.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
