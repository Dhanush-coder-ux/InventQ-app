import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../data/models/dashboard_models.dart';
import 'kpi_breakdown_sheet.dart';
import 'profit_breakdown_sheet.dart';

/// Exact React `AnalyticDashboard.tsx` Row 1 KPI cards with every sub-row,
/// colored dot indicator, status pill, period footer, 2-decimal precision,
/// and tap-to-open `(i)` breakdown sheets.
class KpiCardsSection extends StatelessWidget {
  final DashboardKpis kpis;
  final DashboardPeriod period;

  const KpiCardsSection({
    super.key,
    required this.kpis,
    this.period = DashboardPeriod.month,
  });

  static const Color _borderColor = Color(0xFFE5EAF0);
  static const Color _titleColor = Color(0xFF27364B);
  static const Color _mutedColor = Color(0xFF74839A);
  static const Color _positiveGreen = Color(0xFF0D9F6E);
  static const Color _warningAmber = Color(0xFFD97706);
  static const Color _gold = Color(0xFFD69A35);
  static const Color _lossRed = Color(0xFFDC6464);

  String _signedInr(double value) {
    if (value < 0) return '₹-${value.abs().toStringAsFixed(2)}';
    return CurrencyFormatter.format(value);
  }

  Widget _dotRow({
    Color? dotColor,
    required String label,
    required String value,
    Color? valueColor,
    bool uppercaseLabel = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (dotColor != null) ...[
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    uppercaseLabel ? label.toUpperCase() : label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: uppercaseLabel ? 10.5 : 11.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: uppercaseLabel ? 0.3 : 0,
                      color: _mutedColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            value,
            style: AppTypography.monoBold.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: valueColor ?? _titleColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard({
    required BuildContext context,
    required String title,
    required String subtitle,
    required String value,
    Color? valueColor,
    Widget? valueTrailing,
    String? extraNote,
    Color? extraNoteColor,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String tooltip,
    required VoidCallback onInfoTap,
    required VoidCallback onTap,
    required List<Widget> footerRows,
  }) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.card),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(color: _borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.4,
                                  color: _mutedColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            InkWell(
                              onTap: onInfoTap,
                              borderRadius: BorderRadius.circular(12),
                              child: Tooltip(
                                message: tooltip,
                                child: const Padding(
                                  padding: EdgeInsets.all(2),
                                  child: Icon(
                                    Icons.info_outline_rounded,
                                    size: 13.5,
                                    color: _mutedColor,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: _mutedColor,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: iconBg,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(icon, size: 17, color: iconColor),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.monoBold.copyWith(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: valueColor ?? _titleColor,
                      ),
                    ),
                  ),
                  if (valueTrailing != null) ...[
                    const SizedBox(width: 6),
                    valueTrailing,
                  ],
                ],
              ),
              if (extraNote != null) ...[
                const SizedBox(height: 3),
                Text(
                  extraNote,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: extraNoteColor ?? _mutedColor,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              const Divider(height: 1, color: _borderColor),
              const SizedBox(height: 4),
              ...footerRows,
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isProfitable = kpis.totalProfit >= 0;
    final margin = kpis.profitMarginPct;
    final isItcSurplus = kpis.itcSurplus > 0 && kpis.netGstPayable <= 0;

    final netPurchaseCard = _buildCard(
      context: context,
      title: 'NET PURCHASE',
      subtitle: kpis.isGstRegistered
          ? 'Procurement spend excl. GST'
          : 'Total procurement spend',
      value: CurrencyFormatter.format(kpis.displayedPurchase),
      icon: Icons.shopping_bag_outlined,
      iconColor: _titleColor,
      iconBg: const Color(0xFFF1F4F7),
      tooltip: 'Procurement Breakdown',
      onInfoTap: () => KpiBreakdownSheet.showPurchase(context, kpis),
      onTap: () => context.push('/purchases'),
      footerRows: [
        _dotRow(
          label: 'Purchases:',
          value: '${kpis.totalPurchaseCount} (${kpis.totalPurchaseStocks} stocks)',
          uppercaseLabel: true,
        ),
        _dotRow(
          label: 'Outstanding:',
          value: CurrencyFormatter.format(kpis.supplierPayables),
          valueColor: _gold,
          uppercaseLabel: true,
        ),
        _dotRow(
          dotColor: const Color(0xFFF43F5E),
          label: 'Returns',
          value: kpis.totalPurchaseReturns > 0
              ? '-${CurrencyFormatter.format(kpis.totalPurchaseReturns)}'
              : CurrencyFormatter.format(0),
          valueColor: kpis.totalPurchaseReturns > 0
              ? const Color(0xFFE11D48)
              : _mutedColor,
          uppercaseLabel: true,
        ),
        _dotRow(
          dotColor: const Color(0xFF94A3B8),
          label: 'Canceled',
          value: CurrencyFormatter.format(kpis.canceledPurchaseAmount),
          valueColor: kpis.canceledPurchaseAmount > 0 ? _titleColor : _mutedColor,
          uppercaseLabel: true,
        ),
      ],
    );

    final netRevenueCard = _buildCard(
      context: context,
      title: 'NET REVENUE',
      subtitle: kpis.isGstRegistered ? 'Taxable excl. GST' : 'Delivered sales',
      value: CurrencyFormatter.format(kpis.displayedRevenue),
      icon: Icons.currency_rupee_rounded,
      iconColor: const Color(0xFF286038),
      iconBg: const Color(0xFFEAF2E8),
      tooltip: 'Revenue Breakdown',
      onInfoTap: () => KpiBreakdownSheet.showRevenue(context, kpis),
      onTap: () => KpiBreakdownSheet.showRevenue(context, kpis),
      footerRows: [
        _dotRow(
          dotColor: _positiveGreen,
          label: 'Received',
          value: CurrencyFormatter.format(kpis.receivedAmount),
          valueColor: _positiveGreen,
        ),
        _dotRow(
          dotColor: _gold,
          label: 'Outstanding',
          value: CurrencyFormatter.format(kpis.customerReceivables),
          valueColor: _gold,
        ),
        _dotRow(
          dotColor: const Color(0xFFF43F5E),
          label: 'Returns',
          value: kpis.totalReturnsRefunds > 0
              ? '-${CurrencyFormatter.format(kpis.totalReturnsRefunds)}'
              : CurrencyFormatter.format(0),
          valueColor: kpis.totalReturnsRefunds > 0
              ? const Color(0xFFE11D48)
              : _mutedColor,
        ),
      ],
    );

    final netProfitCard = _buildCard(
      context: context,
      title: kpis.isGstRegistered ? 'NET PROFIT' : 'TOTAL PROFIT',
      subtitle: 'Net Realized Profit',
      value: _signedInr(kpis.totalProfit),
      valueColor: isProfitable ? _positiveGreen : _lossRed,
      valueTrailing: Icon(
        isProfitable ? Icons.north_east_rounded : Icons.south_east_rounded,
        size: 16,
        color: isProfitable ? _positiveGreen : _lossRed,
      ),
      icon: Icons.trending_up_rounded,
      iconColor: isProfitable ? _positiveGreen : _lossRed,
      iconBg: isProfitable ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
      tooltip: 'Profit Breakdown',
      onInfoTap: () => ProfitBreakdownSheet.show(context, kpis),
      onTap: () => ProfitBreakdownSheet.show(context, kpis),
      footerRows: [
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'STATUS:',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                  color: _mutedColor,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: isProfitable
                      ? const Color(0xFFECFDF5)
                      : const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isProfitable
                        ? const Color(0xFFA7F3D0)
                        : const Color(0xFFFECACA),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: isProfitable ? _positiveGreen : _lossRed,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isProfitable ? 'Profit' : 'Loss',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: isProfitable
                            ? const Color(0xFF047857)
                            : const Color(0xFFBE123C),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _dotRow(
          label: 'Net Margin:',
          value: '${margin.toStringAsFixed(1)}%',
          valueColor: isProfitable ? _positiveGreen : const Color(0xFFE11D48),
          uppercaseLabel: true,
        ),
      ],
    );

    final gstCard = _buildCard(
      context: context,
      title: 'GST PAYABLE',
      subtitle: 'Output GST − Input Tax Credit',
      value: CurrencyFormatter.format(
        isItcSurplus ? kpis.itcSurplus : kpis.netGstPayable,
      ),
      valueColor: isItcSurplus ? _positiveGreen : _warningAmber,
      extraNote: isItcSurplus
          ? 'Credit: ITC Surplus'
          : 'Liability: Net Tax Payable',
      extraNoteColor: isItcSurplus ? _positiveGreen : _warningAmber,
      icon: Icons.receipt_long_outlined,
      iconColor: isItcSurplus ? _positiveGreen : _warningAmber,
      iconBg: isItcSurplus ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
      tooltip: 'GST Payable Breakdown',
      onInfoTap: () => KpiBreakdownSheet.showGst(context, kpis),
      onTap: () => KpiBreakdownSheet.showGst(context, kpis),
      footerRows: [
        _dotRow(
          label: 'Period',
          value: period.label,
          uppercaseLabel: true,
        ),
      ],
    );

    final totalOrdersCard = _buildCard(
      context: context,
      title: 'TOTAL ORDERS',
      subtitle: period.label,
      value: '${kpis.totalOrders}',
      icon: Icons.shopping_cart_outlined,
      iconColor: _gold,
      iconBg: const Color(0xFFFFFBEB),
      tooltip: 'Orders Breakdown',
      onInfoTap: () => KpiBreakdownSheet.showOrders(context, kpis, period: period),
      onTap: () => KpiBreakdownSheet.showOrders(context, kpis, period: period),
      footerRows: [
        _dotRow(
          label: 'Period',
          value: period.label,
          uppercaseLabel: true,
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        netPurchaseCard,
        const SizedBox(height: AppSpacing.sm),
        netRevenueCard,
        const SizedBox(height: AppSpacing.sm),
        netProfitCard,
        if (kpis.isGstRegistered) ...[
          const SizedBox(height: AppSpacing.sm),
          gstCard,
        ],
        const SizedBox(height: AppSpacing.sm),
        totalOrdersCard,
      ],
    );
  }
}
