import 'dart:math' as math;

enum DiscountMode {
  fixedAmount,
  percentage;

  String get symbol => this == DiscountMode.percentage ? '%' : '₹';
}

class BillDiscount {
  final DiscountMode mode;
  final double value;

  const BillDiscount({
    this.mode = DiscountMode.fixedAmount,
    this.value = 0.0,
  });

  Map<String, dynamic> toJson() => {
    'mode': mode == DiscountMode.percentage ? '%' : '₹',
    'value': value,
  };
}

class ItemPricingInput {
  final String id;
  final String inventoryId;
  final String name;
  final String code;
  final double qty;
  final double sellingPrice; // Inclusive
  final double? mrp;
  final double gstRate;
  final double productDiscountPercent;
  final DiscountMode lineDiscountMode;
  final double lineDiscountValue;
  final double? costPrice;

  const ItemPricingInput({
    required this.id,
    required this.inventoryId,
    required this.name,
    required this.code,
    required this.qty,
    required this.sellingPrice,
    this.mrp,
    this.gstRate = 18.0,
    this.productDiscountPercent = 0.0,
    this.lineDiscountMode = DiscountMode.fixedAmount,
    this.lineDiscountValue = 0.0,
    this.costPrice,
  });
}

class LineCalculationResult {
  final String id;
  final String inventoryId;
  final String name;
  final String code;
  final double qty;
  final double sellingPrice;
  final double? mrp;
  final double productDiscountAmount;
  final DiscountMode lineDiscountMode;
  final double lineDiscountValue;
  final double lineDiscountAmount;
  final double billDiscountShare;
  final double finalInclusive;
  final double taxableValue;
  final double gstRate;
  final double gstAmount;
  final double cgst;
  final double sgst;
  final double? costPrice;

  const LineCalculationResult({
    required this.id,
    required this.inventoryId,
    required this.name,
    required this.code,
    required this.qty,
    required this.sellingPrice,
    this.mrp,
    this.productDiscountAmount = 0.0,
    this.lineDiscountMode = DiscountMode.fixedAmount,
    this.lineDiscountValue = 0.0,
    this.lineDiscountAmount = 0.0,
    this.billDiscountShare = 0.0,
    required this.finalInclusive,
    required this.taxableValue,
    required this.gstRate,
    required this.gstAmount,
    required this.cgst,
    required this.sgst,
    this.costPrice,
  });
}

class TaxGroupBreakdown {
  final double rate;
  final double taxable;
  final double gstAmount;
  final double cgst;
  final double sgst;

  const TaxGroupBreakdown({
    required this.rate,
    required this.taxable,
    required this.gstAmount,
    required this.cgst,
    required this.sgst,
  });

  Map<String, dynamic> toJson() => {
    'rate': rate,
    'taxable': taxable,
    'gst_amount': gstAmount,
    'cgst': cgst,
    'sgst': sgst,
  };
}

class BillTotals {
  final double baseSubtotal;
  final double subtotal;
  final double productDiscountTotal;
  final double lineDiscountTotal;
  final double billDiscountTotal;
  final double totalDiscountGiven;
  final double totalTaxable;
  final double totalGst;
  final double gross;
  final double roundOff;
  final double payable;
  final double totalMrp;
  final double totalSavings;
  final double totalQty;
  final List<LineCalculationResult> lines;
  final List<TaxGroupBreakdown> taxGroups;

  const BillTotals({
    required this.baseSubtotal,
    required this.subtotal,
    required this.productDiscountTotal,
    required this.lineDiscountTotal,
    required this.billDiscountTotal,
    required this.totalDiscountGiven,
    required this.totalTaxable,
    required this.totalGst,
    required this.gross,
    required this.roundOff,
    required this.payable,
    required this.totalMrp,
    required this.totalSavings,
    required this.totalQty,
    this.lines = const [],
    this.taxGroups = const [],
  });

  Map<String, dynamic> toJson() => {
    'base_subtotal': baseSubtotal,
    'subtotal': subtotal,
    'product_discount_total': productDiscountTotal,
    'line_discount_total': lineDiscountTotal,
    'bill_discount_total': billDiscountTotal,
    'total_discount_given': totalDiscountGiven,
    'taxable_amount': totalTaxable,
    'gst_amount': totalGst,
    'gross': gross,
    'round_off': roundOff,
    'total': payable,
    'payable': payable,
    'total_mrp': totalMrp,
    'customer_savings': totalSavings,
    'total_quantity': totalQty,
    'tax_groups': taxGroups.map((tg) => tg.toJson()).toList(),
  };
}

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
}

class PricingCalculator {
  PricingCalculator._();

  static double round2(double val) => (val * 100).round() / 100.0;
  static double round1(double val) => (val * 10).round() / 10.0;

  /// Rule 1: Extract GST from an inclusive price
  static TaxSplit calculateTaxSplit(double inclusivePrice, double gstRate) {
    final cleanInclusive = math.max(0.0, inclusivePrice);
    final cleanRate = math.max(0.0, gstRate);

    if (cleanRate <= 0) {
      final r = round2(cleanInclusive);
      return TaxSplit(
        inclusivePrice: r,
        taxableValue: r,
        gstAmount: 0.0,
        cgst: 0.0,
        sgst: 0.0,
        gstRate: 0.0,
      );
    }

    final taxableValue = round2(cleanInclusive / (1.0 + (cleanRate / 100.0)));
    final gstAmount = round2(cleanInclusive - taxableValue);
    final cgst = round2(gstAmount / 2.0);
    final sgst = round2(gstAmount - cgst);

    return TaxSplit(
      inclusivePrice: round2(cleanInclusive),
      taxableValue: taxableValue,
      gstAmount: gstAmount,
      cgst: cgst,
      sgst: sgst,
      gstRate: cleanRate,
    );
  }

  /// Complete 3-tier bill calculation ported exactly from React pricing.ts
  static BillTotals calculateBillTotals(
    List<ItemPricingInput> items,
    BillDiscount billDiscount,
  ) {
    if (items.isEmpty) {
      return const BillTotals(
        baseSubtotal: 0.0,
        subtotal: 0.0,
        productDiscountTotal: 0.0,
        lineDiscountTotal: 0.0,
        billDiscountTotal: 0.0,
        totalDiscountGiven: 0.0,
        totalTaxable: 0.0,
        totalGst: 0.0,
        gross: 0.0,
        roundOff: 0.0,
        payable: 0.0,
        totalMrp: 0.0,
        totalSavings: 0.0,
        totalQty: 0.0,
      );
    }

    double baseSubtotal = 0.0;
    double productDiscountTotal = 0.0;
    double lineDiscountTotal = 0.0;
    double totalMrp = 0.0;
    double totalQty = 0.0;

    final initialLines = <Map<String, dynamic>>[];

    for (final it in items) {
      final lineBase = round2(it.sellingPrice * it.qty);
      baseSubtotal += lineBase;
      totalQty += it.qty;

      if (it.mrp != null && it.mrp! > 0) {
        totalMrp += round2(it.mrp! * it.qty);
      } else {
        totalMrp += lineBase;
      }

      // Level 1: Product Discount
      double prodDisc = 0.0;
      if (it.productDiscountPercent > 0) {
        prodDisc = round2(lineBase * (it.productDiscountPercent / 100.0));
      }
      productDiscountTotal += prodDisc;

      // Level 2: Line Discount
      final afterProd = round2(lineBase - prodDisc);
      double lineDisc = 0.0;
      if (it.lineDiscountValue > 0) {
        if (it.lineDiscountMode == DiscountMode.percentage) {
          lineDisc = round2(afterProd * (it.lineDiscountValue / 100.0));
        } else {
          lineDisc = math.min(afterProd, it.lineDiscountValue);
        }
      }
      lineDiscountTotal += lineDisc;

      final netBeforeBill = round2(afterProd - lineDisc);
      initialLines.add({
        'item': it,
        'prodDisc': prodDisc,
        'lineDisc': lineDisc,
        'netBeforeBill': netBeforeBill,
      });
    }

    final subtotal = round2(baseSubtotal - productDiscountTotal - lineDiscountTotal);

    // Level 3: Overall Bill Discount
    double billDiscountTotal = 0.0;
    if (billDiscount.value > 0 && subtotal > 0) {
      if (billDiscount.mode == DiscountMode.percentage) {
        billDiscountTotal = round2(subtotal * (billDiscount.value / 100.0));
      } else {
        billDiscountTotal = math.min(subtotal, billDiscount.value);
      }
    }

    // Pro-rata distribution of bill discount
    final finalLines = <LineCalculationResult>[];
    final taxGroupsMap = <double, Map<String, double>>{};
    double totalTaxable = 0.0;
    double totalGst = 0.0;
    double gross = 0.0;

    for (int i = 0; i < initialLines.length; i++) {
      final entry = initialLines[i];
      final it = entry['item'] as ItemPricingInput;
      final prodDisc = entry['prodDisc'] as double;
      final lineDisc = entry['lineDisc'] as double;
      final netBeforeBill = entry['netBeforeBill'] as double;

      double billShare = 0.0;
      if (billDiscountTotal > 0 && subtotal > 0) {
        if (i == initialLines.length - 1) {
          // Remainder to avoid rounding drift
          final priorShares = finalLines.fold(0.0, (sum, l) => sum + l.billDiscountShare);
          billShare = round2(billDiscountTotal - priorShares);
        } else {
          billShare = round2(billDiscountTotal * (netBeforeBill / subtotal));
        }
      }

      final finalInclusive = round2(math.max(0.0, netBeforeBill - billShare));
      gross += finalInclusive;

      final taxSplit = calculateTaxSplit(finalInclusive, it.gstRate);
      totalTaxable += taxSplit.taxableValue;
      totalGst += taxSplit.gstAmount;

      // Group tax
      final group = taxGroupsMap.putIfAbsent(
        it.gstRate,
        () => {'taxable': 0.0, 'gst': 0.0, 'cgst': 0.0, 'sgst': 0.0},
      );
      group['taxable'] = round2(group['taxable']! + taxSplit.taxableValue);
      group['gst'] = round2(group['gst']! + taxSplit.gstAmount);
      group['cgst'] = round2(group['cgst']! + taxSplit.cgst);
      group['sgst'] = round2(group['sgst']! + taxSplit.sgst);

      finalLines.add(
        LineCalculationResult(
          id: it.id,
          inventoryId: it.inventoryId,
          name: it.name,
          code: it.code,
          qty: it.qty,
          sellingPrice: it.sellingPrice,
          mrp: it.mrp,
          productDiscountAmount: prodDisc,
          lineDiscountMode: it.lineDiscountMode,
          lineDiscountValue: it.lineDiscountValue,
          lineDiscountAmount: lineDisc,
          billDiscountShare: billShare,
          finalInclusive: finalInclusive,
          taxableValue: taxSplit.taxableValue,
          gstRate: it.gstRate,
          gstAmount: taxSplit.gstAmount,
          cgst: taxSplit.cgst,
          sgst: taxSplit.sgst,
          costPrice: it.costPrice,
        ),
      );
    }

    gross = round2(gross);
    final payable = gross.roundToDouble();
    final roundOff = round2(payable - gross);
    final totalDiscountGiven = round2(productDiscountTotal + lineDiscountTotal + billDiscountTotal);
    final totalSavings = round2(math.max(0.0, totalMrp - payable));

    final taxGroups = taxGroupsMap.entries.map((e) {
      return TaxGroupBreakdown(
        rate: e.key,
        taxable: e.value['taxable']!,
        gstAmount: e.value['gst']!,
        cgst: e.value['cgst']!,
        sgst: e.value['sgst']!,
      );
    }).toList();

    return BillTotals(
      baseSubtotal: round2(baseSubtotal),
      subtotal: subtotal,
      productDiscountTotal: round2(productDiscountTotal),
      lineDiscountTotal: round2(lineDiscountTotal),
      billDiscountTotal: round2(billDiscountTotal),
      totalDiscountGiven: totalDiscountGiven,
      totalTaxable: round2(totalTaxable),
      totalGst: round2(totalGst),
      gross: gross,
      roundOff: roundOff,
      payable: payable,
      totalMrp: round2(totalMrp),
      totalSavings: totalSavings,
      totalQty: totalQty,
      lines: finalLines,
      taxGroups: taxGroups,
    );
  }
}
