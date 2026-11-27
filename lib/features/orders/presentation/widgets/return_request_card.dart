import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../data/models/return_request_model.dart';
import '../../data/providers/order_providers.dart';
import 'order_status_ui.dart';

/// Shared Accept / Reject decision dialogs with React-parity non-auto-execution
/// warnings and mandatory rejection reason validation.
class ReturnRequestDecisions {
  ReturnRequestDecisions._();

  static Future<void> showAcceptDialog({
    required BuildContext context,
    required WidgetRef ref,
    required CustomerReturnRequest request,
    VoidCallback? onCompleted,
  }) async {
    final notesController = TextEditingController();
    var submitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: const Text('Accept Return Request'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Order #${request.orderUiId}',
                  style: AppTypography.captionBold,
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.warningBg,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    border: Border.all(
                      color: AppColors.warning.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded,
                              size: 16, color: Color(0xFFB45309)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Return will NOT execute automatically',
                              style: AppTypography.captionBold.copyWith(
                                color: const Color(0xFF92400E),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Accepting approves this request for the customer, but you must go to Sales > Return for this order to process the stock restock and refund.',
                        style: AppTypography.caption.copyWith(
                          color: const Color(0xFF92400E),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AppTextField(
                  controller: notesController,
                  label: 'Merchant Notes (Optional)',
                  hint: 'e.g. Approved. Please return in original packaging.',
                  maxLines: 2,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
              onPressed: submitting
                  ? null
                  : () async {
                      setLocalState(() => submitting = true);
                      try {
                        await ref
                            .read(orderActionsControllerProvider.notifier)
                            .updateReturnRequestStatus(
                              requestId: request.id,
                              status: ReturnRequestStatus.accepted,
                              adminNotes: notesController.text.trim(),
                            );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        onCompleted?.call();
                        if (context.mounted) {
                          _showPostAcceptGuidance(context, request);
                        }
                      } catch (_) {
                        setLocalState(() => submitting = false);
                      }
                    },
              child: Text(submitting ? 'Saving...' : 'Confirm & Accept'),
            ),
          ],
        ),
      ),
    );
    notesController.dispose();
  }

  static Future<void> _showPostAcceptGuidance(
    BuildContext context,
    CustomerReturnRequest request,
  ) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Return Request Accepted'),
        content: Text(
          'Order #${request.orderUiId} return request is now Accepted.\n\nPlease note: Return is NOT automatically executed. Go to Sales > Return to process stock restock & refund.',
          style: AppTypography.bodySmall,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Stay Here'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            onPressed: () {
              Navigator.of(ctx).pop();
              context.push('/sales/${request.orderId}/return');
            },
            icon: const Icon(Icons.assignment_return_outlined, size: 16),
            label: const Text('Go to Sales Return'),
          ),
        ],
      ),
    );
  }

  static Future<void> showRejectDialog({
    required BuildContext context,
    required WidgetRef ref,
    required CustomerReturnRequest request,
    VoidCallback? onCompleted,
  }) async {
    final reasonController = TextEditingController();
    String? errorText;
    var submitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: const Text('Reject Return Request'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Provide a reason explaining why this return request is rejected. This will be recorded in the audit log.',
                  style: AppTypography.bodySmall,
                ),
                const SizedBox(height: 12),
                AppTextField(
                  controller: reasonController,
                  label: 'Rejection Reason (Required)',
                  hint: 'e.g. Seal broken / return window expired...',
                  errorText: errorText,
                  maxLines: 3,
                  onChanged: (_) {
                    if (errorText != null) {
                      setLocalState(() => errorText = null);
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: submitting
                  ? null
                  : () async {
                      final reason = reasonController.text.trim();
                      if (reason.isEmpty) {
                        setLocalState(() => errorText =
                            'Please provide an explanation for rejecting this return request.');
                        return;
                      }
                      setLocalState(() => submitting = true);
                      try {
                        await ref
                            .read(orderActionsControllerProvider.notifier)
                            .updateReturnRequestStatus(
                              requestId: request.id,
                              status: ReturnRequestStatus.rejected,
                              adminNotes: reason,
                            );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        onCompleted?.call();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Return request rejected.'),
                            ),
                          );
                        }
                      } catch (e) {
                        setLocalState(() {
                          submitting = false;
                          errorText = e.toString().replaceFirst('Exception: ', '');
                        });
                      }
                    },
              child: Text(submitting ? 'Saving...' : 'Confirm Reject'),
            ),
          ],
        ),
      ),
    );
    reasonController.dispose();
  }
}

class ReturnRequestCard extends ConsumerWidget {
  final CustomerReturnRequest request;
  final VoidCallback onTap;
  final VoidCallback? onViewOrder;

  const ReturnRequestCard({
    super.key,
    required this.request,
    required this.onTap,
    this.onViewOrder,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPending = request.status == ReturnRequestStatus.pending;
    final isAccepted = request.status == ReturnRequestStatus.accepted;
    final isRejected = request.status == ReturnRequestStatus.rejected;

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Order #${request.orderUiId}',
                  style: AppTypography.monoBold.copyWith(fontSize: 13.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              AppBadge(
                label: request.status.displayLabel,
                type: returnStatusBadgeType(request.status),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '${request.customerName} • ${request.customerPhone}',
                  style: AppTypography.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                formatOrderCurrency(request.totalRefundAmount),
                style: AppTypography.monoBold.copyWith(color: AppColors.primary),
              ),
            ],
          ),
          const Divider(height: 16),

          // Requested items summary
          for (final itm in request.items.take(2))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '• ${itm.productName} (Qty: ${itm.quantity.toStringAsFixed(itm.quantity == itm.quantity.truncateToDouble() ? 0 : 1)})',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          if (request.items.length > 2)
            Text(
              '+${request.items.length - 2} more item(s)',
              style: AppTypography.caption,
            ),

          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.warningBg.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(AppRadii.sm),
            ),
            child: Text(
              request.description,
              style: AppTypography.caption.copyWith(
                color: AppColors.textPrimary,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),

          if (isAccepted) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.warningBg,
                borderRadius: BorderRadius.circular(AppRadii.sm),
                border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      size: 15, color: Color(0xFFB45309)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Accepted — execute return & refund in Sales > Return.',
                      style: AppTypography.caption.copyWith(
                        color: const Color(0xFF92400E),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (onViewOrder != null)
                TextButton(
                  onPressed: onViewOrder,
                  child: const Text('View Order'),
                ),
              if (isPending)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppButton(
                      text: 'Reject',
                      variant: AppButtonVariant.outline,
                      height: 36,
                      onPressed: () => ReturnRequestDecisions.showRejectDialog(
                        context: context,
                        ref: ref,
                        request: request,
                      ),
                    ),
                    const SizedBox(width: 8),
                    AppButton(
                      text: 'Accept',
                      height: 36,
                      onPressed: () => ReturnRequestDecisions.showAcceptDialog(
                        context: context,
                        ref: ref,
                        request: request,
                      ),
                    ),
                  ],
                ),
              if (isAccepted)
                AppButton(
                  text: 'Go to Sales Return',
                  height: 36,
                  onPressed: () =>
                      context.push('/sales/${request.orderId}/return'),
                ),
              if (isRejected)
                AppButton(
                  text: 'Change to Accept',
                  variant: AppButtonVariant.secondary,
                  height: 36,
                  onPressed: () => ReturnRequestDecisions.showAcceptDialog(
                    context: context,
                    ref: ref,
                    request: request,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
