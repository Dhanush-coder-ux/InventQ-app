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
  final double discountPercent;
  final DateTime? offerValidUntil;

  const PricingCalculatorCard({
    super.key,
    required this.sellingPrice,
    this.mrp,
    required this.costPrice,
    required this.gstRate,
    this.costGstInclusive = false,
    this.discountPercent = 0.0,
    this.offerValidUntil,
  });

  @override
  Widget build(BuildContext context) {
    final pricing = PricingCalculator.calculateProductEffectivePrice(
      mrp: mrp,
      sellingPrice: sellingPrice,
      gstRate: gstRate,
      discountPercent: discountPercent,
      offerValidUntil: offerValidUntil,
      costPrice: costPrice > 0 ? costPrice : null,
      costGstInclusive: costGstInclusive,
      isGstRegistered: true,
    );

    final mrpValidationError =
        PricingCalculator.validateSellingPriceVsMrp(mrp, sellingPrice);

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.calculate_outlined,
                size: 20,
                color: AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'Live Pricing & Margin Breakdown',
                  style: AppTypography.titleSmall.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Rule: Selling price is GST-inclusive. Margins use pre-tax base values.',
            style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(),
          const SizedBox(height: AppSpacing.xs),

          // MRP Violation Warning (Rule 2)
          if (mrpValidationError != null) ...[
            Container(
              padding: const EdgeInsets.all(AppSpacing.xs),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                border: Border.all(color: AppColors.error),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      color: AppColors.error, size: 18),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      mrpValidationError,
                      style: AppTypography.caption.copyWith(
                        color: AppColors.error,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],

          // Breakdown Grid
          LayoutBuilder(
            builder: (context, constraints) {
              final col1 = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildRow('Selling Price (Incl.):', '₹${pricing.sellingPrice.toStringAsFixed(2)}'),
                  if (pricing.discountAmount > 0)
                    _buildRow('Discount Off:', '-₹${pricing.discountAmount.toStringAsFixed(2)}',
                        color: AppColors.primary),
                  _buildRow('Taxable Base Price:', '₹${pricing.tax.taxableValue.toStringAsFixed(2)}',
                      isBold: true),
                  _buildRow(
                    'GST (${pricing.tax.gstRate.toInt()}%):',
                    '₹${pricing.tax.gstAmount.toStringAsFixed(2)}',
                    subtext:
                        'CGST: ₹${pricing.tax.cgst.toStringAsFixed(2)} | SGST: ₹${pricing.tax.sgst.toStringAsFixed(2)}',
                  ),
                ],
              );

              final col2 = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildRow(
                    'Base Cost Price:',
                    pricing.baseCostPrice != null
                        ? '₹${pricing.baseCostPrice!.toStringAsFixed(2)}'
                        : 'Not set',
                  ),
                  _buildRow(
                    'Unit Profit:',
                    pricing.profit != null
                        ? '₹${pricing.profit!.toStringAsFixed(2)}'
                        : '--',
                    color: (pricing.profit ?? 0) >= 0
                        ? AppColors.primary
                        : AppColors.error,
                    isBold: true,
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      Text('Margin:', style: AppTypography.caption),
                      if (pricing.marginPercent != null)
                        AppBadge(
                          label: '${pricing.marginPercent!.toStringAsFixed(1)}%',
                          variant: pricing.marginPercent! >= 20
                              ? BadgeVariant.success
                              : pricing.marginPercent! >= 10
                                  ? BadgeVariant.warning
                                  : BadgeVariant.error,
                        )
                      else
                        Text('--', style: AppTypography.caption),
                    ],
                  ),
                  if (pricing.customerSaving > 0) ...[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      'Save ₹${pricing.customerSaving.toStringAsFixed(2)} (${pricing.offMrpPercent}%) off MRP',
                      style: AppTypography.caption.copyWith(
                        color: AppColors.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              );

              if (constraints.maxWidth < 310) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    col1,
                    const Divider(height: AppSpacing.md),
                    col2,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: col1),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: col2),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildRow(String label, String value,
      {bool isBold = false, Color? color, String? subtext}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  label,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                value,
                style: AppTypography.caption.copyWith(
                  fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
                  color: color ?? AppColors.textPrimary,
                ),
              ),
            ],
          ),
          if (subtext != null)
            Text(
              subtext,
              style: AppTypography.caption.copyWith(
                fontSize: 10,
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}
