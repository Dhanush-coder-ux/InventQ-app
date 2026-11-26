import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/app_spacing.dart';

enum AppBadgeType {
  purchase,
  sales,
  salesReturn,
  purchaseReturn,
  stockOpening,
  stockAdjustment,
  success,
  warning,
  error,
  info,
  neutral,
}

typedef BadgeVariant = AppBadgeType;

class AppBadge extends StatelessWidget {
  final String label;
  final AppBadgeType type;
  final bool showDot;

  const AppBadge({
    super.key,
    required this.label,
    AppBadgeType? type,
    AppBadgeType? variant,
    this.showDot = true,
  }) : type = variant ?? type ?? AppBadgeType.neutral;

  @override
  Widget build(BuildContext context) {
    final colors = _getColors();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: colors.bg,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: colors.border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: colors.dot,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(
                color: colors.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  ({Color bg, Color border, Color text, Color dot}) _getColors() {
    switch (type) {
      case AppBadgeType.purchase:
        return (
          bg: AppColors.txPurchaseBg,
          border: AppColors.txPurchaseBorder,
          text: AppColors.txPurchaseText,
          dot: AppColors.txPurchaseDot,
        );
      case AppBadgeType.sales:
        return (
          bg: AppColors.txSalesBg,
          border: AppColors.txSalesBorder,
          text: AppColors.txSalesText,
          dot: AppColors.txSalesDot,
        );
      case AppBadgeType.salesReturn:
        return (
          bg: AppColors.txSalesReturnBg,
          border: AppColors.txSalesReturnBorder,
          text: AppColors.txSalesReturnText,
          dot: AppColors.txSalesReturnDot,
        );
      case AppBadgeType.purchaseReturn:
        return (
          bg: AppColors.txPurchaseReturnBg,
          border: AppColors.txPurchaseReturnBorder,
          text: AppColors.txPurchaseReturnText,
          dot: AppColors.txPurchaseReturnDot,
        );
      case AppBadgeType.stockOpening:
        return (
          bg: AppColors.txOpeningBg,
          border: AppColors.txOpeningBorder,
          text: AppColors.txOpeningText,
          dot: AppColors.txOpeningDot,
        );
      case AppBadgeType.stockAdjustment:
        return (
          bg: AppColors.txAdjustmentBg,
          border: AppColors.txAdjustmentBorder,
          text: AppColors.txAdjustmentText,
          dot: AppColors.txAdjustmentDot,
        );
      case AppBadgeType.success:
        return (
          bg: AppColors.successBg,
          border: AppColors.success.withValues(alpha: 0.3),
          text: AppColors.success,
          dot: AppColors.success,
        );
      case AppBadgeType.warning:
        return (
          bg: AppColors.warningBg,
          border: AppColors.warning.withValues(alpha: 0.3),
          text: AppColors.warning,
          dot: AppColors.warning,
        );
      case AppBadgeType.error:
        return (
          bg: AppColors.errorBg,
          border: AppColors.error.withValues(alpha: 0.3),
          text: AppColors.error,
          dot: AppColors.error,
        );
      case AppBadgeType.info:
        return (
          bg: AppColors.infoBg,
          border: AppColors.info.withValues(alpha: 0.3),
          text: AppColors.info,
          dot: AppColors.info,
        );
      case AppBadgeType.neutral:
        return (
          bg: AppColors.surfaceMuted,
          border: AppColors.border,
          text: AppColors.textSecondary,
          dot: AppColors.textMuted,
        );
    }
  }
}
