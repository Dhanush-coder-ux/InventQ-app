import 'package:mobile_app/core/notifications/toast_service.dart';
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
    final isExchange = request.isExchangeRequest;
    var submitting = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: Text(
            isExchange ? 'Accept Exchange Request' : 'Accept Return Request',
          ),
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
                    color: isExchange ? AppColors.warningBg : AppColors.successBg,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    border: Border.all(
                      color: (isExchange ? AppColors.warning : AppColors.success)
                          .withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isExchange
                                ? Icons.swap_horiz_rounded
                                : Icons.check_circle_outline_rounded,
                            size: 16,
                            color: isExchange
                                ? const Color(0xFFB45309)
                                : AppColors.success,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              isExchange
                                  ? 'Replacement item selection required'
                                  : 'Restores stock automatically on accept',
                              style: AppTypography.captionBold.copyWith(
                                color: isExchange
                                    ? const Color(0xFF92400E)
                                    : AppColors.primaryDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isExchange
                            ? 'Confirming opens the Sales Return & Exchange flow so you can select replacement items and settle any price difference.'
                            : 'Accepting executes the return directly against this order, restores item quantities to inventory, and refreshes sales records.',
                        style: AppTypography.caption.copyWith(
                          color: isExchange
                              ? const Color(0xFF92400E)
                              : AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isExchange) ...[
                  const SizedBox(height: 12),
                  AppTextField(
                    controller: notesController,
                    label: 'Merchant Notes (Optional)',
                    hint: 'e.g. Return request accepted',
                    maxLines: 2,
                  ),
                ],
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
                      if (isExchange) {
                        Navigator.of(ctx).pop();
                        onCompleted?.call();
                        ToastService.info(
                          'Opening Sales Exchange to select replacement items.',
                        );
                        if (context.mounted) {
                          context.push('/sales/${request.orderId}/return');
                        }
                        return;
                      }
                      setLocalState(() => submitting = true);
                      try {
                        await ref
                            .read(orderActionsControllerProvider.notifier)
                            .acceptReturnRequest(
                              request: request,
                              adminNotes: notesController.text.trim(),
                            );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        onCompleted?.call();
                        ToastService.success(
                          'Return accepted and stock restored to inventory.',
                        );
                      } catch (e) {
                        setLocalState(() => submitting = false);
                        ToastService.error(
                          e.toString().replaceFirst('Exception: ', ''),
                        );
                      }
                    },
              child: Text(
                isExchange
                    ? 'Open Exchange Flow'
                    : (submitting ? 'Processing...' : 'Confirm & Accept'),
              ),
            ),
          ],
        ),
      ),
    );
    notesController.dispose();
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
                          ToastService.info('Return request rejected.');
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

          if (isAccepted && request.isExchangeRequest) ...[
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
                      'Exchange accepted — select replacement items in Sales > Exchange.',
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
              if (isAccepted && request.isExchangeRequest)
                AppButton(
                  text: 'Go to Sales Exchange',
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
