import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/dashboard_models.dart';

/// Mobile bottom-sheet equivalents of React `AnalyticDashboard.tsx`
/// `CardInfoPopover` breakdowns (Procurement, Revenue, GST Payable, Orders).
class KpiBreakdownSheet extends StatelessWidget {
  final List<Widget> sections;
  final String highlightLabel;
  final String highlightValue;
  final String? highlightSubtitle;
  final Color highlightBg;
  final Color highlightBorder;
  final Color highlightColor;

  const KpiBreakdownSheet({
    super.key,
    required this.sections,
    required this.highlightLabel,
    required this.highlightValue,
    this.highlightSubtitle,
    required this.highlightBg,
    required this.highlightBorder,
    required this.highlightColor,
  });

  static Future<void> showPurchase(BuildContext context, DashboardKpis kpis) {
    final grossPurchase = kpis.displayedPurchase + kpis.totalPurchaseReturns;
    return AppBottomSheet.show(
      context: context,
      title: 'Procurement Breakdown',
      child: KpiBreakdownSheet(
        sections: [
          _section('Purchase Summary', [
            _row('Gross Purchases', CurrencyFormatter.format(grossPurchase)),
            if (kpis.totalPurchaseReturns > 0)
              _row(
                'Less: Purchase Returns (${kpis.totalPurchaseReturnsCount})',
                '−${CurrencyFormatter.format(kpis.totalPurchaseReturns)}',
                valueColor: AppColors.error,
              ),
            _row(
              'Net Purchase Spend',
              CurrencyFormatter.format(kpis.displayedPurchase),
              bold: true,
            ),
            const Divider(height: 16),
            _row('Total Purchases', '${kpis.totalPurchaseCount}'),
            _row('Stock Units Procured', '${kpis.totalPurchaseStocks}'),
          ]),
          _section('Payment Status', [
            _row(
              'Paid to Suppliers',
              CurrencyFormatter.format(kpis.purchasePaidAmount),
              valueColor: AppColors.success,
            ),
            _row(
              'Outstanding Payable',
              CurrencyFormatter.format(kpis.supplierPayables),
              bold: true,
              valueColor:
                  kpis.supplierPayables > 0 ? AppColors.error : AppColors.success,
            ),
          ]),
        ],
        highlightLabel: 'Net Purchase',
        highlightValue: CurrencyFormatter.format(kpis.displayedPurchase),
        highlightSubtitle: kpis.isGstRegistered
            ? 'Excl. GST (Input Tax Credit)'
            : '${kpis.totalPurchaseCount} purchases recorded',
        highlightBg: AppColors.infoBg,
        highlightBorder: AppColors.info.withValues(alpha: 0.35),
        highlightColor: AppColors.info,
      ),
    );
  }

  static Future<void> showRevenue(BuildContext context, DashboardKpis kpis) {
    return AppBottomSheet.show(
      context: context,
      title: 'Revenue Breakdown',
      child: KpiBreakdownSheet(
        sections: [
          _section('Revenue Calculation', [
            _row(
              'Gross Sales Billing',
              CurrencyFormatter.format(kpis.grossSales),
            ),
            if (kpis.totalReturnsRefunds > 0)
              _row(
                'Less: Returns & Refunds',
                '−${CurrencyFormatter.format(kpis.totalReturnsRefunds)}',
                valueColor: AppColors.error,
              ),
            if (kpis.isGstRegistered && kpis.outputGstAmount > 0)
              _row(
                'Less: Output GST',
                '−${CurrencyFormatter.format(kpis.outputGstAmount)}',
                valueColor: AppColors.textSecondary,
              ),
            _row(
              kpis.isGstRegistered
                  ? 'Net Revenue (Excl. GST)'
                  : 'Net Realized Revenue',
              CurrencyFormatter.format(kpis.displayedRevenue),
              bold: true,
            ),
          ]),
          _section('Sales Channel & Collection', [
            _row(
              'Offline (${kpis.offlineOrdersCount} orders)',
              CurrencyFormatter.format(kpis.offlineSalesAmount),
            ),
            _row(
              'Online (${kpis.onlineOrdersCount} orders)',
              CurrencyFormatter.format(kpis.onlineSalesAmount),
            ),
            const Divider(height: 16),
            _row(
              'Collected Amount',
              CurrencyFormatter.format(kpis.receivedAmount),
              valueColor: AppColors.success,
            ),
            _row(
              'Customer Receivables',
              CurrencyFormatter.format(kpis.customerReceivables),
              bold: true,
              valueColor: kpis.customerReceivables > 0
                  ? AppColors.warning
                  : AppColors.success,
            ),
          ]),
        ],
        highlightLabel: 'Net Revenue',
        highlightValue: CurrencyFormatter.format(kpis.displayedRevenue),
        highlightSubtitle:
            'Avg Order Value: ${CurrencyFormatter.format(kpis.averageOrderValue)}',
        highlightBg: AppColors.primaryLighter,
        highlightBorder: AppColors.primaryLight,
        highlightColor: AppColors.primaryDark,
      ),
    );
  }

  static Future<void> showGst(BuildContext context, DashboardKpis kpis) {
    final isSurplus = kpis.itcSurplus > 0 && kpis.netGstPayable == 0;
    return AppBottomSheet.show(
      context: context,
      title: 'GST Payable Breakdown',
      child: KpiBreakdownSheet(
        sections: [
          _section('GST Reconciliation', [
            _row(
              'Taxable Revenue Base',
              CurrencyFormatter.format(kpis.salesTaxableRevenue),
            ),
            const Divider(height: 16),
            _row(
              'Output GST (Collected on Sales)',
              CurrencyFormatter.format(kpis.outputGstAmount),
              valueColor: AppColors.error,
            ),
            _row(
              'Less: Input Tax Credit (ITC)',
              '−${CurrencyFormatter.format(kpis.inputTaxCredit)}',
              valueColor: AppColors.primary,
            ),
          ]),
        ],
        highlightLabel: isSurplus ? 'Net ITC Surplus' : 'Net GST Payable',
        highlightValue: CurrencyFormatter.format(
          isSurplus ? kpis.itcSurplus : kpis.netGstPayable,
        ),
        highlightSubtitle: isSurplus
            ? 'Credit available to carry forward'
            : 'Output GST minus Input Tax Credit',
        highlightBg: isSurplus ? AppColors.primaryLighter : AppColors.warningBg,
        highlightBorder: isSurplus
            ? AppColors.primaryLight
            : AppColors.warning.withValues(alpha: 0.35),
        highlightColor: isSurplus ? AppColors.primaryDark : AppColors.warning,
      ),
    );
  }

  static Future<void> showOrders(BuildContext context, DashboardKpis kpis) {
    return AppBottomSheet.show(
      context: context,
      title: 'Orders Breakdown',
      child: KpiBreakdownSheet(
        sections: [
          _section('Order Volume', [
            _row('Active / Completed Orders', '${kpis.totalOrders}', bold: true),
            _row('Offline (In-Store)', '${kpis.offlineOrdersCount}'),
            _row('Online Store', '${kpis.onlineOrdersCount}'),
            const Divider(height: 16),
            _row(
              'Average Order Value (AOV)',
              CurrencyFormatter.format(kpis.averageOrderValue),
              bold: true,
            ),
          ]),
          _section('Returns & Exchanges', [
            _row(
              'Partially Returned',
              '${kpis.partiallyReturnedOrdersCount}',
              valueColor: kpis.partiallyReturnedOrdersCount > 0
                  ? AppColors.warning
                  : AppColors.textPrimary,
            ),
            _row(
              'Fully Returned',
              '${kpis.fullyReturnedOrdersCount}',
              valueColor: kpis.fullyReturnedOrdersCount > 0
                  ? AppColors.error
                  : AppColors.textPrimary,
            ),
            _row('Exchanged Orders', '${kpis.exchangedOrdersCount}'),
          ]),
        ],
        highlightLabel: 'Total Active Orders',
        highlightValue: '${kpis.totalOrders}',
        highlightSubtitle: kpis.returnedOrdersCount > 0
            ? '${kpis.returnedOrdersCount} order(s) with returns'
            : 'All orders completed cleanly',
        highlightBg: const Color(0xFFE6FFFA),
        highlightBorder: AppColors.accentTeal.withValues(alpha: 0.35),
        highlightColor: AppColors.accentTeal,
      ),
    );
  }

  static Widget _section(String title, List<Widget> rows) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppTypography.h4),
            const SizedBox(height: AppSpacing.sm),
            ...rows,
          ],
        ),
      ),
    );
  }

  static Widget _row(
    String label,
    String value, {
    bool bold = false,
    Color? valueColor,
  }) {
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
          const SizedBox(width: 8),
          Text(
            value,
            style: AppTypography.monoBold.copyWith(
              fontSize: 12.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ...sections,
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: highlightBg,
              borderRadius: BorderRadius.circular(AppRadii.card),
              border: Border.all(color: highlightBorder),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(highlightLabel, style: AppTypography.h4),
                      if (highlightSubtitle != null)
                        Text(highlightSubtitle!, style: AppTypography.caption),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  highlightValue,
                  style: AppTypography.h2.copyWith(color: highlightColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
