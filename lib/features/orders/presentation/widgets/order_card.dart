import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/order_model.dart';
import 'order_status_ui.dart';

class OrderCard extends StatelessWidget {
  final OrderModel order;
  final VoidCallback onTap;
  final ValueChanged<OrderStatus> onStatusChange;
  final VoidCallback? onVerifyDelivery;
  final VoidCallback? onRequestReturn;

  const OrderCard({
    super.key,
    required this.order,
    required this.onTap,
    required this.onStatusChange,
    this.onVerifyDelivery,
    this.onRequestReturn,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Badges Row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const AppBadge(
                      label: 'Online',
                      type: AppBadgeType.sales,
                      showDot: false,
                    ),
                    if (order.hasReturn)
                      AppBadge(
                        label: order.isPartiallyReturned
                            ? 'Partially Returned'
                            : 'Returned',
                        type: AppBadgeType.salesReturn,
                      ),
                    if (order.showDeliveryVerify && onVerifyDelivery != null)
                      InkWell(
                        onTap: onVerifyDelivery,
                        borderRadius: BorderRadius.circular(AppRadii.full),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: StockStatusColors.lowStock.background,
                            borderRadius: BorderRadius.circular(AppRadii.full),
                            border: Border.all(
                              color: StockStatusColors.lowStock.border,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.local_shipping_outlined,
                                size: 12,
                                color: StockStatusColors.lowStock.text,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'VERIFY',
                                style: AppTypography.caption.copyWith(
                                  color: StockStatusColors.lowStock.text,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 10,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AppBadge(
                label: order.status.displayLabel,
                type: orderStatusBadgeType(order.status),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Bill No & Grand Total
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.uiId,
                      style: AppTypography.monoBold.copyWith(fontSize: 14),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${order.items.length} item${order.items.length == 1 ? '' : 's'} • ${order.paymentMethod}',
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
              Text(
                formatOrderCurrency(order.grandTotal),
                style: AppTypography.monoBold.copyWith(
                  fontSize: 18,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const Divider(height: 18),

          // Customer Info
          Row(
            children: [
              const Icon(
                Icons.person_outline_rounded,
                size: 15,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  order.customerName,
                  style: AppTypography.bodyMedium.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.phone_outlined,
                size: 14,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 4),
              Text(
                order.customerPhone,
                style: AppTypography.monoSmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          if (order.onlineDetails?.formattedAddress.isNotEmpty ?? false) ...[
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  size: 14,
                  color: AppColors.textMuted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    order.onlineDetails!.formattedAddress,
                    style: AppTypography.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],

          // Cancellation / Update Attribution
          if (order.status.isCancelledOrTerminal &&
              order.cancelledBy != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.errorBg.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(AppRadii.sm),
              ),
              child: Text(
                'Cancelled by: ${order.cancelledBy}',
                style: AppTypography.caption.copyWith(
                  color: AppColors.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ] else if (order.statusUpdatedBy != null) ...[
            const SizedBox(height: 6),
            Text(
              'Updated by: ${order.statusUpdatedBy}',
              style: AppTypography.caption,
            ),
          ],

          const SizedBox(height: 12),

          // Action Buttons Row
          Row(
            children: [
              Expanded(child: _buildActionButtons()),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: onTap,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  minimumSize: const Size(0, 34),
                  side: const BorderSide(color: AppColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.md),
                  ),
                ),
                icon: const Icon(
                  Icons.arrow_forward_rounded,
                  size: 14,
                  color: AppColors.textSecondary,
                ),
                label: Text(
                  'Details',
                  style: AppTypography.captionBold.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons() {
    if (order.status == OrderStatus.pending) {
      return Row(
        children: [
          Expanded(
            child: _miniActionBtn(
              label: 'Accept',
              color: AppColors.bluePrimary,
              bg: AppColors.blueLighter,
              onPressed: () => onStatusChange(OrderStatus.accepted),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _miniActionBtn(
              label: 'Cancel',
              color: AppColors.error,
              bg: AppColors.errorBg,
              onPressed: () => onStatusChange(OrderStatus.canceled),
            ),
          ),
        ],
      );
    }

    if (order.status == OrderStatus.accepted) {
      return Row(
        children: [
          Expanded(
            flex: 2,
            child: _miniActionBtn(
              label: 'Out for Delivery',
              color: const Color(0xFF7C3AED),
              bg: const Color(0xFFF3E8FF),
              onPressed: () => onStatusChange(OrderStatus.outForDelivery),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _miniActionBtn(
              label: 'Cancel',
              color: AppColors.error,
              bg: AppColors.errorBg,
              onPressed: () => onStatusChange(OrderStatus.canceled),
            ),
          ),
        ],
      );
    }

    if (order.status == OrderStatus.outForDelivery) {
      return _miniActionBtn(
        label: 'Mark Delivered',
        color: AppColors.success,
        bg: AppColors.successBg,
        onPressed: () => onStatusChange(OrderStatus.delivered),
      );
    }

    if (order.status.isDeliveredOrCompleted && onRequestReturn != null) {
      return _miniActionBtn(
        label: 'Return',
        icon: Icons.assignment_return_outlined,
        color: const Color(0xFFB45309),
        bg: AppColors.warningBg,
        onPressed: onRequestReturn!,
      );
    }

    return const SizedBox.shrink();
  }

  Widget _miniActionBtn({
    required String label,
    required Color color,
    required Color bg,
    required VoidCallback onPressed,
    IconData? icon,
  }) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(AppRadii.md),
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label,
                style: AppTypography.captionBold.copyWith(
                  color: color,
                  fontSize: 11.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
