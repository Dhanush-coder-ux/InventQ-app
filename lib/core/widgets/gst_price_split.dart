import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../utils/currency_formatter.dart';
import '../utils/pricing_calculator.dart';

/// Result of [computeBuySellSplit] matching React `GstPriceSplit.tsx`.
class GstPriceSplitResult {
  final bool showSplit;
  final double baseAmount;
  final double gstAmount;
  final double totalAmount;
  final String modeLabel;
  final double gstRate;

  const GstPriceSplitResult({
    required this.showSplit,
    required this.baseAmount,
    required this.gstAmount,
    required this.totalAmount,
    required this.modeLabel,
    required this.gstRate,
  });
}

enum GstPriceKind { buy, sell }

/// Exact port of React `computeBuySellSplit` in `src/components/common/GstPriceSplit.tsx`.
///
/// - For [GstPriceKind.sell]: price is ALWAYS inclusive of GST; split is shown
///   ONLY when [isGstRegistered] is true and `gstRate > 0`.
/// - For [GstPriceKind.buy]: split is shown for BOTH GST-registered and
///   non-GST-registered shops according to purchase GST mode (`INCLUSIVE`
///   default vs `EXCLUSIVE`), whenever `gstRate > 0`.
GstPriceSplitResult computeBuySellSplit({
  required double price,
  required double gstRate,
  required GstPriceKind kind,
  String? gstType,
  bool? isTaxInclusive,
  bool isGstRegistered = true,
}) {
  final cleanGst = gstRate.isNaN || gstRate < 0 ? 0.0 : gstRate;

  if (kind == GstPriceKind.sell) {
    final split = PricingCalculator.calculateTaxSplit(price, cleanGst);
    return GstPriceSplitResult(
      showSplit: isGstRegistered && cleanGst > 0,
      baseAmount: split.taxableValue,
      gstAmount: split.gstAmount,
      totalAmount: price,
      modeLabel: 'Incl.',
      gstRate: cleanGst,
    );
  }

  final resolvedInclusive = isTaxInclusive ??
      ((gstType ?? 'INCLUSIVE').trim().toUpperCase() != 'EXCLUSIVE');

  if (cleanGst <= 0) {
    return GstPriceSplitResult(
      showSplit: false,
      baseAmount: price,
      gstAmount: 0.0,
      totalAmount: price,
      modeLabel: resolvedInclusive ? 'Incl.' : 'Excl.',
      gstRate: 0.0,
    );
  }

  if (resolvedInclusive) {
    final split = PricingCalculator.calculateTaxSplit(price, cleanGst);
    return GstPriceSplitResult(
      showSplit: true,
      baseAmount: split.taxableValue,
      gstAmount: split.gstAmount,
      totalAmount: price,
      modeLabel: 'Incl.',
      gstRate: cleanGst,
    );
  }

  final gstAmount = PricingCalculator.round2(price * (cleanGst / 100.0));
  return GstPriceSplitResult(
    showSplit: true,
    baseAmount: price,
    gstAmount: gstAmount,
    totalAmount: PricingCalculator.round2(price + gstAmount),
    modeLabel: 'Excl.',
    gstRate: cleanGst,
  );
}

/// Global GST Pricing Split display widget ported from React `GstPriceSplit.tsx`.
class GstPriceSplit extends StatelessWidget {
  final double? price;
  final double gstRate;
  final GstPriceKind kind;
  final String? gstType;
  final bool? isTaxInclusive;
  final bool isGstRegistered;
  final bool splitOnly;
  final String priceSuffix;
  final TextStyle? priceStyle;
  final TextStyle? splitStyle;
  final CrossAxisAlignment crossAxisAlignment;

  const GstPriceSplit({
    super.key,
    required this.price,
    this.gstRate = 0,
    required this.kind,
    this.gstType,
    this.isTaxInclusive,
    this.isGstRegistered = true,
    this.splitOnly = false,
    this.priceSuffix = '',
    this.priceStyle,
    this.splitStyle,
    this.crossAxisAlignment = CrossAxisAlignment.start,
  });

  static String _fmtRate(double rate) =>
      rate == rate.roundToDouble() ? rate.toInt().toString() : rate.toString();

  @override
  Widget build(BuildContext context) {
    final numPrice = price;
    if (numPrice == null || numPrice.isNaN || numPrice <= 0) {
      if (splitOnly) return const SizedBox.shrink();
      return Text(
        '—',
        style: priceStyle ??
            AppTypography.caption.copyWith(
              color: AppColors.textMuted,
              fontWeight: FontWeight.w600,
            ),
      );
    }

    final result = computeBuySellSplit(
      price: numPrice,
      gstRate: gstRate,
      kind: kind,
      gstType: gstType,
      isTaxInclusive: isTaxInclusive,
      isGstRegistered: isGstRegistered,
    );

    if (splitOnly && !result.showSplit) {
      return const SizedBox.shrink();
    }

    final effectivePriceStyle = priceStyle ??
        AppTypography.monoBold.copyWith(
          fontSize: 12,
          color: AppColors.textPrimary,
        );
    final effectiveSplitStyle = splitStyle ??
        AppTypography.caption.copyWith(
          fontSize: 10,
          color: AppColors.textSecondary,
          fontWeight: FontWeight.w500,
        );

    final textAlign = crossAxisAlignment == CrossAxisAlignment.end
        ? TextAlign.right
        : TextAlign.left;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: crossAxisAlignment,
      children: [
        if (!splitOnly)
          Text(
            '${CurrencyFormatter.format(numPrice)}$priceSuffix',
            textAlign: textAlign,
            style: effectivePriceStyle,
          ),
        if (result.showSplit)
          Text(
            '${CurrencyFormatter.format(result.baseAmount)} + '
            '${CurrencyFormatter.format(result.gstAmount)} GST '
            '(${_fmtRate(result.gstRate)}%)',
            textAlign: textAlign,
            style: effectiveSplitStyle,
          ),
      ],
    );
  }
}
