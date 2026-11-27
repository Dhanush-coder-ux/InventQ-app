import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/sale_record_model.dart';

class SaleOverviewTab extends StatelessWidget {
  final SaleRecordModel sale;

  const SaleOverviewTab({super.key, required this.sale});

  @override
  Widget build(BuildContext context) {
    final customer = sale.customer;
    final totals = sale.calculationInfos;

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
                    Text('CUSTOMER INFORMATION', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1)),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: (customer == null || customer.isWalkIn)
                            ? AppColors.border
                            : AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        (customer == null || customer.isWalkIn) ? 'Walk-in' : 'Registered',
                        style: AppTypography.caption.copyWith(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: (customer == null || customer.isWalkIn)
                              ? AppColors.textSecondary
                              : AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  customer?.name ?? 'Walk-in Customer',
                  style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                ),
                if (customer != null && customer.phone.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text('Phone: ${customer.phone}', style: AppTypography.caption),
                ],
                if (customer != null && customer.email != null && customer.email!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text('Email: ${customer.email}', style: AppTypography.caption),
                ],
                if (customer != null && !customer.isWalkIn) ...[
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
                            'Credit Limit: ₹${customer.creditLimit.toStringAsFixed(0)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.caption,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Outstanding: ₹${customer.outstanding.toStringAsFixed(0)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold),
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
                Text('FINANCIAL SUMMARY', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1)),
                const SizedBox(height: 10),
                _summaryRow('Base Subtotal', '₹${totals.baseSubtotal.toStringAsFixed(2)}'),
                if (totals.productDiscountTotal > 0)
                  _summaryRow('Product Discounts', '−₹${totals.productDiscountTotal.toStringAsFixed(2)}', isDiscount: true),
                if (totals.lineDiscountTotal > 0)
                  _summaryRow('Line Discounts', '−₹${totals.lineDiscountTotal.toStringAsFixed(2)}', isDiscount: true),
                if (totals.billDiscountTotal > 0)
                  _summaryRow('Bill Discount', '−₹${totals.billDiscountTotal.toStringAsFixed(2)}', isDiscount: true),
                _summaryRow('Taxable Value', '₹${totals.totalTaxable.toStringAsFixed(2)}'),
                _summaryRow('GST Tax Total', '₹${totals.totalGst.toStringAsFixed(2)}'),
                if (totals.roundOff != 0)
                  _summaryRow('Round Off', '${totals.roundOff >= 0 ? "+" : ""}₹${totals.roundOff.toStringAsFixed(2)}'),
                const Divider(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: Text('Grand Total', style: AppTypography.h3)),
                    const SizedBox(width: 8),
                    Text(
                      '₹${totals.payable.toStringAsFixed(2)}',
                      style: AppTypography.monoBold.copyWith(fontSize: 18, color: AppColors.primary),
                    ),
                  ],
                ),
                if (totals.totalSavings > 0) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Customer Savings: ₹${totals.totalSavings.toStringAsFixed(2)}',
                      textAlign: TextAlign.center,
                      style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, color: AppColors.success),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Payment Summary Card
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('PAYMENT DISTRIBUTION', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1)),
                const SizedBox(height: 8),
                ...sale.paymentInfos.entries.map((e) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(child: Text(e.key, style: AppTypography.bodySmall)),
                        Text('₹${e.value.toStringAsFixed(2)}', style: AppTypography.monoBold),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Sale Metadata Card
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ORDER METADATA', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1)),
                const SizedBox(height: 8),
                _metadataRow('Order UI ID', sale.uiId),
                _metadataRow('Date & Time', '${sale.date.day}/${sale.date.month}/${sale.date.year} ${sale.date.hour}:${sale.date.minute.toString().padLeft(2, '0')}'),
                _metadataRow('Sales Origin', sale.origin),
                _metadataRow('Billing Type', sale.billingType == 'INVOICE' ? 'Tax Invoice' : 'Thermal Bill'),
                _metadataRow('Order Status', sale.status),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, {bool isDiscount = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: AppTypography.bodySmall)),
          const SizedBox(width: 8),
          Text(
            value,
            style: AppTypography.monoMedium.copyWith(
              color: isDiscount ? AppColors.success : AppColors.textPrimary,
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
          Expanded(child: Text(label, style: AppTypography.caption.copyWith(color: AppColors.textSecondary))),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
