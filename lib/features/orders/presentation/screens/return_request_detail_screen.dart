import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../data/models/return_request_model.dart';
import '../../data/providers/order_providers.dart';
import '../widgets/order_status_ui.dart';
import '../widgets/return_request_card.dart';

class ReturnRequestDetailScreen extends ConsumerWidget {
  final String requestId;

  const ReturnRequestDetailScreen({super.key, required this.requestId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reqAsync = ref.watch(returnRequestDetailProvider(requestId));

    return reqAsync.when(
      loading: () => const Scaffold(
        body: Center(
          child: AppLoadingIndicator(message: 'Loading return request...'),
        ),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('Return Request')),
        body: AppEmptyState(
          icon: Icons.error_outline,
          title: 'Failed to Load Return Request',
          description: err.toString(),
        ),
      ),
      data: (request) {
        if (request == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Return Request')),
            body: const AppEmptyState(
              icon: Icons.assignment_return_outlined,
              title: 'Return Request Not Found',
              description: 'The requested return record could not be found.',
            ),
          );
        }
        return _ReturnRequestDetailBody(request: request);
      },
    );
  }
}

class _ReturnRequestDetailBody extends ConsumerWidget {
  final CustomerReturnRequest request;

  const _ReturnRequestDetailBody({required this.request});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPending = request.status == ReturnRequestStatus.pending;
    final isAccepted = request.status == ReturnRequestStatus.accepted;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Return #${request.id.substring(0, request.id.length.clamp(0, 8)).toUpperCase()}',
          style: AppTypography.h3,
        ),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          // Status & Date Summary
          AppCard(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('STATUS', style: AppTypography.caption),
                      const SizedBox(height: 4),
                      AppBadge(
                        label: request.status.displayLabel,
                        type: returnStatusBadgeType(request.status),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('SUBMITTED ON', style: AppTypography.caption),
                      const SizedBox(height: 4),
                      Text(
                        formatOrderTimestamp(request.createdAt),
                        textAlign: TextAlign.right,
                        style: AppTypography.captionBold,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Completed Return/Exchange confirmation banner (matches React workflow)
          if (isAccepted) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.successBg,
                borderRadius: BorderRadius.circular(AppRadii.card),
                border: Border.all(
                  color: AppColors.success.withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.check_circle_outline_rounded,
                        color: AppColors.success,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          request.isExchangeRequest
                              ? 'Exchange Processed'
                              : 'Return Processed & Stock Restored',
                          style: AppTypography.h4.copyWith(
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'This ${request.isExchangeRequest ? 'exchange' : 'return'} has been recorded on the order and inventory quantities have been updated.',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.primaryDark,
                    ),
                  ),
                  const SizedBox(height: 10),
                  AppButton(
                    text: 'View Sale Details',
                    variant: AppButtonVariant.outline,
                    isFullWidth: true,
                    onPressed: () => context.push('/sales/${request.orderId}'),
                  ),
                ],
              ),
            ),
          ],

          if (request.adminNotes != null &&
              request.adminNotes!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            AppCard(
              backgroundColor: AppColors.blueLighter,
              borderColor: AppColors.blueLight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'MERCHANT NOTES',
                    style: AppTypography.captionBold.copyWith(
                      color: AppColors.blueDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    request.adminNotes!,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.blueDark,
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),

          // Customer & Original Order Card
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'ORIGINAL ORDER & CUSTOMER',
                        style: AppTypography.captionBold,
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          context.push('/orders/${request.orderId}'),
                      child: const Text('View Order →'),
                    ),
                  ],
                ),
                Text('#${request.orderUiId}', style: AppTypography.monoBold),
                const SizedBox(height: 6),
                Text(request.customerName, style: AppTypography.h4),
                Text(request.customerPhone, style: AppTypography.monoSmall),
                if (request.customerEmail != null)
                  Text(request.customerEmail!, style: AppTypography.caption),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Requested Items Card
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'REQUESTED RETURN ITEMS (${request.items.length})',
                  style: AppTypography.captionBold,
                ),
                const SizedBox(height: 10),
                for (final itm in request.items) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              itm.productName,
                              style: AppTypography.bodyMedium.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (itm.variantName != null)
                              Text(itm.variantName!,
                                  style: AppTypography.caption),
                            Text(
                              'Qty: ${itm.quantity.toStringAsFixed(itm.quantity == itm.quantity.truncateToDouble() ? 0 : 1)} ${itm.unit} • Rate: ${formatOrderCurrency(itm.price)}',
                              style: AppTypography.caption,
                            ),
                            if (itm.gstPercent > 0)
                              Text(
                                'Base: ${formatOrderCurrency(itm.effectiveTaxableAmount)} + GST (${itm.gstPercent == itm.gstPercent.roundToDouble() ? itm.gstPercent.toInt() : itm.gstPercent}%): ${formatOrderCurrency(itm.gstAmount)}',
                                style: AppTypography.caption.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            if (itm.reason != null)
                              Text(
                                'Reason: ${itm.reason}',
                                style: AppTypography.caption.copyWith(
                                  color: const Color(0xFF92400E),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        formatOrderCurrency(itm.effectiveTotal),
                        style: AppTypography.monoBold,
                      ),
                    ],
                  ),
                  const Divider(height: 16),
                ],
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: Text('Total Refund Value', style: AppTypography.h4)),
                    const SizedBox(width: 8),
                    Text(
                      formatOrderCurrency(request.totalRefundAmount),
                      style: AppTypography.monoBold.copyWith(
                        fontSize: 16,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Customer Description
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('CUSTOMER DESCRIPTION', style: AppTypography.captionBold),
                const SizedBox(height: 6),
                Text(request.description, style: AppTypography.bodySmall),
              ],
            ),
          ),

          if (request.statusHistory.isNotEmpty) ...[
            const SizedBox(height: 12),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('AUDIT TRAIL', style: AppTypography.captionBold),
                  const SizedBox(height: 8),
                  for (final hist in request.statusHistory)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${hist.status} by ${hist.updatedBy}',
                            style: AppTypography.captionBold,
                          ),
                          if (hist.notes != null && hist.notes!.isNotEmpty)
                            Text('"${hist.notes}"', style: AppTypography.caption),
                          Text(
                            formatOrderTimestamp(hist.timestamp),
                            style: AppTypography.caption,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: isPending
          ? Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: SafeArea(
                child: Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        text: 'Reject Return',
                        variant: AppButtonVariant.outline,
                        onPressed: () =>
                            ReturnRequestDecisions.showRejectDialog(
                          context: context,
                          ref: ref,
                          request: request,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppButton(
                        text: request.isExchangeRequest
                            ? 'Accept Exchange'
                            : 'Accept Return',
                        onPressed: () =>
                            ReturnRequestDecisions.showAcceptDialog(
                          context: context,
                          ref: ref,
                          request: request,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}
