import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/stat_card.dart';
import '../../data/models/dashboard_models.dart';

class KpiCardsSection extends StatelessWidget {
  final DashboardKpis kpis;

  const KpiCardsSection({
    super.key,
    required this.kpis,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Primary Highlights: Net Revenue & Total Profit
        Row(
          children: [
            Expanded(
              child: StatCard(
                title: 'NET REVENUE',
                value: CurrencyFormatter.format(kpis.netRevenue),
                icon: Icons.currency_rupee_rounded,
                iconColor: AppColors.primary,
                iconBgColor: AppColors.primarySubtle,
                trendText: '${kpis.revenueGrowth >= 0 ? '+' : ''}${kpis.revenueGrowth}%',
                isTrendPositive: kpis.revenueGrowth >= 0,
                subtitle: 'After discounts & refunds',
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: StatCard(
                title: 'TOTAL PROFIT',
                value: CurrencyFormatter.format(kpis.totalProfit),
                icon: Icons.trending_up_rounded,
                iconColor: AppColors.accentGold,
                iconBgColor: const Color(0xFFFEF9C3),
                trendText: '${kpis.profitGrowth >= 0 ? '+' : ''}${kpis.profitGrowth}%',
                isTrendPositive: kpis.profitGrowth >= 0,
                subtitle: 'Margin: ${((kpis.totalProfit / (kpis.netRevenue > 0 ? kpis.netRevenue : 1)) * 100).toStringAsFixed(1)}%',
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),

        // Secondary Row: Gross Sales & Total Orders
        Row(
          children: [
            Expanded(
              child: StatCard(
                title: 'GROSS SALES',
                value: CurrencyFormatter.format(kpis.grossSales),
                icon: Icons.receipt_long_outlined,
                iconColor: AppColors.info,
                iconBgColor: AppColors.infoBg,
                subtitle: 'Pre-discount billing',
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: StatCard(
                title: 'TOTAL ORDERS',
                value: kpis.totalOrders.toString(),
                icon: Icons.shopping_bag_outlined,
                iconColor: AppColors.accentTeal,
                iconBgColor: const Color(0xFFE6FFFA),
                trendText: '${kpis.ordersGrowth >= 0 ? '+' : ''}${kpis.ordersGrowth}%',
                isTrendPositive: kpis.ordersGrowth >= 0,
                subtitle: 'Avg: ${CurrencyFormatter.format(kpis.averageOrderValue)}',
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),

        // Third Row: Offline POS vs Online Marketplace Sales Breakdown
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(color: AppColors.borderLight),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Channel Sales',
                    style: AppTypography.captionBold.copyWith(color: AppColors.textPrimary),
                  ),
                  Flexible(
                    child: Text(
                      'In-Store POS vs Online',
                      style: AppTypography.caption.copyWith(color: AppColors.textTertiary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  // Offline Card
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.point_of_sale_rounded, size: 14, color: AppColors.primary),
                              const SizedBox(width: 4),
                              Text(
                                'In-Store POS',
                                style: AppTypography.captionBold.copyWith(color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            CurrencyFormatter.formatShort(kpis.offlineSalesAmount),
                            style: AppTypography.monoBold.copyWith(fontSize: 14),
                          ),
                          Text(
                            '${kpis.offlineOrdersCount} orders',
                            style: AppTypography.caption.copyWith(color: AppColors.textTertiary),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),

                  // Online Card
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.shopping_cart_checkout_rounded, size: 14, color: AppColors.accentTeal),
                              const SizedBox(width: 4),
                              Text(
                                'Online App',
                                style: AppTypography.captionBold.copyWith(color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            CurrencyFormatter.formatShort(kpis.onlineSalesAmount),
                            style: AppTypography.monoBold.copyWith(fontSize: 14),
                          ),
                          Text(
                            '${kpis.onlineOrdersCount} orders',
                            style: AppTypography.caption.copyWith(color: AppColors.textTertiary),
                          ),
                        ],
                      ),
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
