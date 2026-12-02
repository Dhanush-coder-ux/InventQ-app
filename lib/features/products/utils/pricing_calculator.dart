import 'dart:math' as math;

/// Core Pricing & Tax Calculation Engine
/// Ported exactly from React `pricing.ts` maintaining the 3 Core Rules
/// and exact rounding behaviors.
class TaxSplit {
  final double inclusivePrice;
  final double taxableValue;
  final double gstAmount;
  final double cgst;
  final double sgst;
  final double gstRate;

  const TaxSplit({
    required this.inclusivePrice,
    required this.taxableValue,
    required this.gstAmount,
    required this.cgst,
    required this.sgst,
    required this.gstRate,
  });

  Map<String, dynamic> toJson() => {
        'inclusivePrice': inclusivePrice,
        'taxableValue': taxableValue,
        'gstAmount': gstAmount,
        'cgst': cgst,
        'sgst': sgst,
        'gstRate': gstRate,
      };
}

class ProfitMarginResult {
  final double baseSellingPrice;
  final double baseBuyingPrice;
  final double profit;
  final double marginPercent;

  const ProfitMarginResult({
    required this.baseSellingPrice,
    required this.baseBuyingPrice,
    required this.profit,
    required this.marginPercent,
  });
}

class ProductEffectivePricing {
  final double? mrp;
  final double sellingPrice;
  final double discountPercent;
  final double discountAmount;
  final double finalPrice;
  final double effectivePrice;
  final bool isOfferExpired;
  final TaxSplit tax;
  final double customerSaving;
  final double offMrpPercent;
  final double? profit;
  final double? marginPercent;
  final double? baseCostPrice;
  final bool isGstRegistered;

  const ProductEffectivePricing({
    this.mrp,
    required this.sellingPrice,
    required this.discountPercent,
    required this.discountAmount,
    required this.finalPrice,
    required this.effectivePrice,
    required this.isOfferExpired,
    required this.tax,
    required this.customerSaving,
    required this.offMrpPercent,
    this.profit,
    this.marginPercent,
    this.baseCostPrice,
    required this.isGstRegistered,
  });
}

class PricingCalculator {
  PricingCalculator._();

  static double _roundToTwoDecimals(double val) {
    return (val * 100).round() / 100.0;
  }

  static double _roundToOneDecimal(double val) {
    return (val * 10).round() / 10.0;
  }

  /// Rule 1: Extract GST from an inclusive price
  /// taxable = inclusive / (1 + gstRate / 100), gst = inclusive - taxable
  /// Round taxable to 2 decimals, derive gst as inclusive - taxable.
  static TaxSplit calculateTaxSplit(double inclusivePrice, double gstRate) {
    final cleanInclusive = math.max(0.0, inclusivePrice);
    final cleanRate = math.max(0.0, gstRate);

    if (cleanRate <= 0) {
      final roundedInclusive = _roundToTwoDecimals(cleanInclusive);
      return TaxSplit(
        inclusivePrice: roundedInclusive,
        taxableValue: roundedInclusive,
        gstAmount: 0.0,
        cgst: 0.0,
        sgst: 0.0,
        gstRate: 0.0,
      );
    }

    final taxableValue =
        _roundToTwoDecimals(cleanInclusive / (1.0 + (cleanRate / 100.0)));
    final gstAmount = _roundToTwoDecimals(cleanInclusive - taxableValue);
    final cgst = _roundToTwoDecimals(gstAmount / 2.0);
    final sgst = _roundToTwoDecimals(gstAmount - cgst); // ensures cgst + sgst == gstAmount

    return TaxSplit(
      inclusivePrice: _roundToTwoDecimals(cleanInclusive),
      taxableValue: taxableValue,
      gstAmount: gstAmount,
      cgst: cgst,
      sgst: sgst,
      gstRate: cleanRate,
    );
  }

  /// Rule 2 & 3: Product Level Effective Price, Discount & Margin
  /// Selling price is always INCLUSIVE of GST.
  static ProductEffectivePricing calculateProductEffectivePrice({
    double? mrp,
    required double sellingPrice,
    required double gstRate,
    String discountType = 'percent',
    double? discountPercent,
    double? discountAmount,
    DateTime? offerValidUntil,
    double? costPrice,
    bool costGstInclusive = false,
    bool isGstRegistered = true,
  }) {
    final cleanSp = math.max(0.0, sellingPrice);
    final effectiveGstRate = isGstRegistered ? math.max(0.0, gstRate) : 0.0;
    final cleanMrp = (mrp != null && mrp > 0) ? mrp : null;

    // Check offer validity
    bool isOfferExpired = false;
    if (offerValidUntil != null) {
      final now = DateTime.now();
      final expiryEndOfDay = DateTime(
        offerValidUntil.year,
        offerValidUntil.month,
        offerValidUntil.day,
        23,
        59,
        59,
        999,
      );
      if (now.isAfter(expiryEndOfDay)) {
        isOfferExpired = true;
      }
    }

    double cleanDiscPct = 0.0;
    double resolvedDiscAmount = 0.0;
    if (!isOfferExpired && cleanSp > 0) {
      if (discountType.trim().toLowerCase() == 'price' &&
          discountAmount != null &&
          discountAmount > 0) {
        resolvedDiscAmount = _roundToTwoDecimals(
          math.min(cleanSp * 0.9999, math.max(0.0, discountAmount)),
        );
        cleanDiscPct = _roundToTwoDecimals((resolvedDiscAmount / cleanSp) * 100.0);
      } else if (discountPercent != null && discountPercent > 0) {
        cleanDiscPct = math.max(0.0, math.min(99.99, discountPercent));
        resolvedDiscAmount = _roundToTwoDecimals(cleanSp * cleanDiscPct / 100.0);
      }
    }
    final finalPrice = _roundToTwoDecimals(math.max(0.0, cleanSp - resolvedDiscAmount));

    // Selling price is ALWAYS inclusive of GST.
    // Tax split is extracted from the inclusive finalPrice (Rule 1).
    final tax = calculateTaxSplit(finalPrice, effectiveGstRate);

    // MRP Savings
    double customerSaving = 0.0;
    double offMrpPercent = 0.0;
    if (cleanMrp != null && cleanMrp > finalPrice) {
      customerSaving = _roundToTwoDecimals(cleanMrp - finalPrice);
      offMrpPercent = _roundToOneDecimal(((cleanMrp - finalPrice) / cleanMrp) * 100.0);
    }

    // Profit calculation:
    // Both selling and buying values used for profit and margin must be pre-GST base values:
    // Selling base price = tax.taxableValue
    // Buying base price = costPrice (if inclusive, clean base is extracted via calculateTaxSplit)
    double? baseCostPrice;
    if (costPrice != null && costPrice > 0) {
      baseCostPrice = (costGstInclusive && effectiveGstRate > 0)
          ? calculateTaxSplit(costPrice, effectiveGstRate).taxableValue
          : costPrice;
    }

    double? profit;
    double? marginPercent;
    if (baseCostPrice != null && baseCostPrice > 0) {
      profit = _roundToTwoDecimals(tax.taxableValue - baseCostPrice);
      if (tax.taxableValue > 0) {
        marginPercent = _roundToOneDecimal(
            ((tax.taxableValue - baseCostPrice) / tax.taxableValue) * 100.0);
      }
    }

    return ProductEffectivePricing(
      mrp: cleanMrp,
      sellingPrice: cleanSp,
      discountPercent: cleanDiscPct,
      discountAmount: resolvedDiscAmount,
      finalPrice: finalPrice,
      effectivePrice: finalPrice,
      isOfferExpired: isOfferExpired,
      tax: tax,
      customerSaving: customerSaving,
      offMrpPercent: offMrpPercent,
      profit: profit,
      marginPercent: marginPercent,
      baseCostPrice: baseCostPrice,
      isGstRegistered: isGstRegistered,
    );
  }

  /// Calculates profit and profit margin percentage using pre-GST base values.
  /// Rule 3:
  /// Base Selling Price: Sell Price excluding GST (taxable value)
  /// Base Buying Price: Buy Price excluding GST (base cost)
  /// Profit = Base Selling Price - Base Buying Price
  /// Margin % = (Profit / Base Selling Price) * 100
  static ProfitMarginResult calculateProfitAndMargin({
    required double sellingPrice,
    required double buyingPrice,
    double gstRate = 0.0,
    bool sellingGstInclusive = true,
    bool buyingGstInclusive = false,
    bool isGstRegistered = true,
  }) {
    final effectiveGstRate = isGstRegistered ? math.max(0.0, gstRate) : 0.0;
    final rawSp = math.max(0.0, sellingPrice);
    final rawBp = math.max(0.0, buyingPrice);

    final baseSellingPrice = (sellingGstInclusive && effectiveGstRate > 0)
        ? calculateTaxSplit(rawSp, effectiveGstRate).taxableValue
        : rawSp;

    final baseBuyingPrice = (buyingGstInclusive && effectiveGstRate > 0)
        ? calculateTaxSplit(rawBp, effectiveGstRate).taxableValue
        : rawBp;

    final hasCost = rawBp > 0;
    final profit = hasCost ? _roundToTwoDecimals(baseSellingPrice - baseBuyingPrice) : 0.0;
    final marginPercent = (hasCost && baseSellingPrice > 0)
        ? _roundToOneDecimal((profit / baseSellingPrice) * 100.0)
        : 0.0;

    return ProfitMarginResult(
      baseSellingPrice: baseSellingPrice,
      baseBuyingPrice: baseBuyingPrice,
      profit: profit,
      marginPercent: marginPercent,
    );
  }

  /// Validates Rule 2: Selling price cannot exceed MRP
  static String? validateSellingPriceVsMrp(double? mrp, double sellingPrice) {
    if (mrp != null && mrp > 0 && sellingPrice > mrp) {
      return 'Selling price (₹${sellingPrice.toStringAsFixed(2)}) cannot exceed MRP (₹${mrp.toStringAsFixed(2)})';
    }
    return null;
  }
}
