import 'package:flutter/foundation.dart';
import '../../utils/pricing_calculator.dart';

enum SerialStatus { available, allocated, sold, defective }

class ProductSubUnitModel {
  final String name;
  final String? shortName;
  final double factor;

  const ProductSubUnitModel({
    required this.name,
    this.shortName,
    required this.factor,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    if (shortName != null) 'short_name': shortName,
    'factor': factor,
  };

  factory ProductSubUnitModel.fromJson(Map<String, dynamic> json) {
    return ProductSubUnitModel(
      name: json['name'] as String? ?? '',
      shortName: (json['short_name'] ?? json['shortName']) as String?,
      factor: (json['factor'] as num?)?.toDouble() ?? 1.0,
    );
  }
}

class ProductSerialModel {
  final String id;
  final String? variantId;
  final String? batchId;
  final String serialNumber;
  final SerialStatus status;
  final DateTime? createdAt;

  const ProductSerialModel({
    required this.id,
    this.variantId,
    this.batchId,
    required this.serialNumber,
    this.status = SerialStatus.available,
    this.createdAt,
  });

  ProductSerialModel copyWith({
    String? id,
    String? variantId,
    String? batchId,
    String? serialNumber,
    SerialStatus? status,
    DateTime? createdAt,
  }) {
    return ProductSerialModel(
      id: id ?? this.id,
      variantId: variantId ?? this.variantId,
      batchId: batchId ?? this.batchId,
      serialNumber: serialNumber ?? this.serialNumber,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'variantId': variantId,
    'batchId': batchId,
    'serialNumber': serialNumber,
    'status': status.name,
    'createdAt': createdAt?.toIso8601String(),
  };

  factory ProductSerialModel.fromJson(Map<String, dynamic> json) {
    return ProductSerialModel(
      id: json['id'] as String? ?? '',
      variantId: json['variantId'] as String?,
      batchId: json['batchId'] as String?,
      serialNumber: json['serialNumber'] as String,
      status: SerialStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => SerialStatus.available,
      ),
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String)
          : null,
    );
  }
}

class ProductBatchModel {
  final String id;
  final String batchNumber;
  final DateTime mfgDate;
  final DateTime expDate;
  final double initialQty;
  final double currentQty;
  final double costPrice;

  const ProductBatchModel({
    required this.id,
    required this.batchNumber,
    required this.mfgDate,
    required this.expDate,
    required this.initialQty,
    required this.currentQty,
    required this.costPrice,
  });

  bool get isExpired => DateTime.now().isAfter(expDate);

  bool get isNearExpiry {
    if (isExpired) return false;
    final diff = expDate.difference(DateTime.now()).inDays;
    return diff <= 30;
  }

  int get daysUntilExpiry => expDate.difference(DateTime.now()).inDays;

  ProductBatchModel copyWith({
    String? id,
    String? batchNumber,
    DateTime? mfgDate,
    DateTime? expDate,
    double? initialQty,
    double? currentQty,
    double? costPrice,
  }) {
    return ProductBatchModel(
      id: id ?? this.id,
      batchNumber: batchNumber ?? this.batchNumber,
      mfgDate: mfgDate ?? this.mfgDate,
      expDate: expDate ?? this.expDate,
      initialQty: initialQty ?? this.initialQty,
      currentQty: currentQty ?? this.currentQty,
      costPrice: costPrice ?? this.costPrice,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'batchNumber': batchNumber,
    'mfgDate': mfgDate.toIso8601String(),
    'expDate': expDate.toIso8601String(),
    'initialQty': initialQty,
    'currentQty': currentQty,
    'costPrice': costPrice,
  };

  factory ProductBatchModel.fromJson(Map<String, dynamic> json) {
    return ProductBatchModel(
      id: json['id'] as String,
      batchNumber: json['batchNumber'] as String,
      mfgDate: DateTime.parse(json['mfgDate'] as String),
      expDate: DateTime.parse(json['expDate'] as String),
      initialQty: (json['initialQty'] as num).toDouble(),
      currentQty: (json['currentQty'] as num).toDouble(),
      costPrice: (json['costPrice'] as num).toDouble(),
    );
  }
}

class ProductVariantModel {
  final String id;
  final String sku;
  final String? barcode;
  final Map<String, String> attributes; // e.g. {'Color': 'Black', 'Size': 'XL'}
  final double sellingPrice;
  final double costPrice;
  final bool costPriceIsDefault;
  final double? mrp;
  final double stock;
  final double reorderPoint;
  final bool isActive;
  final bool visibleOnline;
  final List<String> onlineBatches;
  final List<ProductBatchModel> batches;

  const ProductVariantModel({
    required this.id,
    required this.sku,
    this.barcode,
    required this.attributes,
    required this.sellingPrice,
    required this.costPrice,
    this.costPriceIsDefault = false,
    this.mrp,
    this.stock = 0,
    this.reorderPoint = 1,
    this.isActive = true,
    this.visibleOnline = false,
    this.onlineBatches = const [],
    this.batches = const [],
  });

  String get displayName {
    if (attributes.isEmpty) return sku;
    return attributes.values.join(' / ');
  }

  ProductVariantModel copyWith({
    String? id,
    String? sku,
    String? barcode,
    Map<String, String>? attributes,
    double? sellingPrice,
    double? costPrice,
    double? mrp,
    bool clearMrp = false,
    double? stock,
    double? reorderPoint,
    bool? isActive,
    bool? visibleOnline,
    List<String>? onlineBatches,
    List<ProductBatchModel>? batches,
  }) {
    return ProductVariantModel(
      id: id ?? this.id,
      sku: sku ?? this.sku,
      barcode: barcode ?? this.barcode,
      attributes: attributes ?? this.attributes,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      costPrice: costPrice ?? this.costPrice,
      costPriceIsDefault: costPrice == null && costPriceIsDefault,
      mrp: clearMrp ? null : mrp ?? this.mrp,
      stock: stock ?? this.stock,
      reorderPoint: reorderPoint ?? this.reorderPoint,
      isActive: isActive ?? this.isActive,
      visibleOnline: visibleOnline ?? this.visibleOnline,
      onlineBatches: onlineBatches ?? this.onlineBatches,
      batches: batches ?? this.batches,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'sku': sku,
    'barcode': barcode,
    'attributes': attributes,
    'sellingPrice': sellingPrice,
    'costPrice': costPrice,
    'mrp': mrp,
    'stock': stock,
    'reorderPoint': reorderPoint,
    'isActive': isActive,
    'visibleOnline': visibleOnline,
    'onlineBatches': onlineBatches,
    'batches': batches.map((b) => b.toJson()).toList(),
  };

  factory ProductVariantModel.fromJson(Map<String, dynamic> json) {
    return ProductVariantModel(
      id: json['id'] as String,
      sku: json['sku'] as String,
      barcode: json['barcode'] as String?,
      attributes: Map<String, String>.from(json['attributes'] as Map),
      sellingPrice: (json['sellingPrice'] as num).toDouble(),
      costPrice: (json['costPrice'] as num).toDouble(),
      mrp: json['mrp'] != null ? (json['mrp'] as num).toDouble() : null,
      stock: (json['stock'] as num?)?.toDouble() ?? 0,
      reorderPoint: (json['reorderPoint'] as num?)?.toDouble() ?? 1,
      isActive: json['isActive'] as bool? ?? true,
      visibleOnline:
          (json['visibleOnline'] ?? json['is_online']) as bool? ?? false,
      onlineBatches:
          (json['onlineBatches'] as List<dynamic>? ??
                  json['online_batches'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      batches:
          (json['batches'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(ProductBatchModel.fromJson)
              .toList() ??
          const [],
    );
  }
}

class StockMovementModel {
  final String id;
  final String
  type; // 'Purchase', 'Sale', 'Adjustment', 'Purchase Return', etc.
  final String
  sourceCategory; // 'purchase', 'sales', 'return', 'exchange', 'stock'
  final double quantity; // positive for in, negative for out
  final double? beforeQty;
  final double? afterQty;
  final String? variantName;
  final String referenceNo;
  final DateTime timestamp;
  final String? note;

  const StockMovementModel({
    required this.id,
    required this.type,
    this.sourceCategory = 'stock',
    required this.quantity,
    this.beforeQty,
    this.afterQty,
    this.variantName,
    required this.referenceNo,
    required this.timestamp,
    this.note,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'sourceCategory': sourceCategory,
    'quantity': quantity,
    'beforeQty': beforeQty,
    'afterQty': afterQty,
    'variantName': variantName,
    'referenceNo': referenceNo,
    'timestamp': timestamp.toIso8601String(),
    'note': note,
  };

  factory StockMovementModel.fromJson(Map<String, dynamic> json) {
    return StockMovementModel(
      id: json['id'] as String,
      type: json['type'] as String,
      sourceCategory: (json['sourceCategory'] as String?) ?? 'stock',
      quantity: (json['quantity'] as num).toDouble(),
      beforeQty: (json['beforeQty'] as num?)?.toDouble(),
      afterQty: (json['afterQty'] as num?)?.toDouble(),
      variantName: json['variantName'] as String?,
      referenceNo: json['referenceNo'] as String,
      timestamp: DateTime.parse(json['timestamp'] as String),
      note: json['note'] as String?,
    );
  }
}

class PurchaseHistoryItem {
  final String id;
  final String poNumber;
  final String? invoiceNo;
  final String vendorName;
  final DateTime date;
  final double unitPrice;
  final double? sellPrice;
  final double allocatedCharges;
  final double landedCost;
  final double qty;
  final double? stockAfter;
  final String? variantName;
  final String? batchName;
  final String? paymentMethod;
  final String? gstType;
  final String? version;
  final bool isReturn;

  const PurchaseHistoryItem({
    required this.id,
    required this.poNumber,
    this.invoiceNo,
    required this.vendorName,
    required this.date,
    required this.unitPrice,
    this.sellPrice,
    required this.allocatedCharges,
    required this.landedCost,
    required this.qty,
    this.stockAfter,
    this.variantName,
    this.batchName,
    this.paymentMethod,
    this.gstType,
    this.version,
    this.isReturn = false,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'poNumber': poNumber,
    if (invoiceNo != null) 'invoiceNo': invoiceNo,
    'vendorName': vendorName,
    'date': date.toIso8601String(),
    'unitPrice': unitPrice,
    if (sellPrice != null) 'sellPrice': sellPrice,
    'allocatedCharges': allocatedCharges,
    'landedCost': landedCost,
    'qty': qty,
    if (stockAfter != null) 'stockAfter': stockAfter,
    if (variantName != null) 'variantName': variantName,
    if (batchName != null) 'batchName': batchName,
    if (paymentMethod != null) 'paymentMethod': paymentMethod,
    if (gstType != null) 'gstType': gstType,
    if (version != null) 'version': version,
    'isReturn': isReturn,
  };

  factory PurchaseHistoryItem.fromJson(Map<String, dynamic> json) {
    return PurchaseHistoryItem(
      id: json['id'] as String,
      poNumber: json['poNumber'] as String,
      invoiceNo: json['invoiceNo'] as String?,
      vendorName: json['vendorName'] as String,
      date: DateTime.parse(json['date'] as String),
      unitPrice: (json['unitPrice'] as num).toDouble(),
      sellPrice: (json['sellPrice'] as num?)?.toDouble(),
      allocatedCharges: (json['allocatedCharges'] as num).toDouble(),
      landedCost: (json['landedCost'] as num).toDouble(),
      qty: (json['qty'] as num).toDouble(),
      stockAfter: (json['stockAfter'] as num?)?.toDouble(),
      variantName: json['variantName'] as String?,
      batchName: json['batchName'] as String?,
      paymentMethod: json['paymentMethod'] as String?,
      gstType: json['gstType'] as String?,
      version: json['version'] as String?,
      isReturn: json['isReturn'] as bool? ?? false,
    );
  }
}

@immutable
class ProductModel {
  final String id;
  final String? uiId;
  final String name;
  final String brand;
  final String categoryId;
  final String categoryName;
  final String unitId;
  final String unitName;
  final String? description;
  final String barcode;
  final String sku;
  final String? hsnCode;

  // Pricing & Tax
  final double? mrp;
  final double sellingPrice; // ALWAYS Inclusive of GST
  final double? onlineSellingPrice;
  final double costPrice;
  final bool costPriceIsDefault;
  final bool buyPriceTaxInclusive;
  final double gstRate; // 0, 5, 12, 18, 28

  // Discounts
  final String discountType; // 'percent' | 'price'
  final double discountPercent;
  final double discountAmount;
  final DateTime? offerValidUntil;

  // Stock & Inventory
  final bool trackStock;

  /// `'UNLIMITED'` or `'LIMITED'` when [trackStock] is `false`.
  final String? notTrackedType;
  final double openingStock;
  final double currentStock;
  final double reorderPoint;
  final double? maxStock;
  final String? location; // Shelf / Rack / Bin
  final bool visibleOnline;
  final List<String> onlineBatches;

  // Tracking Modes
  final bool hasVariants;
  final bool batchTracking;
  final bool serialTracking;

  // Nested Collections
  final List<ProductSubUnitModel> subUnits;
  final List<ProductVariantModel> variants;
  final List<ProductBatchModel> batches;
  final List<ProductSerialModel> serials;
  final List<StockMovementModel> stockMovements;
  final List<PurchaseHistoryItem> purchaseHistory;
  final List<String> imageUrls;
  final Map<String, String> customFieldValues;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ProductModel({
    required this.id,
    this.uiId,
    required this.name,
    required this.brand,
    required this.categoryId,
    required this.categoryName,
    required this.unitId,
    required this.unitName,
    this.description,
    required this.barcode,
    required this.sku,
    this.hsnCode,
    this.mrp,
    required this.sellingPrice,
    this.onlineSellingPrice,
    required this.costPrice,
    this.costPriceIsDefault = false,
    this.buyPriceTaxInclusive = false,
    this.gstRate = 0.0,
    this.discountType = 'percent',
    this.discountPercent = 0.0,
    this.discountAmount = 0.0,
    this.offerValidUntil,
    this.trackStock = true,
    this.notTrackedType,
    this.openingStock = 0.0,
    this.currentStock = 0.0,
    this.reorderPoint = 1.0,
    this.maxStock,
    this.location,
    this.visibleOnline = true,
    this.onlineBatches = const [],
    this.hasVariants = false,
    this.batchTracking = false,
    this.serialTracking = false,
    this.subUnits = const [],
    this.variants = const [],
    this.batches = const [],
    this.serials = const [],
    this.stockMovements = const [],
    this.purchaseHistory = const [],
    this.imageUrls = const [],
    this.customFieldValues = const {},
    required this.createdAt,
    required this.updatedAt,
  });

  // Effective stock computed across variants/batches if enabled
  double get effectiveStock {
    if (!trackStock) {
      return isLimitedNonTracked ? currentStock : 999.0;
    }
    if (hasVariants && variants.isNotEmpty) {
      return variants
          .where((v) => v.isActive)
          .fold<double>(0.0, (sum, v) => sum + v.stock);
    }
    if (batchTracking && batches.isNotEmpty) {
      return batches.fold<double>(0.0, (sum, b) => sum + b.currentQty);
    }
    if (serialTracking && serials.isNotEmpty) {
      return serials
          .where((s) => s.status == SerialStatus.available)
          .length
          .toDouble();
    }
    return currentStock;
  }

  bool get isLimitedNonTracked =>
      !trackStock && (notTrackedType ?? '').toUpperCase() == 'LIMITED';

  bool get isUnlimitedNonTracked => !trackStock && !isLimitedNonTracked;

  bool get isOutOfStock =>
      (trackStock || isLimitedNonTracked) && effectiveStock <= 0;
  bool get isLowStock =>
      (trackStock || isLimitedNonTracked) &&
      effectiveStock > 0 &&
      effectiveStock <= reorderPoint;

  String get stockStatusText {
    if (isUnlimitedNonTracked) return 'Unlimited';
    if (isOutOfStock) return 'Out of Stock';
    if (isLowStock) return 'Low Stock';
    return 'In Stock';
  }

  ProductEffectivePricing get effectivePricing {
    return PricingCalculator.calculateProductEffectivePrice(
      mrp: mrp,
      sellingPrice: sellingPrice,
      gstRate: gstRate,
      discountType: discountType,
      discountPercent: discountPercent,
      discountAmount: discountAmount,
      offerValidUntil: offerValidUntil,
      costPrice: costPrice,
      costGstInclusive: buyPriceTaxInclusive,
      isGstRegistered: true,
    );
  }

  double get profit => effectivePricing.profit ?? 0.0;
  double get marginPercent => effectivePricing.marginPercent ?? 0.0;

  ProductModel copyWith({
    String? id,
    String? uiId,
    String? name,
    String? brand,
    String? categoryId,
    String? categoryName,
    String? unitId,
    String? unitName,
    String? description,
    String? barcode,
    String? sku,
    String? hsnCode,
    double? mrp,
    double? sellingPrice,
    double? onlineSellingPrice,
    double? costPrice,
    bool? buyPriceTaxInclusive,
    double? gstRate,
    String? discountType,
    double? discountPercent,
    double? discountAmount,
    DateTime? offerValidUntil,
    bool? trackStock,
    String? notTrackedType,
    double? openingStock,
    double? currentStock,
    double? reorderPoint,
    double? maxStock,
    String? location,
    bool? visibleOnline,
    List<String>? onlineBatches,
    bool? hasVariants,
    bool? batchTracking,
    bool? serialTracking,
    List<ProductSubUnitModel>? subUnits,
    List<ProductVariantModel>? variants,
    List<ProductBatchModel>? batches,
    List<ProductSerialModel>? serials,
    List<StockMovementModel>? stockMovements,
    List<PurchaseHistoryItem>? purchaseHistory,
    List<String>? imageUrls,
    Map<String, String>? customFieldValues,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ProductModel(
      id: id ?? this.id,
      uiId: uiId ?? this.uiId,
      name: name ?? this.name,
      brand: brand ?? this.brand,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      unitId: unitId ?? this.unitId,
      unitName: unitName ?? this.unitName,
      description: description ?? this.description,
      barcode: barcode ?? this.barcode,
      sku: sku ?? this.sku,
      hsnCode: hsnCode ?? this.hsnCode,
      mrp: mrp ?? this.mrp,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      onlineSellingPrice: onlineSellingPrice ?? this.onlineSellingPrice,
      costPrice: costPrice ?? this.costPrice,
      costPriceIsDefault: costPrice == null && costPriceIsDefault,
      buyPriceTaxInclusive: buyPriceTaxInclusive ?? this.buyPriceTaxInclusive,
      gstRate: gstRate ?? this.gstRate,
      discountType: discountType ?? this.discountType,
      discountPercent: discountPercent ?? this.discountPercent,
      discountAmount: discountAmount ?? this.discountAmount,
      offerValidUntil: offerValidUntil ?? this.offerValidUntil,
      trackStock: trackStock ?? this.trackStock,
      notTrackedType: notTrackedType ?? this.notTrackedType,
      openingStock: openingStock ?? this.openingStock,
      currentStock: currentStock ?? this.currentStock,
      reorderPoint: reorderPoint ?? this.reorderPoint,
      maxStock: maxStock ?? this.maxStock,
      location: location ?? this.location,
      visibleOnline: visibleOnline ?? this.visibleOnline,
      onlineBatches: onlineBatches ?? this.onlineBatches,
      hasVariants: hasVariants ?? this.hasVariants,
      batchTracking: batchTracking ?? this.batchTracking,
      serialTracking: serialTracking ?? this.serialTracking,
      subUnits: subUnits ?? this.subUnits,
      variants: variants ?? this.variants,
      batches: batches ?? this.batches,
      serials: serials ?? this.serials,
      stockMovements: stockMovements ?? this.stockMovements,
      purchaseHistory: purchaseHistory ?? this.purchaseHistory,
      imageUrls: imageUrls ?? this.imageUrls,
      customFieldValues: customFieldValues ?? this.customFieldValues,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    if (uiId != null) 'uiId': uiId,
    'name': name,
    'brand': brand,
    'categoryId': categoryId,
    'categoryName': categoryName,
    'unitId': unitId,
    'unitName': unitName,
    'description': description,
    'barcode': barcode,
    'sku': sku,
    'hsnCode': hsnCode,
    'mrp': mrp,
    'sellingPrice': sellingPrice,
    if (onlineSellingPrice != null) 'onlineSellingPrice': onlineSellingPrice,
    'costPrice': costPrice,
    'buyPriceTaxInclusive': buyPriceTaxInclusive,
    'gstRate': gstRate,
    'discountType': discountType,
    'discountPercent': discountPercent,
    'discountAmount': discountAmount,
    'offerValidUntil': offerValidUntil?.toIso8601String(),
    'trackStock': trackStock,
    'notTrackedType': notTrackedType,
    'openingStock': openingStock,
    'currentStock': currentStock,
    'reorderPoint': reorderPoint,
    'maxStock': maxStock,
    'location': location,
    'visibleOnline': visibleOnline,
    'onlineBatches': onlineBatches,
    'hasVariants': hasVariants,
    'batchTracking': batchTracking,
    'serialTracking': serialTracking,
    'subUnits': subUnits.map((u) => u.toJson()).toList(),
    'variants': variants.map((v) => v.toJson()).toList(),
    'batches': batches.map((b) => b.toJson()).toList(),
    'serials': serials.map((s) => s.toJson()).toList(),
    'stockMovements': stockMovements.map((m) => m.toJson()).toList(),
    'purchaseHistory': purchaseHistory.map((p) => p.toJson()).toList(),
    'imageUrls': imageUrls,
    'customFieldValues': customFieldValues,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory ProductModel.fromJson(Map<String, dynamic> json) {
    return ProductModel(
      id: json['id'] as String,
      uiId: (json['uiId'] ?? json['ui_id']) as String?,
      name: json['name'] as String,
      brand: json['brand'] as String,
      categoryId: json['categoryId'] as String,
      categoryName: json['categoryName'] as String,
      unitId: json['unitId'] as String,
      unitName: json['unitName'] as String,
      description: json['description'] as String?,
      barcode: json['barcode'] as String,
      sku: json['sku'] as String,
      hsnCode: json['hsnCode'] as String?,
      mrp: json['mrp'] != null ? (json['mrp'] as num).toDouble() : null,
      sellingPrice: (json['sellingPrice'] as num).toDouble(),
      onlineSellingPrice: json['onlineSellingPrice'] != null
          ? (json['onlineSellingPrice'] as num).toDouble()
          : null,
      costPrice: (json['costPrice'] as num).toDouble(),
      buyPriceTaxInclusive: json['buyPriceTaxInclusive'] as bool? ?? false,
      gstRate: (json['gstRate'] as num?)?.toDouble() ?? 0.0,
      discountType: json['discountType'] as String? ?? 'percent',
      discountPercent: (json['discountPercent'] as num?)?.toDouble() ?? 0.0,
      discountAmount: (json['discountAmount'] as num?)?.toDouble() ?? 0.0,
      offerValidUntil: json['offerValidUntil'] != null
          ? DateTime.tryParse(json['offerValidUntil'] as String)
          : null,
      trackStock: json['trackStock'] as bool? ?? true,
      notTrackedType: json['notTrackedType'] as String?,
      openingStock: (json['openingStock'] as num?)?.toDouble() ?? 0.0,
      currentStock: (json['currentStock'] as num?)?.toDouble() ?? 0.0,
      reorderPoint: (json['reorderPoint'] as num?)?.toDouble() ?? 1.0,
      maxStock: json['maxStock'] != null
          ? (json['maxStock'] as num).toDouble()
          : null,
      location: json['location'] as String?,
      visibleOnline: json['visibleOnline'] as bool? ?? true,
      onlineBatches:
          (json['onlineBatches'] as List<dynamic>? ??
                  json['online_batches'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      hasVariants: json['hasVariants'] as bool? ?? false,
      batchTracking: json['batchTracking'] as bool? ?? false,
      serialTracking: json['serialTracking'] as bool? ?? false,
      subUnits:
          (json['subUnits'] as List<dynamic>?)
              ?.map(
                (u) => ProductSubUnitModel.fromJson(u as Map<String, dynamic>),
              )
              .toList() ??
          const [],
      variants:
          (json['variants'] as List<dynamic>?)
              ?.map(
                (v) => ProductVariantModel.fromJson(v as Map<String, dynamic>),
              )
              .toList() ??
          const [],
      batches:
          (json['batches'] as List<dynamic>?)
              ?.map(
                (b) => ProductBatchModel.fromJson(b as Map<String, dynamic>),
              )
              .toList() ??
          const [],
      serials:
          (json['serials'] as List<dynamic>?)
              ?.map(
                (s) => ProductSerialModel.fromJson(s as Map<String, dynamic>),
              )
              .toList() ??
          const [],
      stockMovements:
          (json['stockMovements'] as List<dynamic>?)
              ?.map(
                (m) => StockMovementModel.fromJson(m as Map<String, dynamic>),
              )
              .toList() ??
          const [],
      purchaseHistory:
          (json['purchaseHistory'] as List<dynamic>?)
              ?.map(
                (p) => PurchaseHistoryItem.fromJson(p as Map<String, dynamic>),
              )
              .toList() ??
          const [],
      imageUrls:
          (json['imageUrls'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      customFieldValues:
          (json['customFieldValues'] as Map?)?.map(
            (k, v) => MapEntry(k.toString(), v.toString()),
          ) ??
          const {},
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }
}
