import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../data/models/order_model.dart';
import '../../data/models/return_request_model.dart';
import '../../data/providers/order_providers.dart';
import '../../utils/order_detail_parser.dart';
import '../widgets/order_status_ui.dart';
import '../widgets/return_request_card.dart';

class OrderDetailScreen extends ConsumerWidget {
  final String orderId;

  const OrderDetailScreen({super.key, required this.orderId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orderAsync = ref.watch(orderDetailProvider(orderId));

    return orderAsync.when(
      loading: () => const Scaffold(
        body: Center(
          child: AppLoadingIndicator(message: 'Loading order details...'),
        ),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('Order Details')),
        body: AppEmptyState(
          icon: Icons.error_outline,
          title: 'Unable to Load Order',
          description: err.toString(),
          actionText: 'Retry',
          onActionPressed: () => ref.invalidate(orderDetailProvider(orderId)),
        ),
      ),
      data: (order) {
        if (order == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Order Details')),
            body: const AppEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Order Not Found',
              description: 'The requested online order could not be located.',
            ),
          );
        }
        return _OrderDetailBody(order: order);
      },
    );
  }
}

class _OrderDetailBody extends ConsumerWidget {
  final OrderModel order;

  const _OrderDetailBody({required this.order});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final breakdown = computeOrderBillingBreakdown(
      items: order.items,
      explicitSubtotal: order.subtotal,
      explicitGstAmount: order.gstAmount,
      explicitCgst: order.cgst,
      explicitSgst: order.sgst,
      deliveryCharge: order.deliveryCharge,
      discount: order.discount,
      explicitGrandTotal: order.grandTotal,
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Order ${order.uiId}', style: AppTypography.h3),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (order.showDeliveryVerify)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                onPressed: () => OrderUiActions.openVerifyDelivery(
                  context: context,
                  order: order,
                ),
                icon: const Icon(
                  Icons.verified_user_outlined,
                  size: 16,
                  color: Color(0xFFB45309),
                ),
                label: Text(
                  'Verify OTP',
                  style: AppTypography.captionBold.copyWith(
                    color: const Color(0xFFB45309),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          // Header Status Summary Card
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    AppBadge(
                      label: order.origin,
                      type: AppBadgeType.sales,
                      showDot: false,
                    ),
                    AppBadge(
                      label: order.status.displayLabel,
                      type: orderStatusBadgeType(order.status),
                    ),
                    if (order.hasReturn)
                      AppBadge(
                        label: order.isPartiallyReturned
                            ? 'Partially Returned'
                            : 'Returned',
                        type: AppBadgeType.salesReturn,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Placed on ${formatOrderTimestamp(order.createdAt)}',
                  style: AppTypography.caption,
                ),
                if (order.status.isCancelledOrTerminal) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.errorBg,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                    ),
                    child: Text(
                      'Cancelled by: ${order.cancelledBy ?? "Not recorded"}',
                      style: AppTypography.captionBold.copyWith(
                        color: AppColors.error,
                      ),
                    ),
                  ),
                ] else if (order.statusUpdatedBy != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Last updated by: ${order.statusUpdatedBy}',
                    style: AppTypography.captionBold,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Customer & Delivery Address Card
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CUSTOMER INFORMATION',
                  style: AppTypography.captionBold.copyWith(
                    color: AppColors.textMuted,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(Icons.person_outline_rounded,
                        size: 18, color: AppColors.textSecondary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(order.customerName, style: AppTypography.h4),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.phone_outlined,
                        size: 16, color: AppColors.textSecondary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        order.customerPhone,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.monoMedium,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      tooltip: 'Copy phone',
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: order.customerPhone),
                        );
                        ToastService.success('Phone copied');
                      },
                    ),
                  ],
                ),
                if (order.onlineDetails?.formattedAddress.isNotEmpty ?? false) ...[
                  const Divider(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.location_on_outlined,
                          size: 17, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              order.onlineDetails!.formattedAddress,
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.textPrimary,
                              ),
                            ),
                            if (order.onlineDetails?.deliverySlot != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Slot: ${order.onlineDetails!.deliverySlot}',
                                style: AppTypography.captionBold.copyWith(
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                            if (order.onlineDetails?.notes != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                'Note: ${order.onlineDetails!.notes}',
                                style: AppTypography.caption,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Items Ordered Card
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ITEMS ORDERED (${order.items.length})',
                  style: AppTypography.captionBold.copyWith(
                    color: AppColors.textMuted,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 10),
                if (order.items.isEmpty)
                  Text('No items available', style: AppTypography.bodySmall)
                else
                  ...order.items.asMap().entries.map((entry) {
                    final item = entry.value;
                    final isLast = entry.key == order.items.length - 1;
                    final cleanedName = cleanVariantText(item.name);
                    final cleanedVar = cleanVariantText(item.variantName);
                    final showSeparateVar = cleanedVar.isNotEmpty &&
                        !cleanedName
                            .toLowerCase()
                            .contains(cleanedVar.toLowerCase());

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    cleanedName.isNotEmpty
                                        ? cleanedName
                                        : 'Item',
                                    style: AppTypography.bodyMedium.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (showSeparateVar)
                                    Text(cleanedVar,
                                        style: AppTypography.caption),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Qty: ${item.quantity.toStringAsFixed(item.quantity == item.quantity.truncateToDouble() ? 0 : 1)} ${item.unit} • Base: ${formatOrderCurrency(item.basePrice)} • GST ${item.gstRate.toStringAsFixed(0)}%',
                                    style: AppTypography.caption,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              formatOrderCurrency(item.total),
                              style: AppTypography.monoBold,
                            ),
                          ],
                        ),
                        if (item.serialNumbers.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: item.serialNumbers
                                .map(
                                  (sn) => Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.blueLighter,
                                      borderRadius:
                                          BorderRadius.circular(AppRadii.sm),
                                      border: Border.all(
                                        color: AppColors.blueLight,
                                      ),
                                    ),
                                    child: Text(
                                      'SN: $sn',
                                      style: AppTypography.monoSmall.copyWith(
                                        color: AppColors.blueDark,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                        if (item.isReturned) ...[
                          const SizedBox(height: 6),
                          AppBadge(
                            label: item.returnedQuantity > 0 &&
                                    item.returnedQuantity < item.quantity
                                ? 'Returned (${item.returnedQuantity.toStringAsFixed(0)}/${item.quantity.toStringAsFixed(0)})'
                                : 'Returned',
                            type: AppBadgeType.salesReturn,
                          ),
                        ],
                        if (!isLast) const Divider(height: 18),
                      ],
                    );
                  }),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Billing Breakdown Card
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BILLING BREAKDOWN',
                  style: AppTypography.captionBold.copyWith(
                    color: AppColors.textMuted,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 10),
                _billRow(
                  'Items Base Subtotal',
                  formatOrderCurrency(breakdown.baseSubtotal),
                ),
                const SizedBox(height: 6),
                _billRow(
                  'Delivery Fee',
                  breakdown.deliveryCharge > 0
                      ? formatOrderCurrency(breakdown.deliveryCharge)
                      : '₹0.00 (Free)',
                ),
                if (breakdown.discount > 0) ...[
                  const SizedBox(height: 6),
                  _billRow(
                    'Discount',
                    '-${formatOrderCurrency(breakdown.discount)}',
                    valueColor: AppColors.success,
                  ),
                ],
                const SizedBox(height: 6),
                _billRow(
                  'Total GST${breakdown.gstPercentLabel.isNotEmpty ? " (${breakdown.gstPercentLabel})" : ""}',
                  breakdown.gstAmount > 0
                      ? formatOrderCurrency(breakdown.gstAmount)
                      : '₹0.00 (Non-GST)',
                ),
                if (breakdown.gstAmount > 0) ...[
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'CGST: ${formatOrderCurrency(breakdown.cgst)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'SGST: ${formatOrderCurrency(breakdown.sgst)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption,
                        ),
                      ),
                    ],
                  ),
                ],
                const Divider(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: Text('Total Payable', style: AppTypography.h4)),
                    const SizedBox(width: 8),
                    Text(
                      formatOrderCurrency(breakdown.grandTotal),
                      style: AppTypography.monoBold.copyWith(
                        fontSize: 18,
                        color: AppColors.bluePrimary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Linked Return Requests
          if (order.returnRequests.isNotEmpty) ...[
            const SizedBox(height: 12),
            _buildLinkedReturnsCard(context, ref, order.returnRequests),
          ],

          // Status History Audit Trail
          if (order.statusHistory.isNotEmpty) ...[
            const SizedBox(height: 12),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'STATUS TIMELINE',
                    style: AppTypography.captionBold.copyWith(
                      color: AppColors.textMuted,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final hist in order.statusHistory)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            margin: const EdgeInsets.only(top: 4),
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${hist.toStatus.replaceAll('_', ' ')} • ${hist.updatedBy ?? "System"}',
                                  style: AppTypography.captionBold,
                                ),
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
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: _buildBottomBar(context, ref),
    );
  }

  Widget _billRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(child: Text(label, style: AppTypography.bodySmall)),
        const SizedBox(width: 8),
        Text(
          value,
          style: AppTypography.monoMedium.copyWith(
            color: valueColor ?? AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildLinkedReturnsCard(
    BuildContext context,
    WidgetRef ref,
    List<CustomerReturnRequest> requests,
  ) {
    return AppCard(
      backgroundColor: AppColors.warningBg.withValues(alpha: 0.35),
      borderColor: AppColors.warning.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'RETURN REQUESTS (${requests.length})',
            style: AppTypography.captionBold.copyWith(
              color: const Color(0xFF92400E),
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 10),
          for (final rr in requests) ...[
            Container(
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Request #${rr.id.substring(0, rr.id.length.clamp(0, 8)).toUpperCase()}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.captionBold,
                        ),
                      ),
                      const SizedBox(width: 8),
                      AppBadge(
                        label: rr.status.displayLabel,
                        type: returnStatusBadgeType(rr.status),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('"${rr.description}"', style: AppTypography.bodySmall),
                  if (rr.status == ReturnRequestStatus.pending) ...[
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () =>
                              ReturnRequestDecisions.showRejectDialog(
                            context: context,
                            ref: ref,
                            request: rr,
                          ),
                          child: Text(
                            'Reject',
                            style: TextStyle(color: AppColors.error),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                          ),
                          onPressed: () =>
                              ReturnRequestDecisions.showAcceptDialog(
                            context: context,
                            ref: ref,
                            request: rr,
                          ),
                          child: const Text('Accept'),
                        ),
                      ],
                    ),
                  ],
                  if (rr.status == ReturnRequestStatus.accepted) ...[
                    const SizedBox(height: 8),
                    AppButton(
                      text: 'Go to Sales Return',
                      isFullWidth: true,
                      height: 38,
                      onPressed: () =>
                          context.push('/sales/${order.id}/return'),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBottomBar(BuildContext context, WidgetRef ref) {
    if (order.status.isCancelledOrTerminal) {
      return SafeArea(
        child: Container(
          padding: const EdgeInsets.all(14),
          color: AppColors.errorBg,
          child: Text(
            'Return requests are disabled for cancelled orders.',
            style: AppTypography.captionBold.copyWith(color: AppColors.error),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        child: _buildActionRow(context, ref),
      ),
    );
  }

  Widget _buildActionRow(BuildContext context, WidgetRef ref) {
    if (order.status == OrderStatus.pending) {
      return Row(
        children: [
          Expanded(
            child: AppButton(
              text: 'Cancel Order',
              variant: AppButtonVariant.outline,
              onPressed: () => OrderUiActions.handleStatusTransition(
                context: context,
                ref: ref,
                order: order,
                nextStatus: OrderStatus.canceled,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: AppButton(
              text: 'Accept Order',
              onPressed: () => OrderUiActions.handleStatusTransition(
                context: context,
                ref: ref,
                order: order,
                nextStatus: OrderStatus.accepted,
              ),
            ),
          ),
        ],
      );
    }

    if (order.status == OrderStatus.accepted) {
      return Row(
        children: [
          Expanded(
            child: AppButton(
              text: 'Cancel',
              variant: AppButtonVariant.outline,
              onPressed: () => OrderUiActions.handleStatusTransition(
                context: context,
                ref: ref,
                order: order,
                nextStatus: OrderStatus.canceled,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: AppButton(
              text: 'Out for Delivery',
              onPressed: () => OrderUiActions.handleStatusTransition(
                context: context,
                ref: ref,
                order: order,
                nextStatus: OrderStatus.outForDelivery,
              ),
            ),
          ),
        ],
      );
    }

    if (order.status == OrderStatus.outForDelivery) {
      final isLive = ref.watch(appDataModeProvider) == DataSourceMode.live;
      return Row(
        children: [
          Expanded(
            child: AppButton(
              text: 'Verify OTP',
              variant: AppButtonVariant.secondary,
              onPressed: () => OrderUiActions.openVerifyDelivery(
                context: context,
                order: order,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AppButton(
              text: isLive ? 'New delivery code' : 'Mark Delivered',
              onPressed: () => OrderUiActions.handleStatusTransition(
                context: context,
                ref: ref,
                order: order,
                nextStatus: isLive ? OrderStatus.outForDelivery : OrderStatus.delivered,
              ),
            ),
          ),
        ],
      );
    }

    return AppButton(
      text: 'Submit Return Request for This Order',
      icon: const Icon(Icons.assignment_return_outlined,
          size: 18, color: Colors.white),
      isFullWidth: true,
      onPressed: () => OrderUiActions.openCreateReturnRequest(
        context: context,
        order: order,
      ),
    );
  }
}
