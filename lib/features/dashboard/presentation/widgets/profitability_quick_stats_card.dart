import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../data/models/dashboard_models.dart';

/// Displays React AnalyticDashboard Row 2's Profitability & Quick Stats cards.
class ProfitabilityQuickStatsCard extends StatelessWidget {
  final DashboardKpis kpis;

  const ProfitabilityQuickStatsCard({super.key, required this.kpis});

  @override
  Widget build(BuildContext context) {
    final margin = kpis.profitMarginPct;
    final isProfitable = kpis.totalProfit >= 0;
    final progressValue = (margin / 100.0).clamp(0.0, 1.0);
    final returnsCount =
        (kpis.fullyReturnedOrdersCount + kpis.partiallyReturnedOrdersCount) > 0
        ? (kpis.fullyReturnedOrdersCount + kpis.partiallyReturnedOrdersCount)
        : kpis.returnedOrdersCount;

    return Column(
      children: [
        // Profitability Card
        Container(
          width: double.infinity,
          padding: AppSpacing.cardPadding,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(color: AppColors.borderLight),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'Profitability',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.h4.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isProfitable
                          ? AppColors.primarySubtle
                          : AppColors.errorBg,
                      borderRadius: BorderRadius.circular(
                        AppSpacing.radiusFull,
                      ),
                    ),
                    child: Text(
                      isProfitable ? 'Profitable' : 'Loss',
                      style: AppTypography.captionBold.copyWith(
                        color: isProfitable
                            ? AppColors.primary
                            : AppColors.error,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    kpis.isGstRegistered ? 'Net Margin' : 'Profit Margin',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    '${margin.toStringAsFixed(1)}%',
                    style: AppTypography.monoBold.copyWith(
                      fontSize: 15,
                      color: isProfitable ? AppColors.primary : AppColors.error,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
                child: LinearProgressIndicator(
                  value: progressValue,
                  minHeight: 7,
                  backgroundColor: AppColors.surfaceSubtle,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isProfitable ? AppColors.primary : AppColors.error,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),

        // Quick Stats 2x2 Grid
        Container(
          width: double.infinity,
          padding: AppSpacing.cardPadding,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(color: AppColors.borderLight),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Quick Stats',
                style: AppTypography.h4.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _QuickStatTile(
                      label: 'Orders',
                      value: '${kpis.totalOrders}',
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _QuickStatTile(
                      label: isProfitable ? 'Profit' : 'Loss',
                      value: CurrencyFormatter.formatShort(kpis.totalProfit),
                      valueColor: isProfitable
                          ? AppColors.primary
                          : AppColors.error,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: _QuickStatTile(
                      label: 'AOV',
                      value: CurrencyFormatter.formatShort(
                        kpis.averageOrderValue,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _QuickStatTile(
                      label: 'Returns',
                      value: '$returnsCount',
                      valueColor: returnsCount > 0
                          ? AppColors.warning
                          : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                width: double.infinity,
                child: _QuickStatTile(
                  label: 'Exchanges',
                  value: '${kpis.exchangedOrdersCount}',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickStatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _QuickStatTile({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.caption.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.monoBold.copyWith(
              fontSize: 14,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
