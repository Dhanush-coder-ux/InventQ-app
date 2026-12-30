import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../data/models/dashboard_models.dart';
import 'kpi_breakdown_sheet.dart';
import 'profit_breakdown_sheet.dart';

/// Exact React `AnalyticDashboard.tsx` Row 2 Profitability & Quick Stats cards.
class ProfitabilityQuickStatsCard extends StatelessWidget {
  final DashboardKpis kpis;

  const ProfitabilityQuickStatsCard({super.key, required this.kpis});

  static const Color _borderColor = Color(0xFFE5EAF0);
  static const Color _titleColor = Color(0xFF27364B);
  static const Color _mutedColor = Color(0xFF74839A);
  static const Color _lossRed = Color(0xFFDC6464);
  static const Color _positiveGreen = Color(0xFF0D9F6E);

  String _signedInr(double value) {
    if (value < 0) return '₹-${value.abs().toStringAsFixed(2)}';
    return CurrencyFormatter.format(value);
  }

  @override
  Widget build(BuildContext context) {
    final margin = kpis.profitMarginPct;
    final isProfitable = kpis.totalProfit >= 0;
    final progressValue = (margin.abs() / 100.0).clamp(0.0, 1.0);
    // Exact React formula: totalReturnsCount = fullyReturnedOrdersCount + partiallyReturnedOrdersCount
    final returnsCount =
        kpis.fullyReturnedOrdersCount + kpis.partiallyReturnedOrdersCount;

    return Column(
      children: [
        // Profitability Card
        Container(
          width: double.infinity,
          padding: AppSpacing.cardPadding,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(color: _borderColor),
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
                        color: _titleColor,
                      ),
                    ),
                  ),
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF2E8),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: const Icon(
                      Icons.trending_up_rounded,
                      size: 16,
                      color: Color(0xFF286038),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                kpis.isGstRegistered ? 'Net Margin' : 'Profit Margin',
                style: AppTypography.caption.copyWith(color: _mutedColor),
              ),
              const SizedBox(height: 4),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    '${margin.toStringAsFixed(2)}%',
                    style: AppTypography.monoBold.copyWith(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: isProfitable ? _positiveGreen : _lossRed,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: isProfitable
                          ? const Color(0xFFECFDF5)
                          : const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isProfitable ? 'Profitable' : 'Loss',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: isProfitable ? _positiveGreen : _lossRed,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
                child: LinearProgressIndicator(
                  value: progressValue,
                  minHeight: 7,
                  backgroundColor: isProfitable
                      ? const Color(0xFFEAF2E8)
                      : const Color(0xFFFEF2F2),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isProfitable ? const Color(0xFF286038) : _lossRed,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    '0%',
                    style: TextStyle(fontSize: 10.5, color: _mutedColor),
                  ),
                  Text(
                    'Margin: ${margin.toStringAsFixed(2)}%',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: _mutedColor,
                    ),
                  ),
                  const Text(
                    '100%',
                    style: TextStyle(fontSize: 10.5, color: _mutedColor),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),

        // Quick Stats 2x2 Grid with (i) breakdown sheets matching React
        Container(
          width: double.infinity,
          padding: AppSpacing.cardPadding,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(color: _borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Quick Stats',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                  color: _mutedColor,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _QuickStatTile(
                      label: 'Orders',
                      value: '${kpis.totalOrders}',
                      onInfoTap: () => KpiBreakdownSheet.showOrders(context, kpis),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _QuickStatTile(
                      label: isProfitable ? 'Profit' : 'Loss',
                      value: _signedInr(kpis.totalProfit),
                      valueColor: isProfitable ? _positiveGreen : _lossRed,
                      onInfoTap: () => ProfitBreakdownSheet.show(context, kpis),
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
                      value: CurrencyFormatter.format(kpis.averageOrderValue),
                      onInfoTap: () => KpiBreakdownSheet.showRevenue(context, kpis),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _QuickStatTile(
                      label: 'Returns',
                      value: '$returnsCount',
                      valueColor: returnsCount > 0
                          ? const Color(0xFFE11D48)
                          : _titleColor,
                      onInfoTap: () => KpiBreakdownSheet.showOrders(context, kpis),
                    ),
                  ),
                ],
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
  final VoidCallback onInfoTap;

  const _QuickStatTile({
    required this.label,
    required this.value,
    this.valueColor,
    required this.onInfoTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onInfoTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F9FA),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE5EAF0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption.copyWith(
                      color: const Color(0xFF74839A),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const Icon(
                  Icons.info_outline_rounded,
                  size: 13.5,
                  color: Color(0xFF74839A),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.monoBold.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: valueColor ?? const Color(0xFF27364B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
