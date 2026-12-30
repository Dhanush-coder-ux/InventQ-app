import '../../../../core/utils/pricing_calculator.dart';
import '../../../../core/utils/sub_unit_converter.dart';
import '../../../products/data/models/product_model.dart';

class CartItemModel {
  final String id;
  final String inventoryId;
  final String name;
  final String code;
  final double price; // Inclusive unit selling price (for active unit)
  final double qty;
  final double? mrp;
  final double? costPrice;
  final double productDiscountPercent;
  final bool productDiscountEnabled;
  final bool sellAtMrp;
  final DiscountMode lineDiscountMode;
  final double lineDiscountValue;
  final double gstRate;
  final String? variantId;
  final String? variantName;
  final String? batchId;
  final String? batchNumber;
  final DateTime? expiryDate;
  final List<String> serialNumbers;
  final Map<String, String> serialIds;
  final bool isSerialTracked;
  final String unit;
  final String? baseUnit;
  final double unitFactor;
  final double? basePrice;
  final double? baseMaxStock;
  final List<ProductSubUnitModel> subUnits;
  final List<ProductVariantModel> availableVariants;
  final List<ProductBatchModel> availableBatches;
  final List<ProductSerialModel> availableSerials;
  final String hsnCode;
  final double? maxStock;
  final bool isStockTracked;

  const CartItemModel({
    required this.id,
    required this.inventoryId,
    required this.name,
    required this.code,
    required this.price,
    this.qty = 1.0,
    this.mrp,
    this.costPrice,
    this.productDiscountPercent = 0.0,
    this.productDiscountEnabled = true,
    this.sellAtMrp = false,
    this.lineDiscountMode = DiscountMode.fixedAmount,
    this.lineDiscountValue = 0.0,
    this.gstRate = 0.0,
    this.variantId,
    this.variantName,
    this.batchId,
    this.batchNumber,
    this.expiryDate,
    this.serialNumbers = const [],
    this.serialIds = const {},
    this.isSerialTracked = false,
    this.unit = 'pcs',
    this.baseUnit,
    this.unitFactor = 1.0,
    this.basePrice,
    this.baseMaxStock,
    this.subUnits = const [],
    this.availableVariants = const [],
    this.availableBatches = const [],
    this.availableSerials = const [],
    this.hsnCode = '',
    this.maxStock,
    this.isStockTracked = true,
  });

  /// Base price total for this line (Selling price * qty)
  double get baseTotal => price * qty;

  /// Whether this item has a product-level offer discount configured
  bool get hasProductDiscount => productDiscountPercent > 0;

  /// Whether a valid MRP is available to switch to
  bool get hasMrpOption => mrp != null && mrp! > 0;

  /// Product discount amount (respects ON/OFF toggle and MRP mode)
  double get productDiscountAmount {
    if (sellAtMrp || !productDiscountEnabled) return 0.0;
    final pct = productDiscountPercent.clamp(0.0, 99.99);
    if (pct <= 0) return 0.0;
    return (baseTotal * (pct / 100.0) * 100).roundToDouble() / 100.0;
  }

  /// Product discount amount when enabled (used for preview label on OFF chip)
  double get potentialProductDiscountAmount {
    final pct = productDiscountPercent.clamp(0.0, 99.99);
    if (pct <= 0) return 0.0;
    final baseUnit = (basePrice ?? price);
    return (baseUnit * qty * (pct / 100.0) * 100).roundToDouble() / 100.0;
  }

  /// Line discount amount
  double get lineDiscountAmount {
    if (lineDiscountValue <= 0) return 0.0;
    final afterProd = baseTotal - productDiscountAmount;
    if (lineDiscountMode == DiscountMode.percentage) {
      final pct = lineDiscountValue.clamp(0.0, 100.0);
      return (afterProd * (pct / 100.0) * 100).roundToDouble() / 100.0;
    }
    return lineDiscountValue.clamp(0.0, afterProd);
  }

  /// Net line total before any bill-level discount
  double get lineNetTotal => (baseTotal - productDiscountAmount - lineDiscountAmount).clamp(0.0, double.infinity);

  /// MRP scaled to the currently selected sub-unit without double conversion.
  ///
  /// Flutter stores [unitFactor] as base-units-per-sub-unit (e.g. `0.001` for
  /// `g` in `kg`), whereas React stores `factor` as sub-units-per-base-unit
  /// (`1000`). Passing `1.0 / unitFactor` to [SubUnitConverter.convertMrpToSubUnit]
  /// produces the exact same sub-unit MRP (`mrp / 1000`).
  double? get effectiveMrp {
    if (mrp == null) return null;
    final safeFactor = unitFactor > 0 ? unitFactor : 1.0;
    if (safeFactor == 1.0) return mrp;
    return SubUnitConverter.convertMrpToSubUnit(mrp, 1.0 / safeFactor);
  }

  /// Convert to pricing calculator ItemPricingInput
  ItemPricingInput toPricingInput() {
    return ItemPricingInput(
      id: id,
      inventoryId: inventoryId,
      name: name,
      code: code,
      qty: qty,
      sellingPrice: price,
      mrp: effectiveMrp,
      gstRate: gstRate,
      productDiscountPercent:
          (sellAtMrp || !productDiscountEnabled) ? 0.0 : productDiscountPercent,
      lineDiscountMode: lineDiscountMode,
      lineDiscountValue: lineDiscountValue,
      costPrice: costPrice,
    );
  }

  CartItemModel copyWith({
    String? id,
    String? inventoryId,
    String? name,
    String? code,
    double? price,
    double? qty,
    double? mrp,
    double? costPrice,
    double? productDiscountPercent,
    bool? productDiscountEnabled,
    bool? sellAtMrp,
    DiscountMode? lineDiscountMode,
    double? lineDiscountValue,
    double? gstRate,
    String? variantId,
    String? variantName,
    String? batchId,
    String? batchNumber,
    DateTime? expiryDate,
    List<String>? serialNumbers,
    Map<String, String>? serialIds,
    bool? isSerialTracked,
    String? unit,
    String? baseUnit,
    double? unitFactor,
    double? basePrice,
    double? baseMaxStock,
    List<ProductSubUnitModel>? subUnits,
    List<ProductVariantModel>? availableVariants,
    List<ProductBatchModel>? availableBatches,
    List<ProductSerialModel>? availableSerials,
    String? hsnCode,
    double? maxStock,
    bool? isStockTracked,
  }) {
    return CartItemModel(
      id: id ?? this.id,
      inventoryId: inventoryId ?? this.inventoryId,
      name: name ?? this.name,
      code: code ?? this.code,
      price: price ?? this.price,
      qty: qty ?? this.qty,
      mrp: mrp ?? this.mrp,
      costPrice: costPrice ?? this.costPrice,
      productDiscountPercent: productDiscountPercent ?? this.productDiscountPercent,
      productDiscountEnabled:
          productDiscountEnabled ?? this.productDiscountEnabled,
      sellAtMrp: sellAtMrp ?? this.sellAtMrp,
      lineDiscountMode: lineDiscountMode ?? this.lineDiscountMode,
      lineDiscountValue: lineDiscountValue ?? this.lineDiscountValue,
      gstRate: gstRate ?? this.gstRate,
      variantId: variantId ?? this.variantId,
      variantName: variantName ?? this.variantName,
      batchId: batchId ?? this.batchId,
      batchNumber: batchNumber ?? this.batchNumber,
      expiryDate: expiryDate ?? this.expiryDate,
      serialNumbers: serialNumbers ?? this.serialNumbers,
      serialIds: serialIds ?? this.serialIds,
      isSerialTracked: isSerialTracked ?? this.isSerialTracked,
      unit: unit ?? this.unit,
      baseUnit: baseUnit ?? this.baseUnit,
      unitFactor: unitFactor ?? this.unitFactor,
      basePrice: basePrice ?? this.basePrice,
      baseMaxStock: baseMaxStock ?? this.baseMaxStock,
      subUnits: subUnits ?? this.subUnits,
      availableVariants: availableVariants ?? this.availableVariants,
      availableBatches: availableBatches ?? this.availableBatches,
      availableSerials: availableSerials ?? this.availableSerials,
      hsnCode: hsnCode ?? this.hsnCode,
      maxStock: maxStock ?? this.maxStock,
      isStockTracked: isStockTracked ?? this.isStockTracked,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'inventory_id': inventoryId,
    'name': name,
    'code': code,
    'price': price,
    'qty': qty,
    'mrp': mrp,
    'cost_price': costPrice,
    'product_discount_percent': productDiscountPercent,
    'product_discount_enabled': productDiscountEnabled,
    'sell_at_mrp': sellAtMrp,
    'line_discount_mode': lineDiscountMode == DiscountMode.percentage ? '%' : '₹',
    'line_discount_value': lineDiscountValue,
    'gst_rate': gstRate,
    'variant_id': variantId,
    'variant_name': variantName,
    'batch_id': batchId,
    'batch_number': batchNumber,
    'expiry_date': expiryDate?.toIso8601String(),
    'serial_numbers': serialNumbers,
    if (serialIds.isNotEmpty) 'serial_ids': serialIds,
    'is_serial_tracked': isSerialTracked,
    'unit': unit,
    if (baseUnit != null) 'base_unit': baseUnit,
    'unit_factor': unitFactor,
    if (basePrice != null) 'base_price': basePrice,
    if (baseMaxStock != null) 'base_max_stock': baseMaxStock,
    'hsn_code': hsnCode,
    'max_stock': maxStock,
    'is_stock_tracked': isStockTracked,
  };

  factory CartItemModel.fromJson(Map<String, dynamic> json) => CartItemModel(
    id: json['id'] as String? ?? '',
    inventoryId: (json['inventory_id'] ?? json['inventoryId']) as String? ?? '',
    name: json['name'] as String? ?? '',
    code: (json['code'] ?? json['barcode']) as String? ?? '',
    price: (json['price'] as num?)?.toDouble() ?? 0.0,
    qty: (json['qty'] as num?)?.toDouble() ?? 1.0,
    mrp: (json['mrp'] as num?)?.toDouble(),
    costPrice: (json['cost_price'] ?? json['costPrice'] as num?)?.toDouble(),
    productDiscountPercent: (json['product_discount_percent'] as num?)?.toDouble() ?? 0.0,
    productDiscountEnabled: json['product_discount_enabled'] as bool? ?? true,
    sellAtMrp: json['sell_at_mrp'] as bool? ?? false,
    lineDiscountMode: json['line_discount_mode'] == '%' ? DiscountMode.percentage : DiscountMode.fixedAmount,
    lineDiscountValue: (json['line_discount_value'] as num?)?.toDouble() ?? 0.0,
    gstRate: ((json['gst_percent'] ?? json['gst_rate']) as num?)?.toDouble() ?? 0.0,
    variantId: json['variant_id'] as String?,
    variantName: json['variant_name'] as String?,
    batchId: json['batch_id'] as String?,
    batchNumber: json['batch_number'] as String?,
    expiryDate: json['expiry_date'] != null ? DateTime.tryParse(json['expiry_date']) : null,
    serialNumbers: (json['serial_numbers'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
    serialIds: (json['serial_ids'] as Map?)?.map(
          (k, v) => MapEntry(k.toString(), v?.toString() ?? ''),
        ) ??
        const {},
    isSerialTracked: json['is_serial_tracked'] as bool? ?? false,
    unit: json['unit'] as String? ?? 'pcs',
    baseUnit: json['base_unit'] as String?,
    unitFactor: (json['unit_factor'] as num?)?.toDouble() ?? 1.0,
    basePrice: (json['base_price'] as num?)?.toDouble(),
    baseMaxStock: (json['base_max_stock'] as num?)?.toDouble(),
    hsnCode: (json['hsn_code'] ?? json['hsn']) as String? ?? '',
    maxStock: (json['max_stock'] as num?)?.toDouble(),
    isStockTracked: json['is_stock_tracked'] as bool? ?? true,
  );
}
