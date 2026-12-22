import 'dart:async';
import '../models/stock_item_model.dart';
import '../models/stock_movement_model.dart';
import '../models/stock_adjustment_model.dart';
import '../models/inventory_filter_model.dart';
import '../../utils/stock_calculator.dart';
import 'inventory_repository.dart';
import '../../../products/data/models/product_model.dart';

class MockInventoryRepository implements IInventoryRepository {
  final List<StockItemModel> _stockItems = [];
  final List<StockMovementRecord> _movements = [];

  MockInventoryRepository() {
    _seedData();
  }

  void _seedData() {
    final now = DateTime.now();

    _stockItems.addAll([
      StockItemModel(
        id: 'prod-001',
        name: 'Tata Salt 1kg (Vacuum Evaporated)',
        sku: 'GROC-SALT-001',
        barcode: '8901030381001',
        category: 'Groceries',
        brand: 'Tata',
        supplier: 'Tata Consumer Products Ltd',
        unit: 'packet',
        gstRate: '0%',
        sellPrice: 28.0,
        costPrice: 20.0,
        mrp: 30.0,
        totalStock: 85,
        reorderPoint: 20,
        storageLocation: 'Warehouse A / Shelf 1 / Bin 4',
        haveTracking: true,
        hasVariants: false,
        hasBatches: false,
        hasSerials: false,
        updatedAt: now.subtract(const Duration(hours: 4)),
      ),
      StockItemModel(
        id: 'prod-002',
        name: 'Fortune Sunlite Refined Sunflower Oil 1L',
        sku: 'GROC-OIL-002',
        barcode: '8906007281002',
        category: 'Groceries',
        brand: 'Fortune',
        supplier: 'Adani Wilmar Ltd',
        unit: 'pouch',
        gstRate: '5%',
        sellPrice: 165.0,
        costPrice: 135.0,
        mrp: 180.0,
        totalStock: 8,
        reorderPoint: 15,
        storageLocation: 'Warehouse A / Shelf 2 / Bin 1',
        haveTracking: true,
        hasVariants: false,
        hasBatches: false,
        hasSerials: false,
        updatedAt: now.subtract(const Duration(hours: 12)),
      ),
      StockItemModel(
        id: 'prod-003',
        name: 'Amul Pasteurised Butter 500g',
        sku: 'DAIRY-BTR-003',
        barcode: '8901262010033',
        category: 'Dairy',
        brand: 'Amul',
        supplier: 'Gujarat Co-operative Milk Marketing Federation',
        unit: 'pack',
        gstRate: '12%',
        sellPrice: 275.0,
        costPrice: 225.0,
        mrp: 285.0,
        totalStock: 105,
        reorderPoint: 25,
        storageLocation: 'Cold Storage / Shelf B',
        haveTracking: true,
        hasVariants: false,
        hasBatches: true,
        hasSerials: false,
        updatedAt: now.subtract(const Duration(days: 1)),
        batches: [
          ProductBatchModel(
            id: 'batch-001',
            batchNumber: 'BTR-2026-A1',
            mfgDate: now.subtract(const Duration(days: 45)),
            expDate: now.add(const Duration(days: 14)), // Expires in 14 days
            initialQty: 50,
            currentQty: 40,
            costPrice: 225.0,
          ),
          ProductBatchModel(
            id: 'batch-002',
            batchNumber: 'BTR-2026-B2',
            mfgDate: now.subtract(const Duration(days: 15)),
            expDate: now.add(const Duration(days: 165)),
            initialQty: 60,
            currentQty: 60,
            costPrice: 225.0,
          ),
          ProductBatchModel(
            id: 'batch-003',
            batchNumber: 'BTR-2026-EXP',
            mfgDate: now.subtract(const Duration(days: 180)),
            expDate: now.subtract(const Duration(days: 5)), // Expired 5 days ago
            initialQty: 20,
            currentQty: 5,
            costPrice: 225.0,
          ),
        ],
      ),
      StockItemModel(
        id: 'prod-004',
        name: 'Nike Dri-FIT Running T-Shirt',
        sku: 'APP-TSHIRT-004',
        barcode: '890700010041',
        category: 'Apparel',
        brand: 'Nike',
        supplier: 'Nike India Pvt Ltd',
        unit: 'piece',
        gstRate: '12%',
        sellPrice: 1299.0,
        costPrice: 650.0,
        mrp: 1499.0,
        totalStock: 68,
        reorderPoint: 15,
        storageLocation: 'Warehouse B / Rack 2 / Shelf A',
        haveTracking: true,
        hasVariants: true,
        hasBatches: false,
        hasSerials: false,
        updatedAt: now.subtract(const Duration(hours: 18)),
        variants: const [
          ProductVariantModel(
            id: 'var-001',
            sku: 'APP-TSHIRT-004-RM',
            barcode: '890700010042',
            attributes: {'Color': 'Red', 'Size': 'M'},
            sellingPrice: 1299.0,
            costPrice: 650.0,
            mrp: 1499.0,
            stock: 24,
            reorderPoint: 5,
          ),
          ProductVariantModel(
            id: 'var-002',
            sku: 'APP-TSHIRT-004-RL',
            barcode: '890700010043',
            attributes: {'Color': 'Red', 'Size': 'L'},
            sellingPrice: 1299.0,
            costPrice: 650.0,
            mrp: 1499.0,
            stock: 18,
            reorderPoint: 5,
          ),
          ProductVariantModel(
            id: 'var-003',
            sku: 'APP-TSHIRT-004-BM',
            barcode: '890700010044',
            attributes: {'Color': 'Black', 'Size': 'M'},
            sellingPrice: 1399.0,
            costPrice: 700.0,
            mrp: 1599.0,
            stock: 26,
            reorderPoint: 5,
          ),
          ProductVariantModel(
            id: 'var-004',
            sku: 'APP-TSHIRT-004-BL',
            barcode: '890700010045',
            attributes: {'Color': 'Black', 'Size': 'L'},
            sellingPrice: 1399.0,
            costPrice: 700.0,
            mrp: 1599.0,
            stock: 0, // Out of stock variant
            reorderPoint: 5,
          ),
        ],
      ),
      StockItemModel(
        id: 'prod-005',
        name: 'OnePlus Nord CE 4 5G (8GB RAM, 128GB)',
        sku: 'ELEC-PHONE-005',
        barcode: '6921815620055',
        category: 'Electronics',
        brand: 'OnePlus',
        supplier: 'Oplus Mobiles India',
        unit: 'box',
        gstRate: '18%',
        sellPrice: 24999.0,
        costPrice: 21500.0,
        mrp: 26999.0,
        totalStock: 5,
        reorderPoint: 5,
        storageLocation: 'Secure Storage / Safe 1',
        haveTracking: true,
        hasVariants: false,
        hasBatches: false,
        hasSerials: true,
        updatedAt: now.subtract(const Duration(hours: 2)),
        serials: const [
          ProductSerialModel(id: 'ser-001', serialNumber: '862910061234561'),
          ProductSerialModel(id: 'ser-002', serialNumber: '862910061234562'),
          ProductSerialModel(id: 'ser-003', serialNumber: '862910061234563'),
          ProductSerialModel(id: 'ser-004', serialNumber: '862910061234564'),
          ProductSerialModel(id: 'ser-005', serialNumber: '862910061234565'),
        ],
      ),
      StockItemModel(
        id: 'prod-006',
        name: 'Aashirvaad Superior MP Atta 5kg',
        sku: 'GROC-ATTA-006',
        barcode: '8901030010062',
        category: 'Groceries',
        brand: 'Aashirvaad',
        supplier: 'ITC Limited',
        unit: 'bag',
        gstRate: '0%',
        sellPrice: 245.0,
        costPrice: 205.0,
        mrp: 260.0,
        totalStock: 0,
        reorderPoint: 15,
        storageLocation: 'Warehouse A / Shelf 1 / Bin 1',
        haveTracking: true,
        hasVariants: false,
        hasBatches: false,
        hasSerials: false,
        updatedAt: now.subtract(const Duration(days: 2)),
      ),
      StockItemModel(
        id: 'prod-007',
        name: 'Eco-Friendly Bio-Degradable Bag 50 Micron',
        sku: 'PKG-BAG-007',
        barcode: '8909000010078',
        category: 'Packaging',
        unit: 'piece',
        gstRate: '18%',
        sellPrice: 5.0,
        costPrice: 2.0,
        mrp: 5.0,
        totalStock: 0,
        reorderPoint: 0,
        storageLocation: 'Billing Counter',
        haveTracking: false,
        hasVariants: false,
        hasBatches: false,
        hasSerials: false,
        updatedAt: now.subtract(const Duration(days: 5)),
      ),
    ]);

    _movements.addAll([
      StockMovementRecord(
        id: 'mov-101',
        reference: 'PO-2026-8812',
        type: MovementType.poPurchase,
        productId: 'prod-001',
        productName: 'Tata Salt 1kg (Vacuum Evaporated)',
        sku: 'GROC-SALT-001',
        quantity: 50,
        stocksBefore: 35,
        stocksAfter: 85,
        sourceLocation: 'Supplier (Tata Consumer)',
        destinationLocation: 'Warehouse A',
        timestamp: now.subtract(const Duration(hours: 4)),
        executedBy: 'Ramesh K. (Store Manager)',
        notes: 'Bulk stock receipt against Purchase Order #PO-8812',
      ),
      StockMovementRecord(
        id: 'mov-102',
        reference: 'BILL-POS-4120',
        type: MovementType.sales,
        productId: 'prod-002',
        productName: 'Fortune Sunlite Refined Sunflower Oil 1L',
        sku: 'GROC-OIL-002',
        quantity: -4,
        stocksBefore: 12,
        stocksAfter: 8,
        sourceLocation: 'Warehouse A',
        destinationLocation: 'Customer POS',
        timestamp: now.subtract(const Duration(hours: 8)),
        executedBy: 'Cashier 2 (Sneha R.)',
        notes: 'In-store customer checkout',
      ),
      StockMovementRecord(
        id: 'mov-103',
        reference: 'ADJ-2026-004',
        type: MovementType.stockAdjustment,
        productId: 'prod-003',
        productName: 'Amul Pasteurised Butter 500g',
        sku: 'DAIRY-BTR-003',
        batchId: 'batch-003',
        batchNumber: 'BTR-2026-EXP',
        quantity: -2,
        stocksBefore: 107,
        stocksAfter: 105,
        sourceLocation: 'Cold Storage',
        destinationLocation: 'Disposal Bin',
        timestamp: now.subtract(const Duration(days: 1)),
        executedBy: 'Dhanush Kumar (Admin)',
        notes: 'Write-off damaged/expired units during weekly cold chain audit',
      ),
      StockMovementRecord(
        id: 'mov-104',
        reference: 'TR-WH-091',
        type: MovementType.transfer,
        productId: 'prod-004',
        productName: 'Nike Dri-FIT Running T-Shirt',
        sku: 'APP-TSHIRT-004-RM',
        variantId: 'var-001',
        variantName: 'Red / M',
        quantity: 10,
        stocksBefore: 14,
        stocksAfter: 24,
        sourceLocation: 'Warehouse B',
        destinationLocation: 'Store Front Display',
        timestamp: now.subtract(const Duration(hours: 18)),
        executedBy: 'Floor Supervisor',
        notes: 'Replenished display rack from warehouse staging',
      ),
      StockMovementRecord(
        id: 'mov-105',
        reference: 'RET-CUST-109',
        type: MovementType.saleReturn,
        productId: 'prod-005',
        productName: 'OnePlus Nord CE 4 5G (8GB RAM, 128GB)',
        sku: 'ELEC-PHONE-005',
        serialNumbers: ['862910061234565'],
        quantity: 1,
        stocksBefore: 4,
        stocksAfter: 5,
        sourceLocation: 'Customer Return Desk',
        destinationLocation: 'Secure Storage / Safe 1',
        timestamp: now.subtract(const Duration(hours: 2)),
        executedBy: 'Support Lead (Amit P.)',
        notes: 'Unopened box returned by customer within 7-day replacement window',
      ),
      StockMovementRecord(
        id: 'mov-106',
        reference: 'OPN-INIT-2026',
        type: MovementType.opening,
        productId: 'prod-006',
        productName: 'Aashirvaad Superior MP Atta 5kg',
        sku: 'GROC-ATTA-006',
        quantity: 20,
        stocksBefore: 0,
        stocksAfter: 20,
        sourceLocation: 'Initial Store Setup',
        destinationLocation: 'Warehouse A',
        timestamp: now.subtract(const Duration(days: 7)),
        executedBy: 'System Administrator',
        notes: 'Opening inventory initialization',
      ),
    ]);
  }

  @override
  Future<List<StockItemModel>> getStockItems({StockFilterModel? filter}) async {
    await Future.delayed(const Duration(milliseconds: 150));
    var result = List<StockItemModel>.from(_stockItems);

    if (filter != null) {
      if (filter.searchQuery.trim().isNotEmpty) {
        final query = filter.searchQuery.toLowerCase().trim();
        result = result.where((item) {
          return item.name.toLowerCase().contains(query) ||
              item.sku.toLowerCase().contains(query) ||
              item.barcode.contains(query) ||
              (item.brand?.toLowerCase().contains(query) ?? false) ||
              item.category.toLowerCase().contains(query);
        }).toList();
      }

      if (filter.category != 'All') {
        result = result.where((item) => item.category == filter.category).toList();
      }

      if (filter.stockStatus != null) {
        result = result.where((item) => item.stockStatus == filter.stockStatus).toList();
      }

      if (filter.location != 'All Locations') {
        result = result.where((item) => item.storageLocation.toLowerCase().contains(filter.location.toLowerCase())).toList();
      }

      if (filter.hasVariantsOnly) {
        result = result.where((item) => item.hasVariants).toList();
      }

      if (filter.hasBatchesOnly) {
        result = result.where((item) => item.hasBatches).toList();
      }

      if (filter.hasSerialsOnly) {
        result = result.where((item) => item.hasSerials).toList();
      }

      switch (filter.sortOption) {
        case StockSortOption.stockLowToHigh:
          result.sort((a, b) => a.totalStock.compareTo(b.totalStock));
          break;
        case StockSortOption.stockHighToLow:
          result.sort((a, b) => b.totalStock.compareTo(a.totalStock));
          break;
        case StockSortOption.nameAZ:
          result.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
          break;
        case StockSortOption.nameZA:
          result.sort((a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
          break;
        case StockSortOption.priceHighToLow:
          result.sort((a, b) => b.sellPrice.compareTo(a.sellPrice));
          break;
        case StockSortOption.priceLowToHigh:
          result.sort((a, b) => a.sellPrice.compareTo(b.sellPrice));
          break;
        case StockSortOption.dateNewest:
          result.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
          break;
      }
    }

    return result;
  }

  @override
  Future<StockItemModel?> getStockItemById(String id) async {
    await Future.delayed(const Duration(milliseconds: 100));
    try {
      return _stockItems.firstWhere((item) => item.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<StockMovementRecord>> getStockMovements({MovementFilterModel? filter}) async {
    await Future.delayed(const Duration(milliseconds: 150));
    var result = List<StockMovementRecord>.from(_movements);

    if (filter != null) {
      if (filter.searchQuery.trim().isNotEmpty) {
        final query = filter.searchQuery.toLowerCase().trim();
        result = result.where((m) {
          return m.productName.toLowerCase().contains(query) ||
              m.reference.toLowerCase().contains(query) ||
              m.sku.toLowerCase().contains(query) ||
              (m.variantName?.toLowerCase().contains(query) ?? false) ||
              (m.batchNumber?.toLowerCase().contains(query) ?? false) ||
              m.serialNumbers.any((s) => s.contains(query));
        }).toList();
      }

      if (filter.direction == MovementDirection.inbound) {
        result = result.where((m) => m.isInbound).toList();
      } else if (filter.direction == MovementDirection.outbound) {
        result = result.where((m) => m.isOutbound).toList();
      }

      if (filter.movementType != null) {
        result = result.where((m) => m.type == filter.movementType).toList();
      }

      if (filter.location != 'All Locations') {
        result = result.where((m) {
          return m.sourceLocation.toLowerCase().contains(filter.location.toLowerCase()) ||
              m.destinationLocation.toLowerCase().contains(filter.location.toLowerCase());
        }).toList();
      }

      if (filter.fromDate != null) {
        result = result.where((m) => m.timestamp.isAfter(filter.fromDate!)).toList();
      }

      if (filter.toDate != null) {
        result = result.where((m) => m.timestamp.isBefore(filter.toDate!.add(const Duration(days: 1)))).toList();
      }
    }

    // Default newest first
    result.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return result;
  }

  @override
  Future<StockMovementRecord?> getStockMovementById(String id) async {
    await Future.delayed(const Duration(milliseconds: 100));
    try {
      return _movements.firstWhere((m) => m.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Map<String, int>> getInventorySummaryMetrics() async {
    await Future.delayed(const Duration(milliseconds: 100));
    int available = 0;
    int lowStock = 0;
    int outOfStock = 0;

    for (final item in _stockItems) {
      if (!item.haveTracking) continue;
      available++;
      final status = item.stockStatus;
      if (status == StockStatusType.outOfStock) {
        outOfStock++;
      } else if (status == StockStatusType.lowStock) {
        lowStock++;
      }
    }

    return {
      'available': available,
      'totalSkus': available,
      'lowStock': lowStock,
      'outOfStock': outOfStock,
    };
  }

  @override
  Future<void> submitStockAdjustment(StockAdjustmentSubmission adjustment) async {
    await Future.delayed(const Duration(milliseconds: 300));

    for (final item in adjustment.items) {
      final index = _stockItems.indexWhere((s) => s.id == item.productId);
      if (index == -1) continue;

      final existing = _stockItems[index];
      final isIncrement = item.type == StockAdjustmentType.increment;
      final changeQty = isIncrement ? item.quantity : -item.quantity;
      final double newStock = (existing.totalStock + changeQty).clamp(0, double.infinity).toDouble();

      List<ProductVariantModel> updatedVariants = existing.variants;
      if (item.variantId != null && existing.hasVariants) {
        updatedVariants = existing.variants.map((v) {
          if (v.id == item.variantId) {
            final vNewStock = (v.stock + changeQty).clamp(0, double.infinity).toDouble();
            return v.copyWith(stock: vNewStock);
          }
          return v;
        }).toList();
      }

      List<ProductBatchModel> updatedBatches = existing.batches;
      if (item.batchId != null && existing.hasBatches) {
        updatedBatches = existing.batches.map((b) {
          if (b.id == item.batchId) {
            final bNewStock = (b.currentQty + changeQty).clamp(0, double.infinity).toDouble();
            return b.copyWith(currentQty: bNewStock);
          }
          return b;
        }).toList();
      }

      List<ProductSerialModel> updatedSerials = List.from(existing.serials);
      if (existing.hasSerials) {
        if (isIncrement) {
          for (final sn in item.serialNumbers) {
            updatedSerials.add(ProductSerialModel(
              id: 'ser-${DateTime.now().millisecondsSinceEpoch}-${sn.hashCode}',
              serialNumber: sn,
            ));
          }
        } else {
          updatedSerials.removeWhere((s) => item.serialNumbers.contains(s.serialNumber));
        }
      }

      _stockItems[index] = existing.copyWith(
        totalStock: newStock,
        variants: updatedVariants,
        batches: updatedBatches,
        serials: updatedSerials,
        updatedAt: DateTime.now(),
      );

      // Prepend movement record
      final movId = 'mov-adj-${DateTime.now().millisecondsSinceEpoch}';
      final movRef = 'ADJ-${DateTime.now().year}-${_movements.length + 101}';
      _movements.insert(
        0,
        StockMovementRecord(
          id: movId,
          reference: movRef,
          type: MovementType.stockAdjustment,
          productId: existing.id,
          productName: existing.name,
          sku: item.variantName != null ? (item.variantName!) : existing.sku,
          variantId: item.variantId,
          variantName: item.variantName,
          batchId: item.batchId,
          batchNumber: item.batchName,
          serialNumbers: item.serialNumbers,
          quantity: changeQty,
          stocksBefore: existing.totalStock,
          stocksAfter: newStock,
          sourceLocation: isIncrement ? 'Adjustment Receipt' : existing.storageLocation,
          destinationLocation: isIncrement ? existing.storageLocation : 'Adjustment Scrap / Write-Off',
          timestamp: adjustment.date,
          executedBy: 'Active User (Admin)',
          notes: item.notes ?? 'Stock adjustment reason: ${item.reason.label}',
        ),
      );
    }
  }

  @override
  Future<void> recordPurchaseStockMovement({
    required String productId,
    required String productName,
    String? variantId,
    String? variantName,
    String? batchId,
    String? batchNumber,
    DateTime? mfgDate,
    DateTime? expDate,
    List<String> serialNumbers = const [],
    required double signedQuantity,
    required String referenceNo,
    required MovementType movementType,
    String destinationLocation = 'Main Warehouse',
    String sourceLocation = 'Supplier',
    String? notes,
    double? costPrice,
    double? sellPrice,
    double? mrp,
  }) async {
    int index = _stockItems.indexWhere((s) => s.id == productId);
    if (index == -1) {
      final cleanName = productName.trim().toLowerCase();
      index = _stockItems.indexWhere((s) => s.name.trim().toLowerCase() == cleanName);
    }

    double stocksBefore = 0.0;
    double stocksAfter = signedQuantity.clamp(0.0, double.infinity).toDouble();
    String sku = productId;

    if (index != -1) {
      final existing = _stockItems[index];
      stocksBefore = existing.totalStock;
      stocksAfter = (existing.totalStock + signedQuantity).clamp(0.0, double.infinity).toDouble();
      sku = existing.sku;

      List<ProductVariantModel> updatedVariants = existing.variants;
      if (variantId != null && existing.hasVariants) {
        updatedVariants = existing.variants.map((v) {
          if (v.id == variantId) {
            return v.copyWith(
              stock: (v.stock + signedQuantity).clamp(0.0, double.infinity).toDouble(),
              costPrice: costPrice ?? v.costPrice,
              sellingPrice: sellPrice ?? v.sellingPrice,
              mrp: mrp ?? v.mrp,
            );
          }
          return v;
        }).toList();
      }

      List<ProductBatchModel> updatedBatches = List.from(existing.batches);
      if (existing.hasBatches && (batchId != null || (batchNumber != null && batchNumber.isNotEmpty))) {
        final bIdx = updatedBatches.indexWhere((b) =>
            (batchId != null && b.id == batchId) ||
            (batchNumber != null && b.batchNumber.toLowerCase() == batchNumber.toLowerCase()));
        if (bIdx != -1) {
          final b = updatedBatches[bIdx];
          updatedBatches[bIdx] = b.copyWith(
            currentQty: (b.currentQty + signedQuantity).clamp(0.0, double.infinity).toDouble(),
            costPrice: costPrice ?? b.costPrice,
          );
        } else if (signedQuantity > 0 && batchNumber != null && batchNumber.isNotEmpty) {
          updatedBatches.add(
            ProductBatchModel(
              id: batchId ?? 'batch-${DateTime.now().millisecondsSinceEpoch}',
              batchNumber: batchNumber,
              mfgDate: mfgDate ?? DateTime.now(),
              expDate: expDate ?? DateTime.now().add(const Duration(days: 180)),
              initialQty: signedQuantity,
              currentQty: signedQuantity,
              costPrice: costPrice ?? existing.costPrice,
            ),
          );
        }
      }

      List<ProductSerialModel> updatedSerials = List.from(existing.serials);
      if (serialNumbers.isNotEmpty) {
        if (signedQuantity >= 0) {
          for (final sn in serialNumbers) {
            if (!updatedSerials.any((s) => s.serialNumber == sn)) {
              updatedSerials.add(
                ProductSerialModel(
                  id: 'ser-${DateTime.now().microsecondsSinceEpoch}-${sn.hashCode}',
                  variantId: variantId,
                  serialNumber: sn,
                  createdAt: DateTime.now(),
                ),
              );
            }
          }
        } else {
          updatedSerials.removeWhere((s) => serialNumbers.contains(s.serialNumber));
        }
      }

      _stockItems[index] = existing.copyWith(
        totalStock: stocksAfter,
        variants: updatedVariants,
        batches: updatedBatches,
        serials: updatedSerials,
        costPrice: costPrice ?? existing.costPrice,
        sellPrice: sellPrice ?? existing.sellPrice,
        mrp: mrp ?? existing.mrp,
        updatedAt: DateTime.now(),
      );
    }

    _movements.insert(
      0,
      StockMovementRecord(
        id: 'mov-pur-${DateTime.now().microsecondsSinceEpoch}',
        reference: referenceNo,
        type: movementType,
        productId: productId,
        productName: productName,
        sku: sku,
        variantId: variantId,
        variantName: variantName,
        batchId: batchId,
        batchNumber: batchNumber,
        mfgDate: mfgDate,
        expDate: expDate,
        serialNumbers: serialNumbers,
        quantity: signedQuantity,
        stocksBefore: stocksBefore,
        stocksAfter: stocksAfter,
        sourceLocation: sourceLocation,
        destinationLocation: destinationLocation,
        timestamp: DateTime.now(),
        executedBy: 'Active User (Admin)',
        notes: notes,
      ),
    );
  }

  @override
  Future<int> bulkImportInventory(List<Map<String, dynamic>> rows) async {
    return rows.length;
  }
}
