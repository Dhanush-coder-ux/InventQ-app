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
import '../../../suppliers/presentation/widgets/supplier_record_payment_sheet.dart';
import '../../data/models/purchase_model.dart';
import '../../data/providers/purchase_providers.dart';
import '../../data/providers/purchase_sync_helper.dart';
import '../../data/repositories/purchase_repository.dart';
import '../widgets/purchase_return_sheet.dart';

class PurchaseDetailScreen extends ConsumerWidget {
  final String purchaseId;

  const PurchaseDetailScreen({super.key, required this.purchaseId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncPo = ref.watch(purchaseDetailProvider(purchaseId));

    return asyncPo.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(appBar: AppBar(), body: Center(child: Text('Error: $e'))),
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

        return DefaultTabController(
          length: 3,
          child: Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(
              title: Text(po.poReference ?? po.uiId),
              actions: [
                if (po.canEdit)
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: 'Edit Purchase',
                    onPressed: () => context.push('/purchases/${po.id}/edit'),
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
                        child: Text('Delete Draft', style: TextStyle(color: AppColors.error)),
                      )
                    else if (po.status != PurchaseStatus.cancelled)
                      const PopupMenuItem(
                        value: 'cancel',
                        child: Text('Cancel Purchase', style: TextStyle(color: AppColors.error)),
                      ),
                  ],
                ),
              ],
            ),
            body: Column(
              children: [
                // Header Summary Card
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusBadge.purchase(po.status.label, compact: true),
                          if (po.status != PurchaseStatus.draft && po.status != PurchaseStatus.cancelled)
                            PaymentStatusBadge(
                              totalAmount: po.effectiveNetTotal,
                              paidAmount: po.paidAmount,
                              compact: true,
                            ),
                          VersionTag(
                            versionLabel: po.version.toLowerCase(),
                            isCorrected: po.version.toLowerCase() != 'v1' &&
                                po.version.toLowerCase() != 'v1.0',
                            compact: true,
                          ),
                          if (po.hasReturns)
                            StatusBadge.returned(
                              label: po.totalReturnAmount > 0 && po.totalReturnAmount < po.grandTotal
                                  ? 'Partially returned'
                                  : 'Returned',
                              compact: true,
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: () => context.push('/suppliers/${po.supplierId}'),
                        child: Row(
                          children: [
                            const Icon(Icons.local_shipping_outlined, size: 16, color: AppColors.primary),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                po.supplierName,
                                style: AppTypography.h4.copyWith(color: AppColors.primary),
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textMuted),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${DateFormat('dd MMM yyyy').format(po.purchaseDate)}${po.invoiceNo.isNotEmpty ? ' · Inv: ${po.invoiceNo}' : ''}',
                        style: AppTypography.caption,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (po.canReturn) ...[
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => PurchaseReturnSheet.show(context, po),
                                icon: const Icon(Icons.assignment_return_outlined, size: 16),
                                label: const Text('Return', maxLines: 1, overflow: TextOverflow.ellipsis),
                              ),
                            ),
                            if (due > 0.009) const SizedBox(width: 8),
                          ],
                          if (due > 0.009)
                            Expanded(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                                onPressed: () => SupplierRecordPaymentSheet.show(
                                  context,
                                  supplierId: po.supplierId,
                                  supplierName: po.supplierName,
                                  initialPurchaseId: po.id,
                                ),
                                icon: const Icon(Icons.payments_outlined, size: 16),
                                label: const Text('Record Pay', maxLines: 1, overflow: TextOverflow.ellipsis),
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

  Future<void> _confirmCancel(BuildContext context, WidgetRef ref, PurchaseModel po) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Purchase'),
        content: const Text('Cancel this purchase? Stock quantities and supplier balances will be reversed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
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
    invalidatePurchaseAndSupplierProviders(ref, supplierId: po.supplierId, purchaseId: po.id);
  }

  Future<void> _confirmDeleteDraft(BuildContext context, WidgetRef ref, PurchaseModel po) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Draft'),
        content: const Text('Permanently delete this draft purchase?'),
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
    if (ok != true) return;
    await ref.read(purchaseRepositoryProvider).deleteDraftPurchase(po.id);
    invalidatePurchaseAndSupplierProviders(ref, supplierId: po.supplierId, purchaseId: po.id);
    if (context.mounted) context.pop();
  }
}

class _OverviewTab extends StatelessWidget {
  final PurchaseModel po;

  const _OverviewTab({required this.po});

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Financial Summary', style: AppTypography.h4),
              const SizedBox(height: 10),
              _row('Subtotal (Excl. GST)', _inr.format(po.subtotal)),
              _row('Total GST', '+${_inr.format(po.totalGst)}', valueColor: AppColors.bluePrimary),
              _row('Grand Total', _inr.format(po.grandTotal), bold: true),
              if (po.totalAdditionalCharges > 0) ...[
                const Divider(height: 18),
                if (po.transportCharge > 0) _row('Transport Charge', _inr.format(po.transportCharge)),
                if (po.otherCharge > 0) _row('Other Charges', _inr.format(po.otherCharge)),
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
                        Text('Total Landed Cost', style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w700)),
                        AttributeBadge.gst(
                          label: po.isGstRegistered ? 'Excl. GST (ITC)' : 'Incl. GST',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _inr.format(po.totalLandedCost),
                    style: AppTypography.monoBold.copyWith(color: AppColors.primary),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Payment Summary', style: AppTypography.h4),
              const SizedBox(height: 10),
              if (po.hasReturns) ...[
                _row('Original Invoice', _inr.format(po.grandTotal)),
                _row('Returned Amount', '−${_inr.format(po.totalReturnAmount)}', valueColor: AppColors.error),
                _row('Net Invoice Total', _inr.format(po.effectiveNetTotal), bold: true),
                const Divider(height: 16),
              ],
              _row('Paid Amount', _inr.format(po.paidAmount)),
              _row('Payment Method', po.paymentMethod.label),
              if (po.paymentReferenceNo != null && po.paymentReferenceNo!.isNotEmpty)
                _row('Reference No.', po.paymentReferenceNo!),
              const Divider(height: 16),
              _row(
                'Outstanding Payable',
                _inr.format(po.effectiveOutstanding),
                bold: true,
                valueColor: po.effectiveOutstanding > 0.009 ? AppColors.error : AppColors.success,
              ),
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

  Widget _row(String label, String value, {Color? valueColor, bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(label, style: bold ? AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w700) : AppTypography.bodySmall),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: AppTypography.monoBold.copyWith(
              color: valueColor ?? AppColors.textPrimary,
              fontSize: bold ? 14 : 13,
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
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: po.items.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (_, i) {
        final item = po.items[i];
        return AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(item.name, style: AppTypography.h4),
                  ),
                  Text('×${item.quantity.toStringAsFixed(0)} ${item.unit}', style: AppTypography.monoBold),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (item.variantName != null)
                    AttributeBadge.variant(label: 'Variant: ${item.variantName}'),
                  if (item.batchNumber != null)
                    AttributeBadge.batch(label: 'Batch: ${item.batchNumber}'),
                  AttributeBadge.gst(label: 'GST ${item.gstRate.toStringAsFixed(0)}%'),
                ],
              ),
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
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: Text('Buy: ${_inr.format(item.buyPrice)}', style: AppTypography.bodySmall)),
                  if (item.sellingPrice > 0) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: Builder(
                        builder: (_) {
                          final sp = item.sellingPrice;
                          final spBase = item.gstRate > 0
                              ? sp / (1 + item.gstRate / 100)
                              : sp;
                          final spGst = sp - spBase;
                          final label = po.isGstRegistered && item.gstRate > 0
                              ? 'Sell: ${_inr.format(sp)} (${_inr.format(spBase)} + ${_inr.format(spGst)} GST)'
                              : 'Sell: ${_inr.format(sp)}';
                          return Text(
                            label,
                            textAlign: TextAlign.right,
                            style: AppTypography.bodySmall.copyWith(
                              color: AppColors.success,
                              fontWeight: FontWeight.w600,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                  if (item.landedCostPerUnit > 0) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Landed: ${_inr.format(item.landedCostPerUnit)}/u',
                        textAlign: TextAlign.right,
                        style: AppTypography.bodySmall.copyWith(color: AppColors.primary, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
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
        description: 'Recorded purchase returns for this invoice will appear here.',
        actionText: po.canReturn ? 'Record Return' : null,
        onActionPressed: po.canReturn ? () => PurchaseReturnSheet.show(context, po) : null,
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
                  Text(DateFormat('dd MMM yyyy').format(ret.createdAt), style: AppTypography.caption),
                ],
              ),
              const SizedBox(height: 8),
              Text('Reason: ${ret.reason}', style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600)),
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
                      Expanded(child: Text('${it.productName} ×${it.returnedQty.toStringAsFixed(0)}', style: AppTypography.bodySmall)),
                      Text(_inr.format(it.lineReturnTotal), style: AppTypography.monoBold),
                    ],
                  ),
                ),
              ),
              const Divider(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: Text('Adjusted: ${_inr.format(ret.adjustedAgainstOutstanding)}', style: AppTypography.caption)),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Cash Refund: ${_inr.format(ret.cashRefund)}',
                      textAlign: TextAlign.right,
                      style: AppTypography.captionBold.copyWith(color: AppColors.success),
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
