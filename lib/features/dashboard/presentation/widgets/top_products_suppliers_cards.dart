import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/dashboard_models.dart';

const Color _borderColor = Color(0xFFE5EAF0);
const Color _titleColor = Color(0xFF27364B);
const Color _mutedColor = Color(0xFF74839A);
const Color _barTrack = Color(0xFFEAF2E8);
const Color _barFill = Color(0xFF286038);
const Color _profitColor = Color(0xFF0D9F6E);
const Color _rankBg = Color(0xFFF1F4F7);

/// Exact React `AnalyticDashboard.tsx` Row 3 "Top Selling Products" card.
class TopSellingProductsCard extends StatelessWidget {
  final List<TopProductItem> topProducts;
  final DashboardKpis kpis;

  const TopSellingProductsCard({
    super.key,
    required this.topProducts,
    required this.kpis,
  });

  @override
  Widget build(BuildContext context) {
    final top = topProducts.take(5).toList();
    final maxQty = top.isNotEmpty
        ? top.map((p) => p.unitsSold).reduce((a, b) => a > b ? a : b)
        : 1;

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _borderColor)),
            ),
            child: Text(
              'Top Selling Products',
              style: AppTypography.h4.copyWith(
                color: _titleColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                if (top.isEmpty)
                  SizedBox(
                    height: 150,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.inventory_2_outlined,
                            size: 26,
                            color: _mutedColor.withValues(alpha: 0.6),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'No sales recorded yet',
                            style: AppTypography.caption.copyWith(
                              color: _titleColor,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Products will appear here once they are sold',
                            style: AppTypography.caption.copyWith(
                              color: _mutedColor,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...top.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final p = entry.value;
                    final fraction = maxQty > 0
                        ? (p.unitsSold / maxQty).clamp(0.05, 1.0)
                        : 0.05;
                    return InkWell(
                      onTap: p.id.isNotEmpty
                          ? () => context.push('/products/${p.id}')
                          : null,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 7,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _rankBg,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '#${idx + 1}',
                                style: AppTypography.caption.copyWith(
                                  color: _mutedColor,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.caption.copyWith(
                                      color: _titleColor,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: LinearProgressIndicator(
                                      value: fraction,
                                      minHeight: 6,
                                      backgroundColor: _barTrack,
                                      valueColor:
                                          const AlwaysStoppedAnimation<Color>(
                                            _barFill,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  CurrencyFormatter.format(p.revenue),
                                  style: AppTypography.caption.copyWith(
                                    color: _titleColor,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.inventory_2_outlined,
                                      size: 11,
                                      color: _mutedColor,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      '${p.unitsSold}${p.unit.isNotEmpty ? ' ${p.unit}' : ''} sold',
                                      style: AppTypography.caption.copyWith(
                                        color: _mutedColor,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                    Text(
                                      ' · ',
                                      style: AppTypography.caption.copyWith(
                                        color: const Color(0xFFD1D9E2),
                                        fontSize: 10.5,
                                      ),
                                    ),
                                    Text(
                                      p.profit < 0
                                          ? '-${CurrencyFormatter.format(p.profit.abs())}'
                                          : '+${CurrencyFormatter.format(p.profit)}',
                                      style: AppTypography.caption.copyWith(
                                        color: p.profit < 0
                                            ? const Color(0xFFDC6464)
                                            : _profitColor,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),

                // Bottom 3 quick stats matching React Row 3
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  padding: const EdgeInsets.only(top: 12),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: _borderColor)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _miniStat(
                          Icons.bar_chart_rounded,
                          _barFill,
                          '${kpis.profitMarginPct.toStringAsFixed(1)}%',
                          'NET MARGIN',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _miniStat(
                          Icons.shopping_cart_outlined,
                          _mutedColor,
                          '${kpis.totalOrders}',
                          'TOTAL ORDERS',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _miniStat(
                          Icons.trending_up_rounded,
                          _profitColor,
                          CurrencyFormatter.format(kpis.averageOrderValue),
                          'AOV',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniStat(IconData icon, Color iconColor, String value, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F9FA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        children: [
          Icon(icon, size: 15, color: iconColor),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.caption.copyWith(
              color: _titleColor,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _mutedColor,
              fontSize: 9.5,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}

/// Exact React `AnalyticDashboard.tsx` Row 4 "Top Suppliers by Purchase" card.
class TopSuppliersCard extends StatelessWidget {
  final List<TopSupplierItem> topSuppliers;

  const TopSuppliersCard({super.key, required this.topSuppliers});

  @override
  Widget build(BuildContext context) {
    final top = topSuppliers.take(5).toList();
    final maxVolume = top.isNotEmpty
        ? top.map((s) => s.totalVolume).reduce((a, b) => a > b ? a : b)
        : 1.0;

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _borderColor)),
            ),
            child: Text(
              'Top Suppliers by Purchase',
              style: AppTypography.h4.copyWith(
                color: _titleColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (top.isEmpty)
            SizedBox(
              height: 140,
              width: double.infinity,
              child: Center(
                child: Text(
                  'No supplier data for this period',
                  style: AppTypography.caption.copyWith(
                    color: _mutedColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: top.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final s = entry.value;
                  final fraction = maxVolume > 0
                      ? (s.totalVolume / maxVolume).clamp(0.05, 1.0)
                      : 0.05;
                  return InkWell(
                    onTap: s.id.isNotEmpty
                        ? () => context.push('/suppliers/${s.id}')
                        : null,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 7,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _rankBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '#${idx + 1}',
                              style: AppTypography.caption.copyWith(
                                color: _mutedColor,
                                fontWeight: FontWeight.w600,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.caption.copyWith(
                                    color: _titleColor,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    value: fraction,
                                    minHeight: 6,
                                    backgroundColor: _barTrack,
                                    valueColor:
                                        const AlwaysStoppedAnimation<Color>(
                                          _barFill,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            fit: FlexFit.loose,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  CurrencyFormatter.format(s.totalVolume),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.caption.copyWith(
                                    color: _titleColor,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  s.pendingDues > 0
                                      ? '${s.purchasesCount} buys · Due ${CurrencyFormatter.formatShort(s.pendingDues)}'
                                      : '${s.purchasesCount} buys · Settled',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.caption.copyWith(
                                    color: s.pendingDues > 0
                                        ? const Color(0xFFD69A35)
                                        : _profitColor,
                                    fontWeight: FontWeight.w500,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}
