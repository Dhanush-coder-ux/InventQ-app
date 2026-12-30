import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_card.dart';
import '../../utils/pricing_calculator.dart';

class PricingCalculatorCard extends StatelessWidget {
  final double sellingPrice;
  final double? mrp;
  final double costPrice;
  final double gstRate;
  final bool costGstInclusive;
  final String discountType;
  final double discountPercent;
  final double discountAmount;
  final DateTime? offerValidUntil;
  final bool isGstRegistered;

  const PricingCalculatorCard({
    super.key,
    required this.sellingPrice,
    this.mrp,
    required this.costPrice,
    required this.gstRate,
    this.costGstInclusive = false,
    this.discountType = 'percent',
    this.discountPercent = 0.0,
    this.discountAmount = 0.0,
    this.offerValidUntil,
    this.isGstRegistered = true,
  });

  @override
  Widget build(BuildContext context) {
    final pricing = PricingCalculator.calculateProductEffectivePrice(
      mrp: mrp,
      sellingPrice: sellingPrice,
      gstRate: gstRate,
      discountType: discountType,
      discountPercent: discountPercent,
      discountAmount: discountAmount,
      offerValidUntil: offerValidUntil,
      costPrice: costPrice > 0 ? costPrice : null,
      costGstInclusive: costGstInclusive,
      isGstRegistered: isGstRegistered,
    );

    final mrpValidationError =
        PricingCalculator.validateSellingPriceVsMrp(mrp, sellingPrice);

    final marginPct = pricing.marginPercent;
    final profit = pricing.profit;
    final profitColor = (profit ?? 0) >= 0 ? AppColors.primary : AppColors.error;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppColors.primaryLighter,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: const Icon(
                  Icons.calculate_outlined,
                  size: 18,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Live Pricing & Margin',
                      style: AppTypography.titleSmall.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Selling price is GST-inclusive; margins use pre-tax base',
                      style: AppTypography.caption.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              AppBadge(
                label: 'GST ${gstRate.toStringAsFixed(gstRate % 1 == 0 ? 0 : 1)}%',
                variant: BadgeVariant.info,
                showDot: false,
              ),
            ],
          ),

          if (mrpValidationError != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.errorBg,
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: AppColors.error,
                    size: 18,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      mrpValidationError,
                      style: AppTypography.caption.copyWith(
                        color: AppColors.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: AppSpacing.md),

          // Highlight Strip: Selling Price vs Profit & Margin
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm + 2),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(color: AppColors.borderLight),
            ),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Effective Selling',
                          style: AppTypography.caption.copyWith(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '₹${pricing.sellingPrice.toStringAsFixed(2)}',
                          style: AppTypography.h4.copyWith(
                            fontFamily: AppTypography.fontMono,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        if (mrp != null && mrp! > 0)
                          Text(
                            'MRP ₹${mrp!.toStringAsFixed(2)}',
                            style: AppTypography.caption.copyWith(
                              color: AppColors.textMuted,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                  VerticalDivider(
                    width: AppSpacing.lg,
                    color: AppColors.border,
                    thickness: 1,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Unit Profit',
                          style: AppTypography.caption.copyWith(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              profit != null
                                  ? '₹${profit.toStringAsFixed(2)}'
                                  : '--',
                              style: AppTypography.h4.copyWith(
                                fontFamily: AppTypography.fontMono,
                                color: profit != null
                                    ? profitColor
                                    : AppColors.textSecondary,
                              ),
                            ),
                            if (marginPct != null)
                              AppBadge(
                                label: '${marginPct.toStringAsFixed(1)}%',
                                variant: marginPct >= 20
                                    ? BadgeVariant.success
                                    : marginPct >= 10
                                        ? BadgeVariant.warning
                                        : BadgeVariant.error,
                                showDot: false,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          // Full-width Key/Value Breakdown Rows
          _buildRow(
            'Taxable Base Price',
            '₹${pricing.tax.taxableValue.toStringAsFixed(2)}',
            isBold: true,
          ),
          _divider(),
          _buildRow(
            'GST (${pricing.tax.gstRate.toStringAsFixed(pricing.tax.gstRate % 1 == 0 ? 0 : 1)}%)',
            '₹${pricing.tax.gstAmount.toStringAsFixed(2)}',
            subtext:
                'CGST ₹${pricing.tax.cgst.toStringAsFixed(2)} + SGST ₹${pricing.tax.sgst.toStringAsFixed(2)}',
          ),
          _divider(),
          _buildRow(
            'Base Cost Price',
            pricing.baseCostPrice != null
                ? '₹${pricing.baseCostPrice!.toStringAsFixed(2)}'
                : 'Not set',
            subtext: costPrice > 0
                ? (costGstInclusive ? 'Entered GST-inclusive' : 'Entered GST-exclusive')
                : null,
          ),
          if (pricing.discountAmount > 0) ...[
            _divider(),
            _buildRow(
              'Discount Applied',
              '-₹${pricing.discountAmount.toStringAsFixed(2)}',
              color: AppColors.primary,
            ),
          ],
          if (pricing.customerSaving > 0) ...[
            _divider(),
            _buildRow(
              'Customer Savings vs MRP',
              '₹${pricing.customerSaving.toStringAsFixed(2)} (${pricing.offMrpPercent}% off)',
              color: AppColors.accent,
              isBold: true,
            ),
          ],
        ],
      ),
    );
  }

  Widget _divider() => const Divider(height: 16, color: AppColors.borderLight);

  Widget _buildRow(
    String label,
    String value, {
    bool isBold = false,
    Color? color,
    String? subtext,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              if (subtext != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtext,
                  style: AppTypography.caption.copyWith(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          value,
          textAlign: TextAlign.right,
          style: AppTypography.bodySmall.copyWith(
            fontFamily: AppTypography.fontMono,
            fontWeight: isBold ? FontWeight.w700 : FontWeight.w600,
            color: color ?? AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}
