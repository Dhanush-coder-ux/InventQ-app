import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../settings/data/providers/settings_providers.dart';
import '../../data/models/sale_record_model.dart';

class SaleOverviewTab extends ConsumerWidget {
  final SaleRecordModel sale;

  const SaleOverviewTab({super.key, required this.sale});

  static String _formatDateTime(DateTime dt) {
    if (dt.millisecondsSinceEpoch == 0) return 'N/A';
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    final min = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} ${dt.year} at $hour12:$min $period';
  }

  static String _formatQty(double q) {
    if ((q - q.roundToDouble()).abs() < 0.001) return q.round().toString();
    return q.toStringAsFixed(2);
  }

  static bool _isCreditMethod(String method) =>
      method.trim().toLowerCase().contains('credit');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isGstRegistered =
        ref.watch(gstConfigProvider).valueOrNull?.isGstRegistered ?? true;
    final customer = sale.customer;
    final totals = sale.calculationInfos;
    final isOnline = sale.origin.toUpperCase().contains('ONLINE');
    final isWalkIn = customer == null || customer.isWalkIn;
    final originLabel = isOnline ? 'Online' : 'Offline';

    // Discounts & GST breakdown matching React SaleDetailPage.tsx
    final productDiscount = totals.productDiscountTotal > 0
        ? totals.productDiscountTotal
        : sale.items.fold<double>(0.0, (s, i) => s + i.productDiscountAmount);
    final lineDiscount = totals.lineDiscountTotal > 0
        ? totals.lineDiscountTotal
        : sale.items.fold<double>(0.0, (s, i) => s + i.lineDiscountAmount);
    final billDiscount = totals.billDiscountTotal > 0
        ? totals.billDiscountTotal
        : sale.items.fold<double>(0.0, (s, i) => s + i.billDiscountShare);
    final totalDiscount = totals.totalDiscountGiven > 0
        ? totals.totalDiscountGiven
        : (productDiscount + lineDiscount + billDiscount);
    final baseGross = totals.baseSubtotal > 0
        ? totals.baseSubtotal
        : sale.items.fold<double>(
            0.0,
            (s, i) => s + (i.unitPrice * i.quantity),
          );
    final displaySubtotal =
        (totals.payable - sale.deliveryFee - totals.roundOff + billDiscount)
            .clamp(0.0, double.infinity) +
        lineDiscount +
        productDiscount;
    final effectiveSubtotal = displaySubtotal > 0 ? displaySubtotal : baseGross;

    final itemsTaxable = sale.items.fold<double>(
      0.0,
      (s, i) => s + i.taxableValue,
    );
    final itemsGst = sale.items.fold<double>(0.0, (s, i) => s + i.gstAmount);
    final taxableAmount = itemsTaxable > 0 ? itemsTaxable : totals.totalTaxable;
    final gstAmount = itemsGst > 0 ? itemsGst : totals.totalGst;

    final billedSubtotal = totals.subtotal > 0
        ? totals.subtotal
        : (baseGross - totalDiscount).clamp(0.0, double.infinity);
    final totalMrp = totals.totalMrp > 0
        ? totals.totalMrp
        : sale.items.fold<double>(
            0.0,
            (s, i) => s + ((i.mrp ?? i.unitPrice) * i.quantity),
          );
    final mrpSavings = (totalMrp - baseGross).clamp(0.0, double.infinity);
    final customerSavings = totals.totalSavings > 0
        ? totals.totalSavings
        : (totalMrp - billedSubtotal).clamp(0.0, double.infinity);

    // Return / Exchange adjustments matching React
    final refundsList = sale.returns
        .where((r) => r.mode.toLowerCase() != 'exchange')
        .toList();
    final exchangesList = sale.returns
        .where((r) => r.mode.toLowerCase() == 'exchange')
        .toList();
    final totalRefunds = refundsList.fold<double>(0.0, (s, r) => s + r.amount);
    final totalExchangedReturned = exchangesList.fold<double>(
      0.0,
      (s, r) => s + r.amount,
    );
    final totalReplacements = exchangesList.fold<double>(
      0.0,
      (s, r) => s + r.replacementAmount,
    );
    final totalReturnedAmount = totalRefunds + totalExchangedReturned;
    final refundedItemCount = sale.items
        .where((i) => i.status?.toUpperCase() == 'REFUNDED')
        .length;
    final exchangedItemCount = sale.items
        .where((i) => i.status?.toUpperCase() == 'EXCHANGED')
        .length;

    final hasBackendTotals =
        sale.paidAmount != null && sale.remainingAmount != null;
    final originalOrderTotal = hasBackendTotals && totalReturnedAmount > 0
        ? (totals.payable + totalReturnedAmount - totalReplacements).clamp(
            0.0,
            double.infinity,
          )
        : totals.payable;
    final netOrderTotal = hasBackendTotals
        ? totals.payable.clamp(0.0, double.infinity)
        : (totals.payable - totalReturnedAmount + totalReplacements).clamp(
            0.0,
            double.infinity,
          );

    // Paid / Outstanding calculation matching React `resolveOrderFinancialSummary`
    final initialNonCredit = sale.paymentInfos.entries
        .where((e) => !_isCreditMethod(e.key))
        .fold<double>(0.0, (s, e) => s + e.value);
    final isCod = sale.paymentInfos.keys.any(
      (k) =>
          k.toUpperCase().contains('COD') ||
          k.toUpperCase().contains('CASH ON DELIVERY'),
    );
    final normStatus = sale.status.trim().toUpperCase();
    final isDelivered = normStatus == 'DELIVERED' || normStatus == 'COMPLETED';
    final double paidAmount;
    final double outstanding;
    if (hasBackendTotals) {
      paidAmount = sale.paidAmount!.clamp(0.0, double.infinity);
      outstanding = sale.remainingAmount!.clamp(0.0, double.infinity);
    } else if (isOnline) {
      final isSettled =
          sale.remainingAmount == 0 ||
          isDelivered ||
          (!isCod && initialNonCredit > 0);
      if (isSettled) {
        paidAmount = netOrderTotal;
        outstanding = 0.0;
      } else {
        paidAmount = initialNonCredit > 0 && !isCod ? initialNonCredit : 0.0;
        outstanding = (netOrderTotal - paidAmount).clamp(0.0, double.infinity);
      }
    } else {
      paidAmount = sale.paidAmount ?? initialNonCredit;
      outstanding =
          sale.remainingAmount ??
          (netOrderTotal - paidAmount).clamp(0.0, double.infinity);
    }

    final paymentStatusLabel = outstanding <= 0.01
        ? 'Paid'
        : paidAmount <= 0.01
        ? 'Pending'
        : 'Partially Paid';
    final paymentStatusColor = outstanding <= 0.01
        ? AppColors.success
        : paidAmount <= 0.01
        ? AppColors.error
        : AppColors.warning;

    final paymentModesText = sale.paymentInfos.isEmpty
        ? '—'
        : sale.paymentInfos.keys.join(', ');
    final returnRefundModes = refundsList
        .map((r) => r.paymentMode)
        .where((m) => m.isNotEmpty)
        .toSet()
        .join(', ');
    final exchangePaymentModes = exchangesList
        .map((r) => r.paymentMode)
        .where((m) => m.isNotEmpty)
        .toSet()
        .join(', ');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Customer Information Card
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'CUSTOMER INFORMATION',
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                    Wrap(
                      spacing: 4,
                      children: [
                        _tagBadge(
                          isOnline
                              ? 'Online'
                              : isWalkIn
                              ? 'Walk-in · In-Store'
                              : 'Registered',
                          isOnline
                              ? AppColors.info
                              : isWalkIn
                              ? AppColors.textSecondary
                              : AppColors.primary,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  customer?.name ?? 'Walk-in Customer',
                  style: AppTypography.bodyMedium.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                _metadataRow('Order ID', sale.uiId),
                if (customer != null && customer.phone.isNotEmpty)
                  _metadataRow('Contact Number', customer.phone),
                if (customer != null &&
                    customer.email != null &&
                    customer.email!.isNotEmpty)
                  _metadataRow('Email Address', customer.email!),
                if (customer != null &&
                    !isWalkIn &&
                    customer.uiId.isNotEmpty &&
                    !isOnline)
                  _metadataRow('Customer ID', customer.uiId),
                _metadataRow('Date & Time', _formatDateTime(sale.date)),
                _metadataRow('Order Origin', originLabel),
                if (sale.deliveryFee > 0)
                  _metadataRow(
                    'Delivery Fee',
                    CurrencyFormatter.format(sale.deliveryFee),
                  ),
                if (customer != null &&
                    customer.address != null &&
                    customer.address!.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isOnline ? 'DELIVERY ADDRESS' : 'CUSTOMER ADDRESS',
                          style: AppTypography.caption.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          customer.address!.trim(),
                          style: AppTypography.caption.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (customer != null && !isWalkIn) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            'Credit Limit: ${CurrencyFormatter.format(customer.creditLimit)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.caption,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Customer Due: ${CurrencyFormatter.format(customer.outstanding)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: AppTypography.caption.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Financial Summary Card
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'FINANCIAL SUMMARY',
                  style: AppTypography.caption.copyWith(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 10),
                _summaryRow(
                  'Total Items',
                  '${_formatQty(sale.totalUnits)} (${sale.items.length} ${sale.items.length == 1 ? 'item' : 'items'})',
                ),
                _summaryRow(
                  'Subtotal',
                  CurrencyFormatter.format(effectiveSubtotal),
                ),
                if (productDiscount > 0)
                  _summaryRow(
                    'Product Offers / Discount',
                    '−${CurrencyFormatter.format(productDiscount)}',
                    valueColor: AppColors.success,
                  ),
                if (lineDiscount > 0)
                  _summaryRow(
                    'Line Item Discounts',
                    '−${CurrencyFormatter.format(lineDiscount)}',
                    valueColor: AppColors.success,
                  ),
                if (billDiscount > 0)
                  _summaryRow(
                    'Bill / Cart Discount',
                    '−${CurrencyFormatter.format(billDiscount)}',
                    valueColor: AppColors.success,
                  ),
                if (totalDiscount > 0 &&
                    productDiscount == 0 &&
                    lineDiscount == 0 &&
                    billDiscount == 0)
                  _summaryRow(
                    'Discount Applied',
                    '−${CurrencyFormatter.format(totalDiscount)}',
                    valueColor: AppColors.success,
                  ),
                if (isGstRegistered && taxableAmount > 0)
                  _summaryRow(
                    'Taxable Base',
                    CurrencyFormatter.format(taxableAmount),
                  ),
                if (isGstRegistered && gstAmount > 0)
                  _summaryRow(
                    'GST Amount (Inclusive)',
                    CurrencyFormatter.format(gstAmount),
                    valueColor: const Color(0xFF4F46E5),
                  ),
                if (sale.deliveryFee > 0)
                  _summaryRow(
                    'Delivery Fee',
                    '+${CurrencyFormatter.format(sale.deliveryFee)}',
                  ),
                if (totals.roundOff != 0)
                  _summaryRow(
                    'Round Off',
                    '${totals.roundOff >= 0 ? "+" : ""}${CurrencyFormatter.format(totals.roundOff)}',
                  ),
                const Divider(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text('Grand Total', style: AppTypography.h3),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      CurrencyFormatter.format(netOrderTotal),
                      style: AppTypography.monoBold.copyWith(
                        fontSize: 18,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                if (customerSavings > 0 || totalDiscount > 0) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.success.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Customer Total Savings',
                                style: AppTypography.caption.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.success,
                                ),
                              ),
                              Text(
                                totalDiscount > 0 && mrpSavings > 0
                                    ? '${CurrencyFormatter.format(totalDiscount)} discount + ${CurrencyFormatter.format(mrpSavings)} MRP savings'
                                    : totalDiscount > 0
                                    ? '${CurrencyFormatter.format(totalDiscount)} total discount applied'
                                    : 'Saved ${CurrencyFormatter.format(customerSavings)} against MRP',
                                style: AppTypography.caption.copyWith(
                                  fontSize: 10,
                                  color: AppColors.success,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          CurrencyFormatter.format(
                            customerSavings > 0
                                ? customerSavings
                                : totalDiscount,
                          ),
                          style: AppTypography.monoBold.copyWith(
                            color: AppColors.success,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Payment Summary Card (matches React Payment Summary)
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'PAYMENT SUMMARY',
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                    _tagBadge(paymentStatusLabel, paymentStatusColor),
                  ],
                ),
                const SizedBox(height: 10),
                if (totalReturnedAmount > 0) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        _summaryRow(
                          'Original',
                          CurrencyFormatter.format(originalOrderTotal),
                        ),
                        _summaryRow(
                          'Returned',
                          '−${CurrencyFormatter.format(totalReturnedAmount)}',
                          valueColor: AppColors.error,
                        ),
                        const Divider(height: 10),
                        _summaryRow(
                          'Net',
                          CurrencyFormatter.format(netOrderTotal),
                          isBold: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ] else
                  _summaryRow(
                    'Total Amount',
                    CurrencyFormatter.format(originalOrderTotal),
                    isBold: true,
                  ),
                _summaryRow(
                  'Paid Amount',
                  CurrencyFormatter.format(paidAmount),
                ),
                const Divider(height: 14),
                _summaryRow(
                  'Outstanding',
                  CurrencyFormatter.format(outstanding),
                  isBold: true,
                  valueColor: outstanding > 0.01
                      ? AppColors.warning
                      : AppColors.success,
                ),
                if (sale.paymentInfos.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'PAYMENT DISTRIBUTION',
                    style: AppTypography.caption.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textSecondary,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 4),
                  ...sale.paymentInfos.entries.map(
                    (e) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2.5),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(e.key, style: AppTypography.bodySmall),
                          ),
                          Text(
                            CurrencyFormatter.format(e.value),
                            style: AppTypography.monoBold,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Sale Info Card (matches React Sale Info)
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SALE INFO',
                  style: AppTypography.caption.copyWith(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 8),
                _metadataRow('Order No', sale.uiId),
                if (sale.invoiceNo != null && sale.invoiceNo!.isNotEmpty)
                  _metadataRow('Invoice No', sale.invoiceNo!),
                _metadataRow('Total Items', '${sale.items.length}'),
                _metadataRow('Total Quantity', _formatQty(sale.totalUnits)),
                _metadataRow('Origin', originLabel),
                _metadataRow(
                  'Billing Type',
                  sale.billingType == 'INVOICE'
                      ? 'Tax Invoice'
                      : 'Thermal Bill',
                ),
                _metadataRow('Order Status', sale.status),
                if (sale.deliveryFee > 0)
                  _metadataRow(
                    'Delivery Fee',
                    CurrencyFormatter.format(sale.deliveryFee),
                  ),
                _metadataRow('Payment Mode', paymentModesText),
                if (returnRefundModes.isNotEmpty)
                  _metadataRow('Return Refund Mode', returnRefundModes),
                if (exchangePaymentModes.isNotEmpty)
                  _metadataRow('Exchange Payment Mode', exchangePaymentModes),
                if (refundedItemCount > 0)
                  _metadataRow('Refunded Items', '$refundedItemCount'),
                if (exchangedItemCount > 0)
                  _metadataRow('Exchanged Items', '$exchangedItemCount'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tagBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: AppTypography.caption.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _summaryRow(
    String label,
    String value, {
    bool isBold = false,
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: AppTypography.bodySmall.copyWith(
                fontWeight: isBold ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: AppTypography.monoMedium.copyWith(
              fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _metadataRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: AppTypography.caption.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTypography.caption.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
