import '../../utils/stock_calculator.dart';
import '../../../products/data/models/product_model.dart';

class StockItemModel {
  final String id;
  final String name;
  final String sku;
  final String barcode;
  final String category;
  final String? brand;
  final String? supplier;
  final String unit;
  final String gstRate;
  final double sellPrice;
  final double costPrice;
  final double? mrp;
  final double totalStock;
  final double reorderPoint;
  final String storageLocation;
  final bool haveTracking;
  final String? notTrackedType;
  final bool hasVariants;
  final bool hasBatches;
  final bool hasSerials;
  final DateTime updatedAt;
  final List<ProductSubUnitModel> subUnits;
  final List<ProductVariantModel> variants;
  final List<ProductBatchModel> batches;
  final List<ProductSerialModel> serials;

  const StockItemModel({
    required this.id,
    required this.name,
    required this.sku,
    required this.barcode,
    required this.category,
    this.brand,
    this.supplier,
    required this.unit,
    required this.gstRate,
    required this.sellPrice,
    required this.costPrice,
    this.mrp,
    required this.totalStock,
    this.reorderPoint = 10,
    this.storageLocation = 'Store Front',
    this.haveTracking = true,
    this.notTrackedType,
    this.hasVariants = false,
    this.hasBatches = false,
    this.hasSerials = false,
    required this.updatedAt,
    this.subUnits = const [],
    this.variants = const [],
    this.batches = const [],
    this.serials = const [],
  });

  factory StockItemModel.fromProductModel(ProductModel p) {
    return StockItemModel(
      id: p.id,
      name: p.name,
      sku: p.sku,
      barcode: p.barcode,
      category: p.categoryName,
      brand: p.brand,
      unit: p.unitName,
      gstRate: '${p.gstRate.toStringAsFixed(p.gstRate % 1 == 0 ? 0 : 1)}%',
      sellPrice: p.sellingPrice,
      costPrice: p.costPrice,
      mrp: p.mrp,
      totalStock: p.effectiveStock,
      reorderPoint: p.reorderPoint,
      storageLocation: p.location ?? 'Store Front',
      haveTracking: p.trackStock,
      notTrackedType: p.notTrackedType,
      hasVariants: p.hasVariants,
      hasBatches: p.batchTracking,
      hasSerials: p.serialTracking,
      updatedAt: p.updatedAt,
      subUnits: p.subUnits,
      variants: p.variants,
      batches: p.batches,
      serials: p.serials,
    );
  }

  /// Evaluates Stock Status based on React `analyzeProductStock`
  StockStatusType get stockStatus {
    final isLimitedUntracked =
        !haveTracking &&
        (notTrackedType ?? '').trim().toUpperCase() == 'LIMITED';
    if (!haveTracking && !isLimitedUntracked) return StockStatusType.notTracked;

    if (hasVariants && variants.isNotEmpty) {
      bool hasOutOfStock = false;
      bool hasLowStock = false;

      for (final v in variants) {
        if (v.stock <= 0) {
          hasOutOfStock = true;
        } else if (v.stock <= (v.reorderPoint > 0 ? v.reorderPoint : reorderPoint)) {
          hasLowStock = true;
        }
      }

      if (hasOutOfStock) return StockStatusType.outOfStock;
      if (hasLowStock) return StockStatusType.lowStock;
      return StockStatusType.inStock;
    }

    if (hasBatches && batches.isNotEmpty) {
      bool hasOutOfStock = false;
      bool hasLowStock = false;

      for (final b in batches) {
        if (b.currentQty <= 0) {
          hasOutOfStock = true;
        } else if (b.currentQty <= reorderPoint) {
          hasLowStock = true;
        }
      }

      if (hasOutOfStock) return StockStatusType.outOfStock;
      if (hasLowStock) return StockStatusType.lowStock;
      return StockStatusType.inStock;
    }

    // Simple item
    if (totalStock <= 0) return StockStatusType.outOfStock;
    if (totalStock <= reorderPoint) return StockStatusType.lowStock;
    return StockStatusType.inStock;
  }

  /// Calculates total inventory valuation (sellPrice * totalStock)
  double get inventoryValuation => sellPrice * totalStock;

  /// Calculates total profit potential ((sellPrice - costPrice) * totalStock)
  double get profitPotential => (sellPrice - costPrice) * totalStock;

  /// Returns min and max variant prices if variants are present
  String get priceDisplay {
    if (hasVariants && variants.isNotEmpty) {
      final prices = variants.map((v) => v.sellingPrice).toList();
      prices.sort();
      if (prices.first == prices.last) {
        return '₹${prices.first.toStringAsFixed(2)}';
      }
      return '₹${prices.first.toStringAsFixed(2)} – ₹${prices.last.toStringAsFixed(2)}';
    }
    return '₹${sellPrice.toStringAsFixed(2)}';
  }

  StockItemModel copyWith({
    String? id,
    String? name,
    String? sku,
    String? barcode,
    String? category,
    String? brand,
    String? supplier,
    String? unit,
    String? gstRate,
    double? sellPrice,
    double? costPrice,
    double? mrp,
    double? totalStock,
    double? reorderPoint,
    String? storageLocation,
    bool? haveTracking,
    bool? hasVariants,
    bool? hasBatches,
    bool? hasSerials,
    DateTime? updatedAt,
    List<ProductVariantModel>? variants,
    List<ProductBatchModel>? batches,
    List<ProductSerialModel>? serials,
  }) {
    return StockItemModel(
      id: id ?? this.id,
      name: name ?? this.name,
      sku: sku ?? this.sku,
      barcode: barcode ?? this.barcode,
      category: category ?? this.category,
      brand: brand ?? this.brand,
      supplier: supplier ?? this.supplier,
      unit: unit ?? this.unit,
      gstRate: gstRate ?? this.gstRate,
      sellPrice: sellPrice ?? this.sellPrice,
      costPrice: costPrice ?? this.costPrice,
      mrp: mrp ?? this.mrp,
      totalStock: totalStock ?? this.totalStock,
      reorderPoint: reorderPoint ?? this.reorderPoint,
      storageLocation: storageLocation ?? this.storageLocation,
      haveTracking: haveTracking ?? this.haveTracking,
      hasVariants: hasVariants ?? this.hasVariants,
      hasBatches: hasBatches ?? this.hasBatches,
      hasSerials: hasSerials ?? this.hasSerials,
      updatedAt: updatedAt ?? this.updatedAt,
      variants: variants ?? this.variants,
      batches: batches ?? this.batches,
      serials: serials ?? this.serials,
    );
  }
}
