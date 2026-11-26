import '../../../../core/utils/pricing_calculator.dart';

class CartItemModel {
  final String id;
  final String inventoryId;
  final String name;
  final String code;
  final double price; // Inclusive unit selling price
  final double qty;
  final double? mrp;
  final double? costPrice;
  final double productDiscountPercent;
  final DiscountMode lineDiscountMode;
  final double lineDiscountValue;
  final double gstRate;
  final String? variantId;
  final String? variantName;
  final String? batchId;
  final String? batchNumber;
  final DateTime? expiryDate;
  final List<String> serialNumbers;
  final String unit;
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
    this.lineDiscountMode = DiscountMode.fixedAmount,
    this.lineDiscountValue = 0.0,
    this.gstRate = 18.0,
    this.variantId,
    this.variantName,
    this.batchId,
    this.batchNumber,
    this.expiryDate,
    this.serialNumbers = const [],
    this.unit = 'pcs',
    this.hsnCode = '',
    this.maxStock,
    this.isStockTracked = true,
  });

  /// Base price total for this line (Selling price * qty)
  double get baseTotal => price * qty;

  /// Product discount amount
  double get productDiscountAmount {
    if (productDiscountPercent <= 0) return 0.0;
    return (baseTotal * (productDiscountPercent / 100.0) * 100).roundToDouble() / 100.0;
  }

  /// Line discount amount
  double get lineDiscountAmount {
    if (lineDiscountValue <= 0) return 0.0;
    final afterProd = baseTotal - productDiscountAmount;
    if (lineDiscountMode == DiscountMode.percentage) {
      return (afterProd * (lineDiscountValue / 100.0) * 100).roundToDouble() / 100.0;
    }
    return lineDiscountValue.clamp(0.0, afterProd);
  }

  /// Net line total before any bill-level discount
  double get lineNetTotal => (baseTotal - productDiscountAmount - lineDiscountAmount).clamp(0.0, double.infinity);

  /// Convert to pricing calculator ItemPricingInput
  ItemPricingInput toPricingInput() {
    return ItemPricingInput(
      id: id,
      inventoryId: inventoryId,
      name: name,
      code: code,
      qty: qty,
      sellingPrice: price,
      mrp: mrp,
      gstRate: gstRate,
      productDiscountPercent: productDiscountPercent,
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
    DiscountMode? lineDiscountMode,
    double? lineDiscountValue,
    double? gstRate,
    String? variantId,
    String? variantName,
    String? batchId,
    String? batchNumber,
    DateTime? expiryDate,
    List<String>? serialNumbers,
    String? unit,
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
      lineDiscountMode: lineDiscountMode ?? this.lineDiscountMode,
      lineDiscountValue: lineDiscountValue ?? this.lineDiscountValue,
      gstRate: gstRate ?? this.gstRate,
      variantId: variantId ?? this.variantId,
      variantName: variantName ?? this.variantName,
      batchId: batchId ?? this.batchId,
      batchNumber: batchNumber ?? this.batchNumber,
      expiryDate: expiryDate ?? this.expiryDate,
      serialNumbers: serialNumbers ?? this.serialNumbers,
      unit: unit ?? this.unit,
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
    'line_discount_mode': lineDiscountMode == DiscountMode.percentage ? '%' : '₹',
    'line_discount_value': lineDiscountValue,
    'gst_rate': gstRate,
    'variant_id': variantId,
    'variant_name': variantName,
    'batch_id': batchId,
    'batch_number': batchNumber,
    'expiry_date': expiryDate?.toIso8601String(),
    'serial_numbers': serialNumbers,
    'unit': unit,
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
    lineDiscountMode: json['line_discount_mode'] == '%' ? DiscountMode.percentage : DiscountMode.fixedAmount,
    lineDiscountValue: (json['line_discount_value'] as num?)?.toDouble() ?? 0.0,
    gstRate: (json['gst_rate'] as num?)?.toDouble() ?? 18.0,
    variantId: json['variant_id'] as String?,
    variantName: json['variant_name'] as String?,
    batchId: json['batch_id'] as String?,
    batchNumber: json['batch_number'] as String?,
    expiryDate: json['expiry_date'] != null ? DateTime.tryParse(json['expiry_date']) : null,
    serialNumbers: (json['serial_numbers'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
    unit: json['unit'] as String? ?? 'pcs',
    hsnCode: (json['hsn_code'] ?? json['hsn']) as String? ?? '',
    maxStock: (json['max_stock'] as num?)?.toDouble(),
    isStockTracked: json['is_stock_tracked'] as bool? ?? true,
  );
}
