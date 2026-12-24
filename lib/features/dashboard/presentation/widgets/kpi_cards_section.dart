import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/stat_card.dart';
import '../../data/models/dashboard_models.dart';
import 'kpi_breakdown_sheet.dart';
import 'profit_breakdown_sheet.dart';

/// Top KPI statistics cards matching React `AnalyticDashboard.tsx`.
/// Every card includes a tap-to-open info icon `(i)` displaying the exact
/// React `CardInfoPopover` breakdown in a mobile bottom sheet.
class KpiCardsSection extends StatelessWidget {
  final DashboardKpis kpis;

  const KpiCardsSection({super.key, required this.kpis});

  Widget _withInfoButton({
    required Widget child,
    required VoidCallback onInfoTap,
    required String tooltip,
  }) {
    return Stack(
      children: [
        child,
        Positioned(
          top: 4,
          right: 4,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onInfoTap,
              borderRadius: BorderRadius.circular(14),
              child: Tooltip(
                message: tooltip,
                child: const Padding(
                  padding: EdgeInsets.all(5),
                  child: Icon(
                    Icons.info_outline_rounded,
                    size: 15,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isProfitable = kpis.totalProfit >= 0;
    final margin = kpis.profitMarginPct;

    final netPurchaseCard = _withInfoButton(
      tooltip: 'Procurement Breakdown',
      onInfoTap: () => KpiBreakdownSheet.showPurchase(context, kpis),
      child: InkWell(
        onTap: () => context.push('/purchases'),
        borderRadius: BorderRadius.circular(AppRadii.card),
        child: StatCard(
          title: 'NET PURCHASE',
          value: CurrencyFormatter.format(kpis.displayedPurchase),
          icon: Icons.shopping_cart_outlined,
          iconColor: AppColors.info,
          iconBgColor: AppColors.infoBg,
          subtitle:
              '${kpis.totalPurchaseCount} buys (${kpis.totalPurchaseStocks} stocks) · Due ${CurrencyFormatter.formatShort(kpis.supplierPayables)}'
              '${kpis.totalPurchaseReturns > 0 ? ' · Ret -${CurrencyFormatter.formatShort(kpis.totalPurchaseReturns)}' : ''}',
        ),
      ),
    );

    final netRevenueCard = _withInfoButton(
      tooltip: 'Revenue Breakdown',
      onInfoTap: () => KpiBreakdownSheet.showRevenue(context, kpis),
      child: InkWell(
        onTap: () => KpiBreakdownSheet.showRevenue(context, kpis),
        borderRadius: BorderRadius.circular(AppRadii.card),
        child: StatCard(
          title: 'NET REVENUE',
          value: CurrencyFormatter.format(kpis.displayedRevenue),
          icon: Icons.currency_rupee_rounded,
          iconColor: AppColors.primary,
          iconBgColor: AppColors.primarySubtle,
          trendText: kpis.revenueGrowth == 0
              ? null
              : '${kpis.revenueGrowth > 0 ? '+' : ''}${kpis.revenueGrowth}%',
          isTrendPositive: kpis.revenueGrowth >= 0,
          subtitle:
              'Rec ${CurrencyFormatter.formatShort(kpis.receivedAmount)} · Due ${CurrencyFormatter.formatShort(kpis.customerReceivables)}'
              '${kpis.totalReturnsRefunds > 0 ? ' · Ret -${CurrencyFormatter.formatShort(kpis.totalReturnsRefunds)}' : ''}',
        ),
      ),
    );

    final netProfitCard = _withInfoButton(
      tooltip: 'Profit Breakdown',
      onInfoTap: () => ProfitBreakdownSheet.show(context, kpis),
      child: InkWell(
        onTap: () => ProfitBreakdownSheet.show(context, kpis),
        borderRadius: BorderRadius.circular(AppRadii.card),
        child: StatCard(
          title: kpis.isGstRegistered ? 'NET PROFIT' : 'TOTAL PROFIT',
          value: CurrencyFormatter.format(kpis.totalProfit),
          icon: Icons.trending_up_rounded,
          iconColor: isProfitable ? AppColors.accentGold : AppColors.error,
          iconBgColor: isProfitable
              ? const Color(0xFFFEF9C3)
              : AppColors.errorBg,
          trendText: kpis.profitGrowth == 0
              ? null
              : '${kpis.profitGrowth > 0 ? '+' : ''}${kpis.profitGrowth}%',
          isTrendPositive: kpis.profitGrowth >= 0,
          subtitle:
              '${isProfitable ? 'Profitable' : 'Loss'} · Margin: ${margin.toStringAsFixed(1)}%'
              '${kpis.salesReturnedProfit > 0 ? ' · Ret -${CurrencyFormatter.formatShort(kpis.salesReturnedProfit)}' : ''}'
              ' · Breakdown ›',
        ),
      ),
    );

    final totalOrdersCard = _withInfoButton(
      tooltip: 'Orders Breakdown',
      onInfoTap: () => KpiBreakdownSheet.showOrders(context, kpis),
      child: InkWell(
        onTap: () => KpiBreakdownSheet.showOrders(context, kpis),
        borderRadius: BorderRadius.circular(AppRadii.card),
        child: StatCard(
          title: 'TOTAL ORDERS',
          value: kpis.totalOrders.toString(),
          icon: Icons.shopping_bag_outlined,
          iconColor: AppColors.accentTeal,
          iconBgColor: const Color(0xFFE6FFFA),
          trendText: kpis.ordersGrowth == 0
              ? null
              : '${kpis.ordersGrowth > 0 ? '+' : ''}${kpis.ordersGrowth}%',
          isTrendPositive: kpis.ordersGrowth >= 0,
          subtitle: kpis.fullyReturnedOrdersCount > 0
              ? '${kpis.totalOrders} active (${kpis.fullyReturnedOrdersCount} returned)'
              : 'Avg: ${CurrencyFormatter.format(kpis.averageOrderValue)}',
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Row 1: Net Purchase & Net Revenue
        Row(
          children: [
            Expanded(child: netPurchaseCard),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: netRevenueCard),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),

        // Row 2: Net Profit & (GST Payable if GST-registered else Total Orders)
        if (kpis.isGstRegistered) ...[
          Row(
            children: [
              Expanded(child: netProfitCard),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _withInfoButton(
                  tooltip: 'GST Payable Breakdown',
                  onInfoTap: () => KpiBreakdownSheet.showGst(context, kpis),
                  child: InkWell(
                    onTap: () => KpiBreakdownSheet.showGst(context, kpis),
                    borderRadius: BorderRadius.circular(AppRadii.card),
                    child: StatCard(
                      title: kpis.itcSurplus > 0 && kpis.netGstPayable == 0
                          ? 'ITC SURPLUS'
                          : 'GST PAYABLE',
                      value: CurrencyFormatter.format(
                        kpis.itcSurplus > 0 && kpis.netGstPayable == 0
                            ? kpis.itcSurplus
                            : kpis.netGstPayable,
                      ),
                      icon: Icons.account_balance_outlined,
                      iconColor:
                          kpis.itcSurplus > 0 && kpis.netGstPayable == 0
                              ? AppColors.primary
                              : AppColors.warning,
                      iconBgColor:
                          kpis.itcSurplus > 0 && kpis.netGstPayable == 0
                              ? AppColors.primarySubtle
                              : AppColors.warningBg,
                      subtitle:
                          'Out ${CurrencyFormatter.formatShort(kpis.outputGstAmount)} · ITC ${CurrencyFormatter.formatShort(kpis.inputTaxCredit)}',
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          totalOrdersCard,
        ] else
          Row(
            children: [
              Expanded(child: netProfitCard),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: totalOrdersCard),
            ],
          ),
      ],
    );
  }
}
