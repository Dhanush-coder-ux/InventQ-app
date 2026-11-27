import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/dashboard_models.dart';

/// Matches React `ProfitBreakdownModal.tsx` — shows Gross Sales, Returns,
/// COGS, Output GST, Input Tax Credit (ITC), Transport Freight & Net Profit.
class ProfitBreakdownSheet extends StatelessWidget {
  final DashboardKpis kpis;

  const ProfitBreakdownSheet({
    super.key,
    required this.kpis,
  });

  static Future<void> show(BuildContext context, DashboardKpis kpis) {
    return AppBottomSheet.show(
      context: context,
      title: 'Profit & Tax Breakdown',
      child: ProfitBreakdownSheet(kpis: kpis),
    );
  }

  @override
  Widget build(BuildContext context) {
    final denom = kpis.netRevenue > 0 ? kpis.netRevenue : 1.0;
    final netMarginPct = (kpis.totalProfit / denom) * 100;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Revenue & COGS', style: AppTypography.h4),
                const SizedBox(height: AppSpacing.sm),
                _line('Gross Sales Billing', kpis.grossSales),
                if (kpis.totalReturnsRefunds > 0)
                  _line(
                    'Less: Returns & Refunds',
                    -kpis.totalReturnsRefunds,
                    color: AppColors.error,
                  ),
                _line(
                  kpis.isGstRegistered
                      ? 'Net Realized Revenue (Excl. GST)'
                      : 'Net Realized Revenue',
                  kpis.netRevenue,
                  bold: true,
                ),
                const Divider(height: 16),
                _line(
                  'Less: Cost of Goods Sold (COGS)',
                  -kpis.totalCostOfGoods,
                  color: AppColors.textSecondary,
                ),
                _line(
                  'Gross Profit',
                  kpis.grossProfit,
                  bold: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  kpis.isGstRegistered
                      ? 'GST Reconciliation & Freight'
                      : 'Logistics & Deductions',
                  style: AppTypography.h4,
                ),
                const SizedBox(height: AppSpacing.sm),
                if (kpis.isGstRegistered) ...[
                  _line(
                    'Less: Output GST Collected',
                    -kpis.outputGstAmount,
                    color: AppColors.error,
                  ),
                  _line(
                    'Add: Input Tax Credit (ITC)',
                    kpis.inputTaxCredit,
                    color: AppColors.primary,
                  ),
                  _line(
                    kpis.itcSurplus > 0 && kpis.netGstPayable == 0
                        ? 'Net ITC Surplus'
                        : 'Net GST Payable',
                    kpis.itcSurplus > 0 && kpis.netGstPayable == 0
                        ? kpis.itcSurplus
                        : kpis.netGstPayable,
                    color: kpis.itcSurplus > 0 && kpis.netGstPayable == 0
                        ? AppColors.primary
                        : AppColors.warning,
                  ),
                  const Divider(height: 16),
                ],
                _line(
                  'Less: Transport & Freight Charges',
                  -kpis.transportCharges,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: kpis.totalProfit >= 0
                  ? AppColors.primaryLighter
                  : AppColors.errorBg,
              borderRadius: BorderRadius.circular(AppRadii.card),
              border: Border.all(
                color: kpis.totalProfit >= 0
                    ? AppColors.primaryLight
                    : AppColors.error.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Net Realized Profit', style: AppTypography.h4),
                      Text(
                        'Effective Margin: ${netMarginPct.toStringAsFixed(1)}%',
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                ),
                Text(
                  CurrencyFormatter.format(kpis.totalProfit),
                  style: AppTypography.h2.copyWith(
                    color: kpis.totalProfit >= 0
                        ? AppColors.primaryDark
                        : AppColors.error,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _line(
    String label,
    double amount, {
    bool bold = false,
    Color? color,
  }) {
    final prefix = amount < 0 ? '-' : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: bold ? AppTypography.captionBold : AppTypography.bodySmall,
            ),
          ),
          Text(
            '$prefix${CurrencyFormatter.format(amount.abs())}',
            style: AppTypography.monoBold.copyWith(
              fontSize: 12.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: color ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
