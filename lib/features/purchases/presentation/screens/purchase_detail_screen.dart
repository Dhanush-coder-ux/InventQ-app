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
import '../../../../core/widgets/gst_price_split.dart';
import '../../../suppliers/presentation/widgets/supplier_record_payment_sheet.dart';
import '../../data/models/purchase_model.dart';
import '../../data/providers/purchase_providers.dart';
import '../../data/providers/purchase_sync_helper.dart';
import '../../data/repositories/purchase_repository.dart';
import '../../utils/purchase_calculator.dart';
import '../widgets/purchase_return_sheet.dart';

class PurchaseDetailScreen extends ConsumerWidget {
  final String purchaseId;

  const PurchaseDetailScreen({super.key, required this.purchaseId});

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncPo = ref.watch(purchaseDetailProvider(purchaseId));

    return asyncPo.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: Center(child: Text('Error: $e')),
      ),
      data: (po) {
        if (po == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const AppEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Purchase not found',
              description: 'This purchase record may have been deleted.',
            ),
          );
        }

        final due = po.effectiveOutstanding;
        final isTerminal = po.status == PurchaseStatus.cancelled;
        final isEditedOnce = po.isEditBlockedOnce;
        final hasReturns = po.hasReturns;
        final editDisabled = hasReturns || isEditedOnce;
        final sagaBanner = _buildSagaBanner(po.sagaStatus);

        return DefaultTabController(
          length: 3,
          child: Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(
              title: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      po.poReference ??
                          (po.uiId.isNotEmpty ? po.uiId : po.invoiceNo),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (po.version.isNotEmpty &&
                      po.version.toLowerCase() != 'v1') ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warningBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        po.version.toUpperCase(),
                        style: AppTypography.captionBold.copyWith(
                          color: AppColors.warning,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                if (po.type == PurchaseRecordType.direct && !isTerminal)
                  IconButton(
                    icon: Icon(
                      isEditedOnce
                          ? Icons.lock_outline_rounded
                          : Icons.edit_outlined,
                      color: editDisabled ? AppColors.textMuted : null,
                    ),
                    tooltip: hasReturns
                        ? 'Cannot edit because items have been returned'
                        : isEditedOnce
                        ? 'Purchase can only be edited once'
                        : 'Edit Purchase',
                    onPressed: editDisabled
                        ? null
                        : () => context.push('/purchases/${po.id}/edit'),
                  ),
                PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v == 'cancel') {
                      _confirmCancel(context, ref, po);
                    } else if (v == 'delete') {
                      _confirmDeleteDraft(context, ref, po);
                    }
                  },
                  itemBuilder: (_) => [
                    if (po.status == PurchaseStatus.draft)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text(
                          'Delete Draft',
                          style: TextStyle(color: AppColors.error),
                        ),
                      )
                    else if (po.status != PurchaseStatus.cancelled)
                      const PopupMenuItem(
                        value: 'cancel',
                        child: Text(
                          'Cancel Purchase',
                          style: TextStyle(color: AppColors.error),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            body: Column(
              children: [
                if (sagaBanner != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: sagaBanner,
                  ),
                // Header Summary Card
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusBadge.purchase(po.status.label, compact: true),
                          if (po.status != PurchaseStatus.draft &&
                              po.status != PurchaseStatus.cancelled)
                            PaymentStatusBadge(
                              totalAmount: po.effectiveNetTotal,
                              paidAmount: po.paidAmount,
                              compact: true,
                            ),
                          if (po.hasReturns)
                            StatusBadge.returned(
                              label:
                                  po.totalReturnAmount > 0 &&
                                      po.totalReturnAmount < po.grandTotal
                                  ? 'Partially returned'
                                  : 'Returned',
                              compact: true,
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: () =>
                            context.push('/suppliers/${po.supplierId}'),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.local_shipping_outlined,
                              size: 16,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                po.supplierName,
                                style: AppTypography.h4.copyWith(
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: AppColors.textMuted,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${DateFormat('dd MMM yyyy, hh:mm a').format(po.purchaseDate)}${po.invoiceNo.isNotEmpty ? ' · Inv: ${po.invoiceNo}' : ''}',
                        style: AppTypography.caption,
                      ),
                      const SizedBox(height: 10),
                      // React-matching Paid / Due summary strip
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.successBg,
                                borderRadius: BorderRadius.circular(
                                  AppRadii.sm,
                                ),
                                border: Border.all(
                                  color: AppColors.success.withValues(
                                    alpha: 0.25,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.payments_outlined,
                                    size: 14,
                                    color: AppColors.success,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Paid: ${_inr.format(po.paidAmount)}',
                                      style: AppTypography.captionBold.copyWith(
                                        color: AppColors.success,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: due > 0.009
                                    ? AppColors.warningBg
                                    : AppColors.surfaceSubtle,
                                borderRadius: BorderRadius.circular(
                                  AppRadii.sm,
                                ),
                                border: Border.all(
                                  color:
                                      (due > 0.009
                                              ? AppColors.warning
                                              : AppColors.border)
                                          .withValues(alpha: 0.4),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.error_outline_rounded,
                                    size: 14,
                                    color: due > 0.009
                                        ? AppColors.warning
                                        : AppColors.textMuted,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Due: ${_inr.format(due)}',
                                      style: AppTypography.captionBold.copyWith(
                                        color: due > 0.009
                                            ? AppColors.warning
                                            : AppColors.textSecondary,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (po.canReturn) ...[
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () =>
                                    PurchaseReturnSheet.show(context, po),
                                icon: const Icon(
                                  Icons.assignment_return_outlined,
                                  size: 16,
                                ),
                                label: const Text(
                                  'Return',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            if (due > 0.009) const SizedBox(width: 8),
                          ],
                          if (due > 0.009)
                            Expanded(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                ),
                                onPressed: () =>
                                    SupplierRecordPaymentSheet.show(
                                      context,
                                      supplierId: po.supplierId,
                                      supplierName: po.supplierName,
                                      initialPurchaseId: po.id,
                                    ),
                                icon: const Icon(
                                  Icons.payments_outlined,
                                  size: 16,
                                ),
                                label: const Text(
                                  'Record Pay',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Material(
                  color: Colors.white,
                  child: TabBar(
                    labelColor: AppColors.primary,
                    unselectedLabelColor: AppColors.textSecondary,
                    indicatorColor: AppColors.primary,
                    tabs: [
                      const Tab(text: 'Overview'),
                      const Tab(text: 'Items'),
                      Tab(text: 'Returns (${po.returns.length})'),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _OverviewTab(po: po),
                      _ItemsTab(po: po),
                      _ReturnsTab(po: po),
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

  Widget? _buildSagaBanner(String? rawStatus) {
    final raw = rawStatus?.trim().toUpperCase();
    if (raw == null || raw.isEmpty || raw == 'COMPLETED') return null;
    final isDanger =
        raw == 'RECOVERY_REQUIRED' ||
        raw == 'COMPENSATION_FAILED' ||
        raw == 'COMPENSATED';
    final label = switch (raw) {
      'COMPENSATED' => 'Rolled Back (Compensated)',
      'RECOVERY_REQUIRED' => 'Recovery Required (DLQ)',
      'COMPENSATION_FAILED' => 'Compensation Failed',
      'COMPENSATING' => 'Rolling Back',
      'PENDING' => 'Pending',
      _ => 'Processing',
    };
    final msg = switch (raw) {
      'COMPENSATED' =>
        'Transaction failed and all prior steps were compensated.',
      'RECOVERY_REQUIRED' =>
        'Forward step and compensation failed. Manual DLQ resolution is required.',
      'COMPENSATION_FAILED' =>
        'Rollback compensation failed. Inspect transaction logs before retrying.',
      'COMPENSATING' => 'Transaction failed and is currently compensating.',
      _ => 'Distributed transaction in progress.',
    };
    final fg = isDanger ? AppColors.error : AppColors.info;
    final bg = isDanger ? AppColors.errorBg : AppColors.infoBg;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: fg.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 16, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: AppTypography.caption.copyWith(
                  color: AppColors.textPrimary,
                ),
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: AppTypography.captionBold.copyWith(color: fg),
                  ),
                  TextSpan(text: msg),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmCancel(
    BuildContext context,
    WidgetRef ref,
    PurchaseModel po,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Purchase'),
        content: const Text(
          'Cancel this purchase? Stock quantities and supplier balances will be reversed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel Purchase'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(purchaseRepositoryProvider).cancelPurchase(po.id);
    invalidatePurchaseAndSupplierProviders(
      ref,
      supplierId: po.supplierId,
      purchaseId: po.id,
    );
  }

  Future<void> _confirmDeleteDraft(
    BuildContext context,
    WidgetRef ref,
    PurchaseModel po,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Draft'),
        content: const Text('Permanently delete this draft purchase?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(purchaseRepositoryProvider).deleteDraftPurchase(po.id);
    invalidatePurchaseAndSupplierProviders(
      ref,
      supplierId: po.supplierId,
      purchaseId: po.id,
    );
    if (context.mounted) context.pop();
  }
}

class _OverviewTab extends StatelessWidget {
  final PurchaseModel po;

  const _OverviewTab({required this.po});

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  @override
  Widget build(BuildContext context) {
    final due = po.effectiveOutstanding;
    final paymentMethodLabel = po.paymentMethod == PurchasePaymentMethod.none
        ? (po.paidAmount > 0 ? 'Cash' : '—')
        : po.paymentMethod.label;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Vendor Information (matching React PurchaseDetail.tsx)
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Vendor Information', style: AppTypography.h4),
              const SizedBox(height: 10),
              _row('Vendor Name', po.supplierName),
              if (po.invoiceNo.isNotEmpty)
                _row('Purchase Invoice', po.invoiceNo),
              if (po.uiId.isNotEmpty && po.uiId != po.invoiceNo)
                _row('System ID', po.uiId),
              if (po.notes != null && po.notes!.isNotEmpty)
                _row('Transaction Ref / Notes', po.notes!),
              _row(
                'Date & Time',
                DateFormat('dd MMM yyyy, hh:mm a').format(po.purchaseDate),
              ),
              _row('Status', po.status.label.toUpperCase()),
              if (po.storageLocation != null && po.storageLocation!.isNotEmpty)
                _row('Storage Location', po.storageLocation!),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Purchase Info
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Purchase Info', style: AppTypography.h4),
              const SizedBox(height: 10),
              _row('Invoice No', po.invoiceNo.isNotEmpty ? po.invoiceNo : '—'),
              _row('Total Items', '${po.items.length}'),
              _row('Payment', paymentMethodLabel),
              if (po.storageLocation != null && po.storageLocation!.isNotEmpty)
                _row('Storage Location', po.storageLocation!.toUpperCase()),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Financial Summary
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Financial Summary', style: AppTypography.h4),
              const SizedBox(height: 10),
              _row('Subtotal (Excl. GST)', _inr.format(po.subtotal)),
              _row(
                'Total GST',
                '+${_inr.format(po.totalGst)}',
                valueColor: AppColors.bluePrimary,
              ),
              _row('Grand Total', _inr.format(po.grandTotal), bold: true),
              if (po.totalAdditionalCharges > 0) ...[
                const Divider(height: 18),
                if (po.transportCharge > 0)
                  _row(
                    'Transport Charge',
                    '+${_inr.format(po.transportCharge)}',
                  ),
                if (po.otherCharge > 0)
                  _row('Other Charges', '+${_inr.format(po.otherCharge)}'),
                _row(
                  'Total Additional',
                  '+${_inr.format(po.totalAdditionalCharges)}',
                  bold: true,
                ),
                _row('Charge Allocation', po.chargeAllocationMethod.label),
              ],
              const Divider(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Total Landed Cost',
                          style: AppTypography.bodyMedium.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        AttributeBadge.gst(
                          label: po.isGstRegistered
                              ? 'Excl. GST (ITC)'
                              : 'Incl. GST',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _inr.format(po.totalLandedCost),
                      textAlign: TextAlign.right,
                      style: AppTypography.monoBold.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                po.isGstRegistered
                    ? 'Base inventory cost + additional charges (GST claimed back as Input Tax Credit)'
                    : 'Total inventory cost including GST and additional charges incurred',
                style: AppTypography.caption.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Payment Summary
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Payment Summary',
                      style: AppTypography.h4,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (po.status == PurchaseStatus.draft)
                    StatusBadge.purchase('Draft', compact: true)
                  else if (po.status == PurchaseStatus.cancelled)
                    StatusBadge.purchase('Cancelled', compact: true)
                  else
                    PaymentStatusBadge(
                      totalAmount: po.effectiveNetTotal,
                      paidAmount: po.paidAmount,
                      compact: true,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (po.hasReturns) ...[
                _row('Original Invoice', _inr.format(po.originalGrandTotal)),
                _row(
                  'Returned Amount',
                  '−${_inr.format(po.totalReturnAmount)}',
                  valueColor: AppColors.error,
                ),
                _row(
                  'Net Invoice Total',
                  _inr.format(po.effectiveNetTotal),
                  bold: true,
                ),
                const Divider(height: 16),
              ] else ...[
                _row(
                  'Total Amount',
                  _inr.format(po.effectiveNetTotal),
                  bold: true,
                ),
              ],
              _row(
                'Paid Amount',
                _inr.format(po.paidAmount),
                valueColor: po.paidAmount > 0
                    ? AppColors.success
                    : AppColors.textPrimary,
              ),
              _row('Payment Method', paymentMethodLabel),
              if (po.paymentReferenceNo != null &&
                  po.paymentReferenceNo!.isNotEmpty)
                _row('Reference No.', po.paymentReferenceNo!),
              const Divider(height: 16),
              _row(
                'Outstanding Payable',
                _inr.format(due),
                bold: true,
                valueColor: due > 0.009 ? AppColors.error : AppColors.success,
              ),
              if (due > 0.009 &&
                  po.status != PurchaseStatus.draft &&
                  po.status != PurchaseStatus.cancelled) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => SupplierRecordPaymentSheet.show(
                      context,
                      supplierId: po.supplierId,
                      supplierName: po.supplierName,
                      initialPurchaseId: po.id,
                    ),
                    icon: const Icon(Icons.payments_outlined, size: 16),
                    label: const Text('Record Payment'),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (po.customFields.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Custom Fields', style: AppTypography.h4),
                const SizedBox(height: 10),
                ...po.customFields.map(
                  (cf) => _row(
                    cf.label ?? cf.fieldId,
                    cf.value == 'true'
                        ? 'Yes'
                        : (cf.value == 'false' ? 'No' : cf.value),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (po.notes != null && po.notes!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Notes', style: AppTypography.h4),
                const SizedBox(height: 6),
                Text(po.notes!, style: AppTypography.bodySmall),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _row(
    String label,
    String value, {
    Color? valueColor,
    bool bold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: bold
                  ? AppTypography.bodyMedium.copyWith(
                      fontWeight: FontWeight.w700,
                    )
                  : AppTypography.bodySmall,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTypography.monoBold.copyWith(
                color: valueColor ?? AppColors.textPrimary,
                fontSize: bold ? 14 : 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemsTab extends StatelessWidget {
  final PurchaseModel po;

  const _ItemsTab({required this.po});

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  @override
  Widget build(BuildContext context) {
    final summary = PurchaseCalculator.calculateSummary(
      items: po.items,
      transportCharge: po.transportCharge,
      otherCharge: po.otherCharge,
      allocationMethod: po.chargeAllocationMethod,
      gstMode: po.gstMode,
      isGstRegistered: po.isGstRegistered,
      paidAmount: po.paidAmount,
    );

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: po.items.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (_, i) {
        final item = po.items[i];
        final row = summary.rows[i];
        final allocTotal = item.allocatedCharge > 0
            ? item.allocatedCharge
            : row.allocTotal;
        final allocPerUnit = item.quantity > 0
            ? allocTotal / item.quantity
            : allocTotal;
        final landedPerUnit = item.landedCostPerUnit > 0
            ? item.landedCostPerUnit
            : row.landedCostPerUnit;
        final totalLanded = item.quantity > 0
            ? landedPerUnit * item.quantity
            : row.landedCostTotal;

        return AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(item.name, style: AppTypography.h4)),
                  Text(
                    '×${item.quantity.toStringAsFixed(0)} ${item.unit}',
                    style: AppTypography.monoBold,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (item.variantName != null)
                    AttributeBadge.variant(
                      label: 'Variant: ${item.variantName}',
                    ),
                  if (item.batchNumber != null)
                    AttributeBadge.batch(label: 'Batch: ${item.batchNumber}'),
                  AttributeBadge.gst(
                    label:
                        'GST ${item.gstRate == item.gstRate.roundToDouble() ? item.gstRate.toInt() : item.gstRate}%',
                  ),
                ],
              ),
              if (item.batchNumber != null &&
                  (item.mfgDate != null || item.expDate != null)) ...[
                const SizedBox(height: 4),
                Text(
                  [
                    if (item.mfgDate != null)
                      'MFG: ${DateFormat('dd MMM yyyy').format(item.mfgDate!)}',
                    if (item.expDate != null)
                      'EXP: ${DateFormat('dd MMM yyyy').format(item.expDate!)}',
                  ].join(' · '),
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
              ],
              if (item.serialNumbers.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: item.serialNumbers
                      .map((s) => AttributeBadge.serialTracked(label: s))
                      .toList(),
                ),
              ],
              const Divider(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Buy', style: AppTypography.caption),
                        GstPriceSplit(
                          price: item.buyPrice,
                          gstRate: item.gstRate,
                          kind: GstPriceKind.buy,
                          isTaxInclusive:
                              po.gstMode == GstPricingMode.inclusive,
                          isGstRegistered: po.isGstRegistered,
                          priceStyle: AppTypography.bodySmall.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (item.sellingPrice > 0) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Sell', style: AppTypography.caption),
                          GstPriceSplit(
                            price: item.sellingPrice,
                            gstRate: item.gstRate,
                            kind: GstPriceKind.sell,
                            isGstRegistered: po.isGstRegistered,
                            priceStyle: AppTypography.bodySmall.copyWith(
                              color: AppColors.success,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('Landed', style: AppTypography.caption),
                        Text(
                          '${_inr.format(landedPerUnit)}/u',
                          textAlign: TextAlign.right,
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (item.quantity > 0)
                          Text(
                            'Tot: ${_inr.format(totalLanded)}',
                            style: AppTypography.caption.copyWith(
                              color: AppColors.success,
                              fontSize: 10.5,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      allocTotal > 0
                          ? 'Allocated: ${_inr.format(allocTotal)} (+${_inr.format(allocPerUnit)}/u)'
                          : 'Allocated: ₹0.00',
                      style: AppTypography.caption.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Total: ${_inr.format(row.rowGrandTotal)}',
                          textAlign: TextAlign.right,
                          style: AppTypography.monoBold.copyWith(
                            fontSize: 12.5,
                          ),
                        ),
                        if (po.isGstRegistered && item.gstRate > 0)
                          Text(
                            'Base: ${_inr.format(row.rowSubtotal)} + ${_inr.format(row.rowGstTotal)} GST',
                            textAlign: TextAlign.right,
                            style: AppTypography.caption.copyWith(
                              color: AppColors.bluePrimary,
                              fontSize: 10.5,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              if (item.stocksBefore != null && item.stocksAfter != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Stock: ${item.stocksBefore!.toStringAsFixed(0)} → ${item.stocksAfter!.toStringAsFixed(0)}',
                  style: AppTypography.caption,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ReturnsTab extends StatelessWidget {
  final PurchaseModel po;

  const _ReturnsTab({required this.po});

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  @override
  Widget build(BuildContext context) {
    if (po.returns.isEmpty) {
      return AppEmptyState(
        icon: Icons.assignment_return_outlined,
        title: 'No returns recorded',
        description:
            'Recorded purchase returns for this invoice will appear here.',
        actionText: po.canReturn ? 'Record Return' : null,
        onActionPressed: po.canReturn
            ? () => PurchaseReturnSheet.show(context, po)
            : null,
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: po.returns.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (_, i) {
        final ret = po.returns[i];
        return AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StatusBadge.returned(label: ret.uiId, compact: true),
                  const Spacer(),
                  Text(
                    DateFormat('dd MMM yyyy').format(ret.createdAt),
                    style: AppTypography.caption,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Reason: ${ret.reason}',
                style: AppTypography.bodyMedium.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (ret.notes != null && ret.notes!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(ret.notes!, style: AppTypography.bodySmall),
              ],
              const Divider(height: 16),
              ...ret.items.map(
                (it) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${it.productName} ×${it.returnedQty.toStringAsFixed(0)}',
                          style: AppTypography.bodySmall,
                        ),
                      ),
                      Text(
                        _inr.format(it.lineReturnTotal),
                        style: AppTypography.monoBold,
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Return Value: ${_inr.format(ret.returnValue)}',
                          style: AppTypography.captionBold.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                        if (ret.gstAmount > 0)
                          Text(
                            '${_inr.format(ret.baseAmount)} + ${_inr.format(ret.gstAmount)} GST (${po.gstMode == GstPricingMode.inclusive ? "Incl." : "Excl."})',
                            style: AppTypography.caption.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        Text(
                          'Adjusted: ${_inr.format(ret.adjustedAgainstOutstanding)}',
                          style: AppTypography.caption,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Cash Refund: ${_inr.format(ret.cashRefund)}',
                      textAlign: TextAlign.right,
                      style: AppTypography.captionBold.copyWith(
                        color: AppColors.success,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
