import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_card.dart';

class SalesKpiCarousel extends StatelessWidget {
  final Map<String, dynamic> kpis;

  const SalesKpiCarousel({super.key, required this.kpis});

  @override
  Widget build(BuildContext context) {
    final revenue = (kpis['total_revenue'] as num?)?.toDouble() ?? 0.0;
    final offline = (kpis['offline_orders'] as num?)?.toInt() ?? 0;
    final online = (kpis['online_orders'] as num?)?.toInt() ?? 0;
    final aov = (kpis['average_order_value'] as num?)?.toDouble() ?? 0.0;
    final discount = (kpis['total_discount_given'] as num?)?.toDouble() ?? 0.0;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          _kpiCard(
            title: 'TOTAL REVENUE',
            value: '₹${revenue.toStringAsFixed(0)}',
            subtitle: '${offline + online} completed orders',
            icon: Icons.trending_up,
            color: AppColors.primary,
          ),
          const SizedBox(width: 10),
          _kpiCard(
            title: 'OFFLINE ORDERS',
            value: '$offline',
            subtitle: 'Offline Billing checkout',
            icon: Icons.storefront_outlined,
            color: AppColors.info,
          ),
          const SizedBox(width: 10),
          _kpiCard(
            title: 'ONLINE ORDERS',
            value: '$online',
            subtitle: 'Digital store delivery',
            icon: Icons.language,
            color: AppColors.bluePrimary,
          ),
          const SizedBox(width: 10),
          _kpiCard(
            title: 'AVERAGE ORDER',
            value: '₹${aov.toStringAsFixed(0)}',
            subtitle: 'Revenue per transaction',
            icon: Icons.bar_chart,
            color: AppColors.warning,
          ),
          const SizedBox(width: 10),
          _kpiCard(
            title: 'TOTAL SAVINGS',
            value: '₹${discount.toStringAsFixed(0)}',
            subtitle: 'Discounts given to buyers',
            icon: Icons.local_offer_outlined,
            color: AppColors.success,
          ),
        ],
      ),
    );
  }

  Widget _kpiCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return SizedBox(
      width: 155,
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption.copyWith(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(icon, size: 16, color: color),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: AppTypography.monoBold.copyWith(fontSize: 18, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: AppTypography.caption.copyWith(fontSize: 9, color: AppColors.textMuted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
