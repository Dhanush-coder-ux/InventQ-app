/// Shared sub-unit conversion & quantity rounding utilities ported from
/// React `ReturnOrderFlow.tsx`, `InvoiceRenderer.tsx`, and `phase7Mappers.ts`.
class SubUnitConverter {
  SubUnitConverter._();

  /// Default sub-unit conversion factors matching React `DEFAULT_SUB_UNITS`.
  static const Map<String, Map<String, double>> defaultSubUnits = {
    'kg': {
      'g': 0.001,
      'gm': 0.001,
      'gram': 0.001,
      'grams': 0.001,
      'mg': 0.000001,
      'milligram': 0.000001,
      'milligrams': 0.000001,
    },
    'kilogram': {
      'g': 0.001,
      'gm': 0.001,
      'gram': 0.001,
      'grams': 0.001,
      'mg': 0.000001,
      'milligram': 0.000001,
      'milligrams': 0.000001,
    },
    'g': {'mg': 0.001, 'milligram': 0.001, 'milligrams': 0.001},
    'gram': {'mg': 0.001, 'milligram': 0.001, 'milligrams': 0.001},
    'l': {'ml': 0.001},
    'ltr': {'ml': 0.001},
    'liter': {'ml': 0.001},
    'litre': {'ml': 0.001},
    'm': {'cm': 0.01},
    'meter': {'cm': 0.01},
    'metre': {'cm': 0.01},
    'dozen': {'pcs': 1.0 / 12.0, 'pc': 1.0 / 12.0, 'piece': 1.0 / 12.0},
  };

  /// Resolves the conversion factor from [enteredUnit] to [baseUnit].
  /// Returns `1.0` when units match or no conversion is known.
  static double getUnitConversionFactor({
    required String baseUnit,
    required String enteredUnit,
    Map<String, double> customSubUnits = const {},
  }) {
    final normBase = baseUnit.trim().toLowerCase();
    final normEntered = enteredUnit.trim().toLowerCase();
    if (normBase.isEmpty || normEntered.isEmpty || normBase == normEntered) {
      return 1.0;
    }

    for (final entry in customSubUnits.entries) {
      if (entry.key.trim().toLowerCase() == normEntered && entry.value > 0) {
        return entry.value;
      }
    }

    final defaults = defaultSubUnits[normBase];
    if (defaults != null) {
      final f = defaults[normEntered];
      if (f != null && f > 0) return f;
    }
    return 1.0;
  }

  /// Sub-unit MRP conversion matching React `InvoiceRenderer.tsx` & `Billing.tsx`:
  /// `mrp / (factor || 1)` rounded to 4 decimal places.
  static double? convertMrpToSubUnit(double? mrp, double factor) {
    if (mrp == null) return null;
    final safeFactor = factor > 0 ? factor : 1.0;
    return ((mrp / safeFactor) * 10000).roundToDouble() / 10000.0;
  }

  /// Rounds return/exchange quantities to 4 decimal places with floor `0.0001`,
  /// matching React `Math.max(0.0001, Number(Number(qty || 0).toFixed(4)))`.
  static double roundQty4(double qty) {
    final rounded = (qty * 10000).roundToDouble() / 10000.0;
    return rounded < 0.0001 ? 0.0001 : rounded;
  }

  /// Pro-rates GST for a returned item against the matching order item line.
  static double proRateReturnGst({
    required double matchingItemTotal,
    required double matchingItemGst,
    required double returnItemTotal,
    double fallbackGst = 0.0,
  }) {
    if (matchingItemTotal > 0) {
      return (((matchingItemGst / matchingItemTotal) * returnItemTotal) * 100)
              .roundToDouble() /
          100.0;
    }
    return fallbackGst;
  }
}
