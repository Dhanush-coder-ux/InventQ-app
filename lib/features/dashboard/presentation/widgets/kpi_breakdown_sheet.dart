import 'package:flutter/material.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../data/models/dashboard_models.dart';

/// Exact mobile bottom-sheet equivalents of React `AnalyticDashboard.tsx`
/// `CardInfoPopover` breakdowns — matching every title, badge, subtitle,
/// step label, dashed divider, highlight box, banner, and color verbatim.
class KpiBreakdownSheet extends StatelessWidget {
  final String badgeText;
  final Color badgeBg;
  final Color badgeBorder;
  final Color badgeColor;
  final List<Widget> body;

  const KpiBreakdownSheet({
    super.key,
    required this.badgeText,
    required this.badgeBg,
    required this.badgeBorder,
    required this.badgeColor,
    required this.body,
  });

  static const Color _borderColor = Color(0xFFE5EAF0);
  static const Color _titleColor = Color(0xFF27364B);
  static const Color _mutedColor = Color(0xFF74839A);
  static const Color _emeraldText = Color(0xFF047857);
  static const Color _emeraldBg = Color(0xFFECFDF5);
  static const Color _emeraldBorder = Color(0xFFA7F3D0);
  static const Color _emeraldDark = Color(0xFF064E3B);
  static const Color _amberText = Color(0xFFB45309);
  static const Color _amberBg = Color(0xFFFFFBEB);
  static const Color _amberBorder = Color(0xFFFDE68A);
  static const Color _amberDark = Color(0xFF78350F);
  static const Color _roseText = Color(0xFFE11D48);
  static const Color _goldText = Color(0xFFD69A35);
  static const Color _positiveGreen = Color(0xFF0D9F6E);
  static const Color _purpleText = Color(0xFF7E22CE);

  static String _fmtSigned(double value, {String prefix = ''}) {
    if (value < 0) return '₹-${value.abs().toStringAsFixed(2)}';
    return '$prefix${CurrencyFormatter.format(value)}';
  }

  /// 1. Procurement Breakdown (matches React `CardInfoPopover` on Net Purchase)
  static Future<void> showPurchase(BuildContext context, DashboardKpis kpis) {
    final totalPurchaseAmount = kpis.displayedPurchase;
    final baseGrossSpend = kpis.purchaseGrossSpend > 0
        ? kpis.purchaseGrossSpend
        : totalPurchaseAmount;
    final grossWithCancels = baseGrossSpend + kpis.canceledPurchaseAmount;
    final purchaseGst = kpis.purchaseInputGst;
    final taxableSpend = kpis.purchaseTaxableSpend > 0
        ? kpis.purchaseTaxableSpend
        : (kpis.isGstRegistered
              ? totalPurchaseAmount
              : (totalPurchaseAmount - purchaseGst).clamp(
                  0.0,
                  totalPurchaseAmount,
                ));

    return AppBottomSheet.show(
      context: context,
      title: 'Procurement Breakdown',
      child: KpiBreakdownSheet(
        badgeText: kpis.isGstRegistered ? 'GST Registered' : 'Non-GST Shop',
        badgeBg: kpis.isGstRegistered ? _emeraldBg : _amberBg,
        badgeBorder: kpis.isGstRegistered ? _emeraldBorder : _amberBorder,
        badgeColor: kpis.isGstRegistered ? _emeraldText : _amberText,
        body: [
          _stepRow(
            title: 'Total Procurement (incl. GST)',
            subtitle: kpis.canceledPurchaseAmount > 0
                ? 'Gross purchases before returns & cancellations'
                : 'Gross purchases before returns',
            value: _fmtSigned(grossWithCancels, prefix: '+'),
            valueColor: _titleColor,
          ),
          const SizedBox(height: 12),
          _stepRow(
            title: '− Purchase Returns & Debit Notes',
            subtitle: kpis.totalPurchaseReturnsCount > 0
                ? '${kpis.totalPurchaseReturnsCount} return(s) recorded'
                : 'Goods returned to suppliers',
            value: kpis.totalPurchaseReturns > 0
                ? '−${CurrencyFormatter.format(kpis.totalPurchaseReturns)}'
                : '₹0.00',
            valueColor: kpis.totalPurchaseReturns > 0
                ? _roseText
                : const Color(0xFF94A3B8),
          ),
          const SizedBox(height: 12),
          _stepRow(
            title: '− Canceled Purchases',
            subtitle: kpis.canceledPurchaseCount > 0
                ? '${kpis.canceledPurchaseCount} canceled purchase(s)'
                : 'No canceled purchases',
            value: kpis.canceledPurchaseAmount > 0
                ? '−${CurrencyFormatter.format(kpis.canceledPurchaseAmount)}'
                : '₹0.00',
            valueColor: kpis.canceledPurchaseAmount > 0
                ? _roseText
                : const Color(0xFF94A3B8),
          ),
          _dashedDivider(),
          _highlightBox(
            title: '= Net Realized Purchase',
            subtitle: 'Realized procurement spend',
            value: CurrencyFormatter.format(totalPurchaseAmount),
            bg: _emeraldBg,
            border: _emeraldBorder,
            titleColor: _emeraldDark,
            subtitleColor: _emeraldText,
            valueColor: _emeraldText,
          ),
          const SizedBox(height: 12),
          _compactRow(
            'Taxable Spend (excl. GST):',
            CurrencyFormatter.format(taxableSpend),
            valueColor: _titleColor,
          ),
          const SizedBox(height: 6),
          _compactRow(
            'Purchase Input GST:',
            CurrencyFormatter.format(purchaseGst),
            valueColor: _amberText,
          ),
          _dashedDivider(),
          _compactRow(
            'Paid to Suppliers:',
            CurrencyFormatter.format(kpis.purchasePaidAmount),
            labelColor: _positiveGreen,
            valueColor: _positiveGreen,
          ),
          const SizedBox(height: 6),
          _compactRow(
            'Outstanding Payables:',
            CurrencyFormatter.format(kpis.supplierPayables),
            labelColor: _goldText,
            valueColor: _goldText,
          ),
        ],
      ),
    );
  }

  /// 2. Revenue Breakdown (matches React `CardInfoPopover` on Net Revenue)
  static Future<void> showRevenue(BuildContext context, DashboardKpis kpis) {
    final realizedRevenue = kpis.netRevenue;
    final totalReturnsCount =
        kpis.fullyReturnedOrdersCount + kpis.partiallyReturnedOrdersCount;

    return AppBottomSheet.show(
      context: context,
      title: 'Revenue Breakdown',
      child: KpiBreakdownSheet(
        badgeText: kpis.isGstRegistered ? 'Net (excl. GST)' : 'Gross (incl. GST)',
        badgeBg: kpis.isGstRegistered ? _emeraldBg : const Color(0xFFF8FAFC),
        badgeBorder: kpis.isGstRegistered ? _emeraldBorder : _borderColor,
        badgeColor: kpis.isGstRegistered ? _emeraldText : _titleColor,
        body: [
          _stepRow(
            title: 'Gross Sales (incl. GST)',
            subtitle: 'Total orders before returns',
            value: _fmtSigned(kpis.grossSales, prefix: '+'),
            valueColor: _titleColor,
          ),
          const SizedBox(height: 12),
          _stepRow(
            title: '− Sales Returns & Refunds',
            subtitle: totalReturnsCount > 0
                ? '$totalReturnsCount return(s) reversed'
                : 'No returns in this period',
            value: kpis.totalReturnsRefunds > 0
                ? '−${CurrencyFormatter.format(kpis.totalReturnsRefunds)}'
                : '₹0.00',
            valueColor: kpis.totalReturnsRefunds > 0
                ? _roseText
                : const Color(0xFF94A3B8),
          ),
          _dashedDivider(),
          _highlightBox(
            title: '= Net Realized Revenue',
            subtitle: 'Realized sales revenue (cash & credit)',
            value: CurrencyFormatter.format(realizedRevenue),
            bg: _emeraldBg,
            border: _emeraldBorder,
            titleColor: _emeraldDark,
            subtitleColor: _emeraldText,
            valueColor: _emeraldText,
          ),
          const SizedBox(height: 12),
          _compactRow(
            'Taxable Revenue (excl. GST):',
            CurrencyFormatter.format(kpis.displayedRevenue),
            valueColor: _titleColor,
          ),
          const SizedBox(height: 6),
          _compactRow(
            'Output GST on Sales:',
            CurrencyFormatter.format(kpis.outputGstAmount),
            valueColor: _amberText,
          ),
          _dashedDivider(),
          _compactRow(
            'Net Received:',
            CurrencyFormatter.format(kpis.receivedAmount),
            labelColor: _positiveGreen,
            valueColor: _positiveGreen,
          ),
          const SizedBox(height: 6),
          _compactRow(
            'Outstanding:',
            CurrencyFormatter.format(kpis.customerReceivables),
            labelColor: _goldText,
            valueColor: _goldText,
          ),
        ],
      ),
    );
  }

  /// 3. GST Payable Breakdown (matches React `CardInfoPopover` on GST Payable)
  static Future<void> showGst(BuildContext context, DashboardKpis kpis) {
    final hasPayable = kpis.netGstPayable > 0;
    final bannerText = hasPayable
        ? 'Sales GST exceeds purchase ITC on sold goods. Net balance is payable to the government on monthly return filing.'
        : kpis.itcSurplus > 0
        ? 'Purchase ITC exceeds sales tax. No tax is payable this period; surplus ITC of ${CurrencyFormatter.format(kpis.itcSurplus)} is carried forward to offset future sales tax.'
        : 'Sales GST and purchase ITC are balanced. No GST is payable to the government for this period.';

    return AppBottomSheet.show(
      context: context,
      title: 'GST Payable Breakdown',
      child: KpiBreakdownSheet(
        badgeText: kpis.isGstRegistered
            ? 'GST Registered (ITC Active)'
            : 'Non-GST Shop',
        badgeBg: kpis.isGstRegistered ? _emeraldBg : _amberBg,
        badgeBorder: kpis.isGstRegistered ? _emeraldBorder : _amberBorder,
        badgeColor: kpis.isGstRegistered ? _emeraldText : _amberText,
        body: !kpis.isGstRegistered
            ? [
                _compactRow('Output Sales GST:', '₹0.00', valueColor: _titleColor),
                const SizedBox(height: 6),
                _compactRow('Input Purchase GST:', '₹0.00', valueColor: _titleColor),
                _dashedDivider(),
                _highlightBox(
                  title: '= Net GST Payable',
                  subtitle: 'Non-GST registered shop',
                  value: '₹0.00',
                  bg: _amberBg,
                  border: _amberBorder,
                  titleColor: _amberDark,
                  subtitleColor: _amberText,
                  valueColor: _amberText,
                ),
                const SizedBox(height: 10),
                _noteBanner(
                  'Non-GST registered sellers do not collect GST on sales and cannot claim input tax credit. No GST is payable to the government.',
                  bg: _amberBg,
                  border: _amberBorder,
                  color: _amberDark,
                ),
              ]
            : [
                _stepRow(
                  title: '+ Output GST (Sales GST)',
                  subtitle: 'Collected on taxable sales',
                  value: '+${CurrencyFormatter.format(kpis.outputGstAmount)}',
                  valueColor: _amberText,
                ),
                const SizedBox(height: 12),
                _stepRow(
                  title: '− Input Tax Credit (Purchase GST on sales)',
                  subtitle: 'ITC credit on sold stock',
                  value: '−${CurrencyFormatter.format(kpis.inputTaxCredit)}',
                  valueColor: _positiveGreen,
                ),
                _dashedDivider(),
                _highlightBox(
                  title: hasPayable
                      ? '= Net GST Payable'
                      : '= Net GST Payable (Nil)',
                  subtitle: hasPayable
                      ? 'Payable to government'
                      : 'Surplus ITC available',
                  value: CurrencyFormatter.format(kpis.netGstPayable),
                  bg: hasPayable ? _amberBg : _emeraldBg,
                  border: hasPayable ? _amberBorder : _emeraldBorder,
                  titleColor: hasPayable ? _amberDark : _emeraldDark,
                  subtitleColor: hasPayable ? _amberText : _emeraldText,
                  valueColor: hasPayable ? _amberText : _emeraldText,
                ),
                const SizedBox(height: 10),
                _noteBanner(
                  bannerText,
                  bg: hasPayable ? _amberBg : _emeraldBg,
                  border: hasPayable ? _amberBorder : _emeraldBorder,
                  color: hasPayable ? _amberDark : _emeraldDark,
                ),
                if (kpis.purchaseInputGst > 0) ...[
                  _dashedDivider(),
                  _compactRow(
                    'Total Procurement ITC:',
                    '${CurrencyFormatter.format(kpis.purchaseInputGst)} (across total batch purchases)',
                    valueColor: _titleColor,
                  ),
                ],
              ],
      ),
    );
  }

  /// 4. Orders Breakdown (matches React `CardInfoPopover` on Total Orders)
  static Future<void> showOrders(
    BuildContext context,
    DashboardKpis kpis, {
    DashboardPeriod period = DashboardPeriod.month,
  }) {
    final placed = kpis.totalOrders + kpis.fullyReturnedOrdersCount;
    return AppBottomSheet.show(
      context: context,
      title: 'Orders Breakdown',
      child: KpiBreakdownSheet(
        badgeText: period.label,
        badgeBg: const Color(0xFFF8FAFC),
        badgeBorder: _borderColor,
        badgeColor: _titleColor,
        body: [
          _compactRow(
            'Total Orders Placed:',
            '$placed',
            valueColor: _titleColor,
          ),
          const SizedBox(height: 8),
          _compactRow(
            'Completed Orders:',
            '${kpis.totalOrders}',
            valueColor: _emeraldText,
          ),
          const SizedBox(height: 8),
          _compactRow(
            'Fully Returned Orders:',
            '${kpis.fullyReturnedOrdersCount}',
            valueColor: kpis.fullyReturnedOrdersCount > 0
                ? _roseText
                : _mutedColor,
          ),
          if (kpis.partiallyReturnedOrdersCount > 0) ...[
            const SizedBox(height: 8),
            _compactRow(
              'Partially Returned Orders:',
              '${kpis.partiallyReturnedOrdersCount}',
              valueColor: _amberText,
            ),
          ],
          _dashedDivider(),
          _highlightBox(
            title: '= Net Active Delivered Orders',
            subtitle: 'Completed minus fully returned',
            value: '${kpis.totalOrders}',
            bg: _emeraldBg,
            border: _emeraldBorder,
            titleColor: _emeraldDark,
            subtitleColor: _emeraldText,
            valueColor: _emeraldText,
          ),
        ],
      ),
    );
  }

  /// 5. Profit Calculation Breakdown (exposed for ProfitBreakdownSheet parity)
  static Widget buildProfitBody(DashboardKpis kpis) {
    final margin = kpis.profitMarginPct;
    final initialGrossProfit = kpis.grossProfit + kpis.salesReturnedProfit;
    final sellingPrice = kpis.netRevenue;
    final initialSalesRevenue = kpis.grossSales > 0
        ? kpis.grossSales
        : (sellingPrice + kpis.totalReturnsRefunds);
    final purchaseCost = kpis.totalCostOfGoods;

    final rows = <Widget>[];
    if (!kpis.isGstRegistered) {
      if (kpis.salesReturnedProfit > 0) {
        rows.addAll([
          _stepRow(
            title: 'Gross Sales Margin',
            subtitle:
                'Total Sales ${CurrencyFormatter.format(initialSalesRevenue)} − Buy Cost ${CurrencyFormatter.format(purchaseCost)}',
            value: _fmtSigned(initialGrossProfit, prefix: '+'),
            valueColor: _titleColor,
          ),
          const SizedBox(height: 12),
          _stepRow(
            title: '− Reversed Return Profit',
            subtitle: 'Reversed on returned orders',
            value: '−${CurrencyFormatter.format(kpis.salesReturnedProfit)}',
            valueColor: _roseText,
          ),
          const SizedBox(height: 12),
          _stepRow(
            title: kpis.transportCharges > 0
                ? '= Retained Profit before freight'
                : '= Retained Profit',
            subtitle:
                'Delivered Sell ${CurrencyFormatter.format(sellingPrice)} − Buy Cost ${CurrencyFormatter.format(purchaseCost)}',
            value: _fmtSigned(kpis.grossProfit, prefix: '+'),
            valueColor: _titleColor,
          ),
        ]);
      } else {
        rows.add(
          _stepRow(
            title: 'Gross Margin',
            subtitle:
                'Sell ${CurrencyFormatter.format(sellingPrice)} − Buy Cost ${CurrencyFormatter.format(purchaseCost)}',
            value: _fmtSigned(kpis.grossProfit, prefix: '+'),
            valueColor: _titleColor,
          ),
        );
      }
      if (kpis.transportCharges > 0) {
        rows.addAll([
          const SizedBox(height: 12),
          _stepRow(
            title: '− Transport & Other Charges',
            subtitle: 'Allocated freight & procurement charges',
            value: '−${CurrencyFormatter.format(kpis.transportCharges)}',
            valueColor: _purpleText,
          ),
        ]);
      }
      rows.addAll([
        _dashedDivider(),
        _highlightBox(
          title: '= Net Profit',
          subtitle:
              'Net profit (includes cash & credit sales · ${margin.toStringAsFixed(1)}% margin)',
          value: _fmtSigned(kpis.totalProfit),
          bg: _emeraldBg,
          border: _emeraldBorder,
          titleColor: _emeraldDark,
          subtitleColor: _emeraldText,
          valueColor: kpis.totalProfit >= 0 ? _emeraldText : _roseText,
        ),
        const SizedBox(height: 12),
        _compactRow(
          'Received:',
          CurrencyFormatter.format(kpis.receivedAmount),
          labelColor: _positiveGreen,
          valueColor: _positiveGreen,
        ),
        const SizedBox(height: 6),
        _compactRow(
          'Credit / Outstanding:',
          CurrencyFormatter.format(kpis.customerReceivables),
          labelColor: _goldText,
          valueColor: _goldText,
        ),
        const SizedBox(height: 10),
        _noteBanner(
          'Non-GST seller does not charge GST and cannot claim Input Tax Credit (ITC). Total procurement cost includes taxes.',
          bg: _amberBg,
          border: _amberBorder,
          color: _amberDark,
        ),
      ]);
    } else {
      if (kpis.salesReturnedProfit > 0) {
        rows.addAll([
          _stepRow(
            title: 'Gross Sales Profit: ${CurrencyFormatter.format(initialGrossProfit)}',
            subtitle:
                'Delivered Sell ${CurrencyFormatter.format(initialSalesRevenue)} − Buy Cost ${CurrencyFormatter.format(purchaseCost)}',
            value: _fmtSigned(initialGrossProfit, prefix: '+'),
            valueColor: _titleColor,
          ),
          const SizedBox(height: 12),
          _stepRow(
            title: '− Returned Sales Profit',
            subtitle: 'Reversed on returned orders',
            value: '−${CurrencyFormatter.format(kpis.salesReturnedProfit)}',
            valueColor: _roseText,
          ),
          const SizedBox(height: 12),
          _stepRow(
            title: '= Retained Gross Profit',
            subtitle:
                'Delivered Sell ${CurrencyFormatter.format(sellingPrice)} − Buy Cost ${CurrencyFormatter.format(purchaseCost)}',
            value: _fmtSigned(kpis.grossProfit, prefix: '+'),
            valueColor: _titleColor,
          ),
        ]);
      } else {
        rows.add(
          _stepRow(
            title: 'Gross Profit: ${CurrencyFormatter.format(kpis.grossProfit)}',
            subtitle:
                'Delivered Sell ${CurrencyFormatter.format(sellingPrice)} − Buy Cost ${CurrencyFormatter.format(purchaseCost)}',
            value: _fmtSigned(kpis.grossProfit, prefix: '+'),
            valueColor: _titleColor,
          ),
        );
      }
      rows.addAll([
        const SizedBox(height: 12),
        _stepRow(
          title: '− Output GST (Active Sales GST)',
          subtitle: 'Collected for government on sales',
          value: '−${CurrencyFormatter.format(kpis.outputGstAmount)}',
          valueColor: _amberText,
        ),
        const SizedBox(height: 12),
        _stepRow(
          title: '+ Input Tax Credit (ITC)',
          subtitle: 'ITC claimed back on purchased stock',
          value: '+${CurrencyFormatter.format(kpis.inputTaxCredit)}',
          valueColor: _positiveGreen,
        ),
      ]);
      if (kpis.transportCharges > 0) {
        rows.addAll([
          const SizedBox(height: 12),
          _stepRow(
            title: '− Transport & Other Charges',
            subtitle: 'Allocated freight per sale',
            value: '−${CurrencyFormatter.format(kpis.transportCharges)}',
            valueColor: _purpleText,
          ),
        ]);
      }
      rows.addAll([
        _dashedDivider(),
        _highlightBox(
          title: '= Net Realized Profit',
          subtitle:
              'Net profit (includes cash & credit sales · ${margin.toStringAsFixed(1)}% margin)',
          value: _fmtSigned(kpis.totalProfit),
          bg: _emeraldBg,
          border: _emeraldBorder,
          titleColor: _emeraldDark,
          subtitleColor: _emeraldText,
          valueColor: kpis.totalProfit >= 0 ? _emeraldText : _roseText,
        ),
        const SizedBox(height: 12),
        _compactRow(
          'Received:',
          CurrencyFormatter.format(kpis.receivedAmount),
          labelColor: _positiveGreen,
          valueColor: _positiveGreen,
        ),
        const SizedBox(height: 6),
        _compactRow(
          'Credit / Outstanding:',
          CurrencyFormatter.format(kpis.customerReceivables),
          labelColor: _goldText,
          valueColor: _goldText,
        ),
      ]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }

  static Widget _stepRow({
    required String title,
    required String subtitle,
    required String value,
    required Color valueColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _titleColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11,
                  color: _mutedColor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          value,
          style: AppTypography.monoBold.copyWith(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  static Widget _compactRow(
    String label,
    String value, {
    Color? labelColor,
    required Color valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: labelColor != null ? FontWeight.w600 : FontWeight.w500,
              color: labelColor ?? _mutedColor,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: AppTypography.monoBold.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }

  static Widget _highlightBox({
    required String title,
    required String subtitle,
    required String value,
    required Color bg,
    required Color border,
    required Color titleColor,
    required Color subtitleColor,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: subtitleColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: AppTypography.monoBold.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }

  static Widget _noteBanner(
    String text, {
    required Color bg,
    required Color border,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: border),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, height: 1.4, color: color),
      ),
    );
  }

  static Widget _dashedDivider() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final count = (constraints.maxWidth / 8).floor().clamp(1, 80);
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(
              count,
              (_) => Container(width: 4, height: 1, color: _borderColor),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: badgeBorder),
              ),
              child: Text(
                badgeText,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: badgeColor,
                ),
              ),
            ),
          ),
          ...body,
        ],
      ),
    );
  }
}
