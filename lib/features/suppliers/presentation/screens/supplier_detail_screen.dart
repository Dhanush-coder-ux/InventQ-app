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
import '../../../../core/widgets/app_text_field.dart';
import '../../../customers/data/models/custom_field.dart';
import '../../../purchases/data/providers/purchase_providers.dart';
import '../../../purchases/data/providers/purchase_sync_helper.dart';
import '../../data/models/supplier_ledger_model.dart';
import '../../data/models/supplier_model.dart';
import '../../data/providers/supplier_providers.dart';
import '../../data/repositories/supplier_repository.dart';
import '../widgets/supplier_record_payment_sheet.dart';

class SupplierDetailScreen extends ConsumerWidget {
  final String supplierId;

  const SupplierDetailScreen({super.key, required this.supplierId});

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supAsync = ref.watch(supplierDetailProvider(supplierId));

    return supAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (err, _) => Scaffold(appBar: AppBar(), body: Center(child: Text('Error: $err'))),
      data: (supplier) {
        if (supplier == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const AppEmptyState(
              icon: Icons.local_shipping_outlined,
              title: 'Supplier not found',
              description: 'This supplier may have been removed.',
            ),
          );
        }

        return DefaultTabController(
          length: 3,
          child: Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(
              title: Text(supplier.name),
              actions: [
                IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: 'Edit Supplier',
                  onPressed: () => context.push('/suppliers/${supplier.id}/edit'),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'toggle_active') {
                      _confirmToggleActive(context, ref, supplier);
                    } else if (value == 'delete') {
                      _confirmDelete(context, ref, supplier);
                    } else if (value == 'adjust') {
                      _openAdjustBalanceSheet(context, ref, supplier);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'toggle_active',
                      child: Text(
                        supplier.isActive
                            ? 'Deactivate Supplier'
                            : 'Activate Supplier',
                        style: TextStyle(
                          color: supplier.isActive
                              ? AppColors.warning
                              : AppColors.success,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'adjust',
                      child: Text('Adjust Outstanding Balance'),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text(
                        'Delete Supplier',
                        style: TextStyle(color: AppColors.error),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            body: Column(
              children: [
                // Profile Header Summary
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: AppColors.primaryLighter,
                            child: Text(
                              supplier.initials,
                              style: AppTypography.button.copyWith(color: AppColors.primary),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    AppBadge(label: supplier.type.label, type: AppBadgeType.info, showDot: false),
                                    if (!supplier.isActive)
                                      const AppBadge(
                                        label: 'Inactive',
                                        type: AppBadgeType.error,
                                      ),
                                    if (supplier.uiId.isNotEmpty)
                                      Text(supplier.uiId, style: AppTypography.caption),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(supplier.phone, style: AppTypography.bodySmall),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text('Payable Due', style: AppTypography.caption),
                              Text(
                                _inr.format(supplier.outstanding),
                                style: AppTypography.monoBold.copyWith(
                                  fontSize: 16,
                                  color: supplier.hasOutstanding ? AppColors.error : AppColors.success,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: supplier.isActive
                                  ? () => context.push(
                                      '/purchases/add?supplierId=${supplier.id}',
                                    )
                                  : null,
                              icon: const Icon(Icons.add_shopping_cart_rounded, size: 16),
                              label: Text(
                                supplier.isActive ? 'Add Purchase' : 'Inactive',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                              onPressed: supplier.hasOutstanding
                                  ? () => SupplierRecordPaymentSheet.show(
                                        context,
                                        supplierId: supplier.id,
                                        supplierName: supplier.name,
                                      )
                                  : () => _openAdjustBalanceSheet(context, ref, supplier),
                              icon: Icon(
                                supplier.hasOutstanding
                                    ? Icons.payments_outlined
                                    : Icons.tune_rounded,
                                size: 16,
                              ),
                              label: Text(supplier.hasOutstanding ? 'Record Payment' : 'Adjust Due'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Material(
                  color: Colors.white,
                  child: TabBar(
                    labelColor: AppColors.primary,
                    unselectedLabelColor: AppColors.textSecondary,
                    indicatorColor: AppColors.primary,
                    tabs: [
                      Tab(text: 'General Info'),
                      Tab(text: 'Purchases'),
                      Tab(text: 'Payment Ledger'),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _GeneralInfoTab(supplier: supplier),
                      _SupplierPurchasesTab(supplier: supplier),
                      _SupplierLedgerTab(supplier: supplier),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openAdjustBalanceSheet(BuildContext context, WidgetRef ref, SupplierModel supplier) {
    String mode = 'INCREMENT';
    final amountCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    String? errorMsg;

    AppBottomSheet.show(
      context: context,
      title: 'Update Outstanding Balance',
      child: StatefulBuilder(
        builder: (ctx, setModalState) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Current Payable: ${_inr.format(supplier.outstanding)}',
                  style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    ('INCREMENT', 'Add (+)'),
                    ('DECREMENT', 'Subtract (-)'),
                    ('DIRECT', 'Set Direct'),
                  ].map((item) {
                    return ChoiceChip(
                      label: Text(item.$2),
                      selected: mode == item.$1,
                      onSelected: (_) => setModalState(() => mode = item.$1),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: 'Amount (₹)',
                  hint: '0.00',
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  errorText: errorMsg,
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: 'Reason / Notes *',
                  hint: 'e.g. Opening payable adjustment',
                  controller: reasonCtrl,
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                    AppButton(
                      text: 'Apply Adjustment',
                      isFullWidth: true,
                      onPressed: () async {
                        final amt = double.tryParse(amountCtrl.text.trim()) ?? -1;
                        final notes = reasonCtrl.text.trim();
                        if (amt < 0 || (mode != 'DIRECT' && amt <= 0)) {
                          setModalState(() => errorMsg = 'Enter a valid amount');
                          return;
                        }
                        if (notes.isEmpty) {
                          setModalState(() => errorMsg = 'Reason / notes is required');
                          return;
                        }
                        await ref.read(supplierRepositoryProvider).updateOutstanding(
                              supplierId: supplier.id,
                              mode: mode,
                              amount: amt,
                              notes: notes,
                            );
                        invalidatePurchaseAndSupplierProviders(ref, supplierId: supplier.id);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ).whenComplete(() {
      amountCtrl.dispose();
      reasonCtrl.dispose();
    });
  }

  Future<void> _confirmToggleActive(
    BuildContext context,
    WidgetRef ref,
    SupplierModel supplier,
  ) async {
    final nextActive = !supplier.isActive;
    final action = nextActive ? 'Activate' : 'Deactivate';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$action Supplier?'),
        content: Text(
          nextActive
              ? 'Allow "${supplier.name}" to be selected again for purchases and POs?'
              : 'Deactivating "${supplier.name}" hides it from purchase and PO supplier pickers.',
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
          .read(supplierRepositoryProvider)
          .setSupplierActive(supplier.id, nextActive);
      invalidatePurchaseAndSupplierProviders(ref, supplierId: supplier.id);
      if (context.mounted) {
        ToastService.success(
          nextActive
              ? '${supplier.name} activated'
              : '${supplier.name} deactivated',
        );
      }
    } catch (e) {
      if (context.mounted) {
        ToastService.error('Could not update status: $e');
      }
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, SupplierModel supplier) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Supplier'),
        content: Text('Delete "${supplier.name}"? Suppliers with outstanding payables cannot be deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await ref.read(supplierRepositoryProvider).deleteSupplier(supplier.id);
      invalidatePurchaseAndSupplierProviders(ref, supplierId: supplier.id);
      if (context.mounted) context.pop();
    } catch (e) {
      if (context.mounted) {
        ToastService.info('$e');
      }
    }
  }
}

class _GeneralInfoTab extends ConsumerWidget {
  final SupplierModel supplier;

  const _GeneralInfoTab({required this.supplier});

  Future<void> _editField(
    BuildContext context,
    WidgetRef ref,
    String fieldId,
    String label,
    String currentVal, {
    CustomFieldType type = CustomFieldType.text,
  }) async {
    final ctrl = TextEditingController(text: currentVal);
    var boolVal = currentVal.toLowerCase() == 'true';
    try {
      final result = await showDialog<String>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => AlertDialog(
            title: Text('Edit $label'),
            content: type == CustomFieldType.boolean
                ? SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(label),
                    value: boolVal,
                    onChanged: (v) => setModalState(() => boolVal = v),
                  )
                : TextField(
                    controller: ctrl,
                    keyboardType: type == CustomFieldType.number
                        ? const TextInputType.numberWithOptions(decimal: true)
                        : TextInputType.text,
                    decoration: InputDecoration(
                      labelText: label,
                      border: const OutlineInputBorder(),
                    ),
                  ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(
                  ctx,
                  type == CustomFieldType.boolean
                      ? (boolVal ? 'true' : 'false')
                      : ctrl.text.trim(),
                ),
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );
      if (result == null || !context.mounted) return;
      final existing = supplier.customFields;
      final updated = <CustomFieldValue>[
        for (final v in existing)
          if (v.fieldId != fieldId) v,
        CustomFieldValue(fieldId: fieldId, label: label, value: result),
      ];
      await ref
          .read(supplierRepositoryProvider)
          .upsertCustomFieldValues(supplier.id, updated);
      invalidatePurchaseAndSupplierProviders(ref, supplierId: supplier.id);
    } finally {
      ctrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final defs =
        ref.watch(supplierCustomFieldDefinitionsProvider).valueOrNull ?? const [];
    final valueById = {for (final cf in supplier.customFields) cf.fieldId: cf};

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Contact & Tax Details', style: AppTypography.h4),
              const SizedBox(height: 10),
              _infoRow('Phone', supplier.phone),
              _infoRow('Email', supplier.email ?? '—'),
              _infoRow('GSTIN', supplier.gstNumber ?? '—'),
              _infoRow('Supplier Type', supplier.type.label),
              _infoRow(
                'Address',
                supplier.address.formatted.isEmpty ? '—' : supplier.address.formatted,
              ),
              if (supplier.internalNotes != null) _infoRow('Notes', supplier.internalNotes!),
            ],
          ),
        ),
        if (supplier.contactPerson != null) ...[
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Point of Contact', style: AppTypography.h4),
                const SizedBox(height: 10),
                _infoRow('Name', supplier.contactPerson!.name),
                if (supplier.contactPerson!.designation != null)
                  _infoRow('Designation', supplier.contactPerson!.designation!),
                if (supplier.contactPerson!.mobileNumber != null)
                  _infoRow('Mobile', supplier.contactPerson!.mobileNumber!),
                if (supplier.contactPerson!.email != null)
                  _infoRow('Email', supplier.contactPerson!.email!),
              ],
            ),
          ),
        ],
        if (defs.isNotEmpty || supplier.customFields.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Custom Fields', style: AppTypography.h4),
                const SizedBox(height: 10),
                if (defs.isNotEmpty)
                  ...defs.map((def) {
                    final existingVal = valueById[def.id]?.value ?? '';
                    final display = existingVal.isEmpty
                        ? '—'
                        : (existingVal == 'true'
                            ? 'Yes'
                            : (existingVal == 'false' ? 'No' : existingVal));
                    return Row(
                      children: [
                        SizedBox(
                          width: 112,
                          child: Text(def.labelName, style: AppTypography.caption),
                        ),
                        Expanded(
                          child: Text(display, style: AppTypography.bodyMedium),
                        ),
                        IconButton(
                          tooltip: 'Edit ${def.labelName}',
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          onPressed: () => _editField(
                            context,
                            ref,
                            def.id,
                            def.labelName,
                            existingVal,
                            type: def.type,
                          ),
                        ),
                      ],
                    );
                  })
                else
                  ...supplier.customFields.map(
                    (cf) => Row(
                      children: [
                        SizedBox(
                          width: 112,
                          child: Text(
                            cf.label ?? cf.fieldId,
                            style: AppTypography.caption,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            cf.value == 'true'
                                ? 'Yes'
                                : (cf.value == 'false' ? 'No' : cf.value),
                            style: AppTypography.bodyMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Edit ${cf.label ?? cf.fieldId}',
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          onPressed: () => _editField(
                            context,
                            ref,
                            cf.fieldId,
                            cf.label ?? cf.fieldId,
                            cf.value,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 112, child: Text(label, style: AppTypography.caption)),
          Expanded(
            child: Text(value, style: AppTypography.bodyMedium),
          ),
        ],
      ),
    );
  }
}

class _SupplierPurchasesTab extends ConsumerWidget {
  final SupplierModel supplier;

  const _SupplierPurchasesTab({required this.supplier});

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncList = ref.watch(purchasesBySupplierProvider(supplier.id));

    return asyncList.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (list) {
        if (list.isEmpty) {
          return const AppEmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'No purchases yet',
            description: 'Purchases and POs linked to this supplier will appear here.',
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
          itemBuilder: (_, i) {
            final po = list[i];
            final due = po.effectiveOutstanding;
            return AppCard(
              onTap: () => context.push('/purchases/${po.id}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          po.invoiceNo.isNotEmpty ? '${po.uiId} · ${po.invoiceNo}' : po.uiId,
                          style: AppTypography.monoBold,
                        ),
                      ),
                      StatusBadge.purchase(po.status.label, compact: true),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${DateFormat('dd MMM yyyy').format(po.purchaseDate)} · ${po.type.label}',
                    style: AppTypography.caption,
                  ),
                  const Divider(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Net Total', style: AppTypography.caption),
                          Text(_inr.format(po.effectiveNetTotal), style: AppTypography.monoBold),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('Outstanding', style: AppTypography.caption),
                          Text(
                            _inr.format(due),
                            style: AppTypography.monoBold.copyWith(
                              color: due > 0.009 ? AppColors.error : AppColors.success,
                            ),
                          ),
                        ],
                      ),
                      if (due > 0.009)
                        TextButton(
                          onPressed: () => SupplierRecordPaymentSheet.show(
                            context,
                            supplierId: supplier.id,
                            supplierName: supplier.name,
                            initialPurchaseId: po.id,
                          ),
                          child: const Text('Pay'),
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
}

class _SupplierLedgerTab extends ConsumerWidget {
  final SupplierModel supplier;

  const _SupplierLedgerTab({required this.supplier});

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncLedger = ref.watch(supplierLedgerProvider(supplier.id));
    final purchases =
        ref.watch(purchasesBySupplierProvider(supplier.id)).valueOrNull ?? const [];
    final purchaseLabelById = <String, String>{
      for (final p in purchases)
        p.id: p.invoiceNo.isNotEmpty ? '${p.uiId} · ${p.invoiceNo}' : p.uiId,
    };

    return asyncLedger.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (entries) {
        if (entries.isEmpty) {
          return const AppEmptyState(
            icon: Icons.menu_book_outlined,
            title: 'No ledger entries',
            description:
                'Purchases, payments, returns, and balance adjustments appear here chronologically.',
          );
        }

        final totalPaid = entries
            .where((e) => e.type == SupplierLedgerEntryType.payment)
            .fold<double>(0.0, (s, e) => s + e.amount);
        final totalReturns = entries
            .where(
              (e) =>
                  e.type == SupplierLedgerEntryType.purchaseReturnAdjusted ||
                  e.type == SupplierLedgerEntryType.purchaseReturnRefund,
            )
            .fold<double>(0.0, (s, e) => s + e.amount);
        final totalPurchased = entries
            .where(
              (e) =>
                  e.type == SupplierLedgerEntryType.purchase ||
                  e.type == SupplierLedgerEntryType.poReceipt,
            )
            .fold<double>(0.0, (s, e) => s + e.amount);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Summary Strip
            Container(
              margin: const EdgeInsets.only(bottom: AppSpacing.md),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                border: Border.all(color: AppColors.borderLight),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ENTRIES',
                          style: AppTypography.caption.copyWith(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          '${entries.length}',
                          style: AppTypography.monoBold.copyWith(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          'TOTAL PAID',
                          style: AppTypography.caption.copyWith(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.success,
                          ),
                        ),
                        Text(
                          _inr.format(totalPaid),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.monoBold.copyWith(
                            fontSize: 12,
                            color: AppColors.success,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          totalReturns > 0 ? 'RETURNS' : 'BILLED',
                          style: AppTypography.caption.copyWith(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: totalReturns > 0
                                ? AppColors.warning
                                : AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          _inr.format(
                            totalReturns > 0 ? totalReturns : totalPurchased,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.monoBold.copyWith(
                            fontSize: 12,
                            color: totalReturns > 0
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

            // Chronological Entries
            ...List.generate(entries.length, (i) {
              final entry = entries[i];
              final badgeType = _badgeForEntry(entry);
              final sign = entry.type.isCreditToPayable
                  ? '+'
                  : (entry.type == SupplierLedgerEntryType.balanceDirectSet
                        ? '='
                        : '−');
              final amtColor = entry.type.isCreditToPayable
                  ? AppColors.error
                  : AppColors.success;
              final linkedPurchaseLabel =
                  (entry.purchaseId != null &&
                      purchaseLabelById.containsKey(entry.purchaseId))
                  ? purchaseLabelById[entry.purchaseId]!
                  : null;
              final resolvedRef =
                  (linkedPurchaseLabel != null &&
                      entry.referenceNo.isNotEmpty &&
                      entry.referenceNo != linkedPurchaseLabel &&
                      !linkedPurchaseLabel.contains(entry.referenceNo))
                  ? '${entry.referenceNo} · $linkedPurchaseLabel'
                  : (entry.referenceNo.isNotEmpty
                        ? entry.referenceNo
                        : (linkedPurchaseLabel ?? '—'));
              final canOpenPurchase =
                  entry.purchaseId != null &&
                  entry.purchaseId!.isNotEmpty &&
                  purchaseLabelById.containsKey(entry.purchaseId);

              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: AppCard(
                  onTap: canOpenPurchase
                      ? () => context.push('/purchases/${entry.purchaseId}')
                      : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AppBadge(
                            label: entry.type.badgeLabel,
                            type: badgeType,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              resolvedRef,
                              style: AppTypography.monoBold.copyWith(
                                fontSize: 12,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '$sign${_inr.format(entry.amount)}',
                            style: AppTypography.monoBold.copyWith(
                              color: amtColor,
                            ),
                          ),
                        ],
                      ),
                      if ((entry.paymentMethod != null &&
                              entry.paymentMethod!.isNotEmpty) ||
                          (entry.transactionRef != null &&
                              entry.transactionRef!.isNotEmpty) ||
                          entry.adjustedAmount > 0 ||
                          entry.cashRefundAmount > 0) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (entry.paymentMethod != null &&
                                entry.paymentMethod!.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryLighter,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'Mode: ${entry.paymentMethod!}',
                                  style: AppTypography.captionBold.copyWith(
                                    fontSize: 10,
                                    color: AppColors.primaryDark,
                                  ),
                                ),
                              ),
                            if (entry.transactionRef != null &&
                                entry.transactionRef!.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.background,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: AppColors.borderLight,
                                  ),
                                ),
                                child: Text(
                                  'Ref: ${entry.transactionRef!}',
                                  style: AppTypography.caption.copyWith(
                                    fontFamily: AppTypography.fontMono,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                            if (entry.adjustedAmount > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.warningBg,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'Adjusted: ${_inr.format(entry.adjustedAmount)}',
                                  style: AppTypography.captionBold.copyWith(
                                    fontSize: 10,
                                    color: AppColors.warning,
                                  ),
                                ),
                              ),
                            if (entry.cashRefundAmount > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.successLight,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'Refund: ${_inr.format(entry.cashRefundAmount)}',
                                  style: AppTypography.captionBold.copyWith(
                                    fontSize: 10,
                                    color: AppColors.success,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                      if (entry.notes != null && entry.notes!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(entry.notes!, style: AppTypography.bodySmall),
                      ],
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              DateFormat(
                                'dd MMM yyyy, hh:mm a',
                              ).format(entry.timestamp),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.caption,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Bal: ${_inr.format(entry.runningSupplierBalance)}',
                            style: AppTypography.captionBold,
                          ),
                        ],
                      ),
                      if (entry.runningInvoiceBalance != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Invoice Remaining: ${_inr.format(entry.runningInvoiceBalance)}',
                          style: AppTypography.caption.copyWith(
                            color: entry.runningInvoiceBalance! > 0.009
                                ? AppColors.error
                                : AppColors.success,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  AppBadgeType _badgeForEntry(SupplierLedgerEntry e) {
    switch (e.type) {
      case SupplierLedgerEntryType.purchase:
      case SupplierLedgerEntryType.poReceipt:
        return AppBadgeType.purchase;
      case SupplierLedgerEntryType.payment:
        return AppBadgeType.success;
      case SupplierLedgerEntryType.purchaseReturnAdjusted:
        return AppBadgeType.warning;
      case SupplierLedgerEntryType.purchaseReturnRefund:
        return AppBadgeType.purchaseReturn;
      case SupplierLedgerEntryType.balanceIncrement:
      case SupplierLedgerEntryType.balanceDecrement:
      case SupplierLedgerEntryType.balanceDirectSet:
        return AppBadgeType.stockAdjustment;
    }
  }
}
