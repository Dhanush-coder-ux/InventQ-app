import 'dart:math' as math;
import '../../products/utils/pricing_calculator.dart';
import '../data/models/purchase_model.dart';

class PurchaseRowCalculation {
  final double rowBaseCost;
  final double rowGstPerUnit;
  final double rowSubtotal;
  final double rowGstTotal;
  final double rowGrandTotal;
  final double allocTotal;
  final double allocPerUnit;
  final double landedCostPerUnit;
  final double landedCostTotal;
  final double sellingPriceInclusive;
  final double profitAmount;
  final double marginPercent;
  final bool isExceedingMrp;

  const PurchaseRowCalculation({
    required this.rowBaseCost,
    required this.rowGstPerUnit,
    required this.rowSubtotal,
    required this.rowGstTotal,
    required this.rowGrandTotal,
    required this.allocTotal,
    required this.allocPerUnit,
    required this.landedCostPerUnit,
    required this.landedCostTotal,
    required this.sellingPriceInclusive,
    required this.profitAmount,
    required this.marginPercent,
    required this.isExceedingMrp,
  });
}

class PurchaseSummaryCalculation {
  final double totalQty;
  final double subtotal;
  final double totalGst;
  final Map<double, double> gstBreakdown;
  final double totalCharges;
  final double grandTotal;
  final double outstanding;
  final double totalLandedCost;
  final List<PurchaseRowCalculation> rows;

  const PurchaseSummaryCalculation({
    required this.totalQty,
    required this.subtotal,
    required this.totalGst,
    required this.gstBreakdown,
    required this.totalCharges,
    required this.grandTotal,
    required this.outstanding,
    required this.totalLandedCost,
    required this.rows,
  });
}

/// Exact port of React `PurchaseForm.tsx`, `InventoryItemsCard.tsx`,
/// `GrnForm.tsx`, `ReceiveGoodsForm.tsx`, and `PurchaseDetail.tsx` math.
class PurchaseCalculator {
  PurchaseCalculator._();

  static double _round2(double v) => (v * 100).round() / 100.0;

  static double resolveInitialSellingPrice(double? sellPrice, double? mrp) {
    if (sellPrice != null && sellPrice > 0) return sellPrice;
    if (mrp != null && mrp > 0) return mrp;
    return 0.0;
  }

  static PurchaseSummaryCalculation calculateSummary({
    required List<PurchaseItemModel> items,
    double transportCharge = 0.0,
    double otherCharge = 0.0,
    ChargeAllocationMethod allocationMethod = ChargeAllocationMethod.byValue,
    GstPricingMode gstMode = GstPricingMode.inclusive,
    bool isGstRegistered = true,
    double paidAmount = 0.0,
    bool includeChargesInGrandTotal = false, // matches React phase7Mappers/GrnForm/PurchaseDetail
  }) {
    double totalQty = 0.0;
    double subtotal = 0.0;
    double totalGst = 0.0;
    double totalWithGst = 0.0;
    final Map<double, double> gstBreakdown = {};

    final List<({double baseCost, double gstPerUnit, double lineWithGst})> prelim = [];

    for (final item in items) {
      final q = math.max(0.0, item.quantity);
      final c = math.max(0.0, item.buyPrice);
      final r = math.max(0.0, item.gstRate);

      final rowBaseCost = gstMode == GstPricingMode.inclusive
          ? (r > 0 ? c / (1.0 + r / 100.0) : c)
          : c;
      final rowGstPerUnit = gstMode == GstPricingMode.inclusive
          ? (c - rowBaseCost)
          : (c * (r / 100.0));

      totalQty += q;
      final lineSub = q * rowBaseCost;
      final lineGst = q * rowGstPerUnit;
      final lineWithGst = lineSub + lineGst;
      subtotal += lineSub;
      totalGst += lineGst;
      totalWithGst += lineWithGst;
      if (r > 0 && lineGst > 0) {
        gstBreakdown[r] = _round2((gstBreakdown[r] ?? 0.0) + lineGst);
      }

      prelim.add((baseCost: rowBaseCost, gstPerUnit: rowGstPerUnit, lineWithGst: lineWithGst));
    }

    final totalCharges = math.max(0.0, transportCharge) + math.max(0.0, otherCharge);
    final List<PurchaseRowCalculation> rowResults = [];
    double allocatedRunning = 0.0;

    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      final q = math.max(0.0, item.quantity);
      final baseCost = prelim[i].baseCost;
      final gstPerUnit = prelim[i].gstPerUnit;
      final lineWithGst = prelim[i].lineWithGst;
      final r = math.max(0.0, item.gstRate);

      double allocTotal = 0.0;
      if (totalCharges > 0 && items.isNotEmpty) {
        if (allocationMethod == ChargeAllocationMethod.none) {
          allocTotal = 0.0;
        } else if (i == items.length - 1) {
          // Last-row rounding remainder adjustment so allocated shares sum exactly to totalCharges
          allocTotal = _round2(math.max(0.0, totalCharges - allocatedRunning));
        } else {
          switch (allocationMethod) {
            case ChargeAllocationMethod.none:
              allocTotal = 0.0;
              break;
            case ChargeAllocationMethod.byUnit:
              if (totalQty > 0) allocTotal = _round2((q / totalQty) * totalCharges);
              break;
            case ChargeAllocationMethod.byValue:
              if (totalWithGst > 0) {
                allocTotal = _round2((lineWithGst / totalWithGst) * totalCharges);
              } else if (totalQty > 0) {
                allocTotal = _round2((q / totalQty) * totalCharges);
              } else {
                allocTotal = _round2(totalCharges / items.length);
              }
              break;
            case ChargeAllocationMethod.equally:
              allocTotal = _round2(totalCharges / items.length);
              break;
          }
          allocatedRunning = _round2(allocatedRunning + allocTotal);
        }
      }

      final allocPerUnit = q > 0 ? (allocTotal / q) : allocTotal;
      final landedPerUnit = isGstRegistered
          ? (baseCost + allocPerUnit)
          : (baseCost + gstPerUnit + allocPerUnit);
      final landedTotal = q * landedPerUnit;

      double sellingPriceIncl = math.max(0.0, item.sellingPrice);
      if (item.marginType == MarginInputMode.percent && (item.marginValue ?? 0) > 0) {
        final m = item.marginValue!;
        final computedBase = m < 100 ? landedPerUnit / (1.0 - m / 100.0) : landedPerUnit * (1.0 + m / 100.0);
        sellingPriceIncl = _round2(computedBase * (1.0 + (isGstRegistered ? r : 0.0) / 100.0));
      } else if (item.marginType == MarginInputMode.amount && (item.marginValue ?? 0) > 0) {
        final computedBase = landedPerUnit + item.marginValue!;
        sellingPriceIncl = _round2(computedBase * (1.0 + (isGstRegistered ? r : 0.0) / 100.0));
      }

      final profitData = PricingCalculator.calculateProfitAndMargin(
        sellingPrice: sellingPriceIncl,
        buyingPrice: landedPerUnit,
        gstRate: r,
        sellingGstInclusive: true,
        buyingGstInclusive: false,
        isGstRegistered: isGstRegistered,
      );

      final isExceedingMrp = item.mrp != null && item.mrp! > 0 && sellingPriceIncl > item.mrp!;

      rowResults.add(
        PurchaseRowCalculation(
          rowBaseCost: _round2(baseCost),
          rowGstPerUnit: _round2(gstPerUnit),
          rowSubtotal: _round2(q * baseCost),
          rowGstTotal: _round2(q * gstPerUnit),
          rowGrandTotal: _round2(q * (baseCost + gstPerUnit)),
          allocTotal: _round2(allocTotal),
          allocPerUnit: _round2(allocPerUnit),
          landedCostPerUnit: _round2(landedPerUnit),
          landedCostTotal: _round2(landedTotal),
          sellingPriceInclusive: _round2(sellingPriceIncl),
          profitAmount: profitData.profit,
          marginPercent: profitData.marginPercent,
          isExceedingMrp: isExceedingMrp,
        ),
      );
    }

    final roundedSub = _round2(subtotal);
    final roundedGst = _round2(totalGst);
    final rawGrand = includeChargesInGrandTotal
        ? (roundedSub + roundedGst + totalCharges).roundToDouble()
        : _round2(roundedSub + roundedGst);
    final outstanding = _round2(math.max(0.0, rawGrand - math.max(0.0, paidAmount)));
    final totalLandedCost = _round2(
      isGstRegistered ? (roundedSub + totalCharges) : (roundedSub + roundedGst + totalCharges),
    );

    return PurchaseSummaryCalculation(
      totalQty: totalQty,
      subtotal: roundedSub,
      totalGst: roundedGst,
      gstBreakdown: gstBreakdown,
      totalCharges: _round2(totalCharges),
      grandTotal: rawGrand,
      outstanding: outstanding,
      totalLandedCost: totalLandedCost,
      rows: rowResults,
    );
  }

  /// Derives PO status after applying `receivingNowByItemId`.
  static PurchaseStatus derivePoStatus(
    List<PurchaseItemModel> poItems, {
    Map<String, double> receivingNowByItemId = const {},
  }) {
    if (poItems.isEmpty) return PurchaseStatus.pending;
    bool allFull = true;
    bool anyReceived = false;

    for (final item in poItems) {
      final nowQty = math.max(0.0, receivingNowByItemId[item.id] ?? 0.0);
      final cumulativeReceived = item.receivedQty + nowQty;
      if (cumulativeReceived > 0) anyReceived = true;
      if (cumulativeReceived < item.quantity) allFull = false;
    }

    if (allFull) return PurchaseStatus.completed;
    if (anyReceived) return PurchaseStatus.partial;
    return PurchaseStatus.pending;
  }

  /// Settlement split matching React `PurchaseReturnDialog` Step 3:
  /// first reduces invoice outstanding, any surplus becomes cash refund.
  static ({double adjustedAgainstOutstanding, double cashRefund}) calculateReturnSettlement({
    required double returnValue,
    required double purchaseOutstanding,
  }) {
    final cleanReturn = _round2(math.max(0.0, returnValue));
    final cleanOutstanding = _round2(math.max(0.0, purchaseOutstanding));
    final adjusted = _round2(math.min(cleanOutstanding, cleanReturn));
    final cashRefund = _round2(math.max(0.0, cleanReturn - adjusted));
    return (adjustedAgainstOutstanding: adjusted, cashRefund: cashRefund);
  }

  static PurchasePaymentStatus derivePaymentStatus({
    required PurchaseStatus status,
    required double effectiveNetTotal,
    required double paidAmount,
  }) {
    if (status == PurchaseStatus.cancelled) return PurchasePaymentStatus.cancelled;
    if (status == PurchaseStatus.draft) return PurchasePaymentStatus.draft;
    if (paidAmount >= effectiveNetTotal - 0.01) return PurchasePaymentStatus.paid;
    if (paidAmount > 0.01) return PurchasePaymentStatus.partial;
    return PurchasePaymentStatus.pending;
  }
}
