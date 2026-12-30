import '../../../products/data/mappers/product_dto_mapper.dart';
import '../../../products/data/models/product_model.dart';
import '../models/stock_item_model.dart';
import '../models/stock_movement_model.dart';

/// Translates `Hyperlocal-Inventory-Service` and `Hyperlocal-StockAdjMov-Service`
/// payloads into [StockItemModel] and [StockMovementRecord].
class InventoryDtoMapper {
  InventoryDtoMapper._();

  static StockItemModel stockItemFromProduct(ProductModel p) {
    final gstStr =
        '${p.gstRate.toStringAsFixed(p.gstRate == p.gstRate.roundToDouble() ? 0 : 1)}%';
    return StockItemModel(
      id: p.id,
      name: p.name,
      sku: p.sku,
      barcode: p.barcode,
      category: p.categoryName,
      brand: p.brand,
      unit: p.unitName,
      gstRate: gstStr,
      sellPrice: p.sellingPrice,
      costPrice: p.costPrice,
      mrp: p.mrp,
      totalStock: p.effectiveStock,
      reorderPoint: p.reorderPoint,
      storageLocation: (p.location ?? '').trim().isNotEmpty
          ? p.location!
          : 'Store Front',
      haveTracking: p.trackStock,
      notTrackedType: p.notTrackedType,
      hasVariants: p.hasVariants,
      hasBatches: p.batchTracking,
      hasSerials: p.serialTracking,
      updatedAt: p.updatedAt,
      variants: p.variants,
      batches: p.batches,
      serials: p.serials,
    );
  }

  static StockItemModel stockItemFromBackendJson(
    Map<String, dynamic> raw, {
    Map<String, String> categoryNamesById = const {},
    Map<String, String> unitNamesById = const {},
  }) {
    final product = ProductDtoMapper.fromBackendJson(
      raw,
      categoryNamesById: categoryNamesById,
      unitNamesById: unitNamesById,
    );
    return stockItemFromProduct(product);
  }

  /// Flattens a stock movement header document into [StockMovementRecord]
  /// entries. Supports the `inventq-stockmovement-service` ledger record
  /// (`source_type`, `change_qty`, `before_qty`, `after_qty`, `reason`) and the
  /// legacy `StockAdjMov` document (`products` / `items` list).
  static List<StockMovementRecord> stockMovementsFromBackendJson(
    Map<String, dynamic> raw, {
    Map<String, ({String name, String sku})> productLookup = const {},
  }) {
    final movementMap = _asMap(raw['movement']);
    final sourceMap = _asMap(raw['source']);
    if (raw.containsKey('change_qty') ||
        raw.containsKey('before_qty') ||
        movementMap.containsKey('change_quantity') ||
        movementMap.containsKey('before_quantity')) {
      final productMap = _asMap(raw['product']);
      final pid = _firstNonEmpty([raw['product_id'], productMap['id']]) ?? '';
      final lookup = productLookup[pid];
      final sourceType =
          (_firstNonEmpty([
                    raw['movement_type'],
                    raw['source_type'],
                    sourceMap['type'],
                    raw['type'],
                  ]) ??
                  'ADJUSTMENT')
              .toUpperCase();
      final locations = _locationsForType(sourceType);
      final id = _firstNonEmpty([raw['id'], raw['movement_id']]) ?? '';
      final uiId = _firstNonEmpty([raw['ui_id']]);
      final reference =
          uiId ?? (id.length >= 8 ? id.substring(0, 8).toUpperCase() : id);
      final rawNotes = _firstNonEmpty([raw['reason'], movementMap['reason']]);
      final relUiId = _firstNonEmpty([
        raw['source_reference'],
        sourceMap['reference'],
        uiId,
      ]);
      final notes = _appendReferenceToNotes(rawNotes, relUiId);
      return [
        StockMovementRecord(
          id: id,
          reference: reference,
          type: _parseMovementType(sourceType),
          productId: pid,
          productName:
              _firstNonEmpty([productMap['name'], lookup?.name, pid]) ?? pid,
          sku: _firstNonEmpty([lookup?.sku, productMap['sku']]) ?? '',
          variantId: _firstNonEmpty([
            raw['variant_id'],
            _asMap(raw['variant'])['id'],
          ]),
          quantity: _toDouble(
            raw['change_qty'] ?? movementMap['change_quantity'],
          ),
          stocksBefore: _toDouble(
            raw['before_qty'] ?? movementMap['before_quantity'],
          ),
          stocksAfter: _toDouble(
            raw['after_qty'] ?? movementMap['after_quantity'],
          ),
          sourceLocation: locations.$1,
          destinationLocation: locations.$2,
          timestamp:
              _parseDateTime(raw['created_at'] ?? movementMap['created_at']) ??
              DateTime.now(),
          executedBy: 'System',
          notes: notes,
        ),
      ];
    }

    final rawType =
        (_firstNonEmpty([
                  raw['movement_type'],
                  raw['source_type'],
                  sourceMap['type'],
                  raw['type'],
                ]) ??
                'ADJUSTMENT')
            .toUpperCase();
    final movementType = _parseMovementType(rawType);
    final movementId =
        _firstNonEmpty([raw['stock_movement_id'], raw['id'], raw['_id']]) ?? '';
    final uiId = _firstNonEmpty([raw['ui_id']]);
    final reference = uiId != null
        ? 'REF-$uiId'
        : (movementId.length >= 8
              ? movementId.substring(0, 8).toUpperCase()
              : movementId);

    final timestamp =
        _parseDateTime(
          raw['created_at'] ??
              raw['adjusted_date'] ??
              raw['date'] ??
              raw['updated_at'],
        ) ??
        DateTime.now();

    final executedBy =
        _firstNonEmpty([
          raw['added_by'],
          raw['user_name'],
          _asMap(raw['user_info'])['name'],
          raw['user'],
          raw['executed_by'],
          raw['performed_by'],
        ]) ??
        'System';

    final rawNotes = _firstNonEmpty([raw['description'], raw['notes']]);
    final relUiId = _firstNonEmpty([
      raw['source_reference'],
      sourceMap['reference'],
      uiId,
    ]);
    final notes = _appendReferenceToNotes(rawNotes, relUiId);
    final locations = _locationsForType(rawType);

    final rawItems = _normalizeItems(raw['products'] ?? raw['items']);
    if (rawItems.isEmpty) {
      final qty = _toDouble(raw['qty'] ?? raw['stocks'] ?? 0);
      return [
        StockMovementRecord(
          id: movementId,
          reference: reference,
          type: movementType,
          productId:
              _firstNonEmpty([raw['product_id'], raw['inventory_id']]) ?? '',
          productName:
              _firstNonEmpty([raw['product_name'], raw['name']]) ??
              'Stock Item',
          sku: _firstNonEmpty([raw['sku'], uiId]) ?? '',
          quantity: qty,
          stocksBefore: _toDouble(raw['stocks_before']),
          stocksAfter: _toDouble(raw['stocks_after']),
          sourceLocation: locations.$1,
          destinationLocation: locations.$2,
          timestamp: timestamp,
          executedBy: executedBy,
          notes: notes,
        ),
      ];
    }

    final records = <StockMovementRecord>[];
    for (var i = 0; i < rawItems.length; i++) {
      final item = rawItems[i];
      final stockInfos = _asMap(item['stock_infos'] ?? item['stocks_infos']);
      final variantInfos = _asMap(item['variant_infos']);
      final batchInfos = _asMap(item['batch_infos']);
      final customFields = _asMap(item['custom_fields']);
      final datas = _asMap(item['datas']);

      final itemDir = (item['type'] ?? '').toString().toUpperCase();
      final rawQty = _toDouble(
        stockInfos['stocks'] ??
            item['stocks_adjusted'] ??
            item['stocks'] ??
            item['qty'] ??
            0,
      );
      final signedQty = itemDir == 'DECREMENT'
          ? -rawQty.abs()
          : (itemDir == 'INCREMENT' ? rawQty.abs() : rawQty);

      final before = _toDouble(
        stockInfos['stocks_before'] ?? item['stocks_before'],
      );
      final after = _toDouble(
        stockInfos['stocks_after'] ?? item['stocks_after'],
      );

      final productId =
          _firstNonEmpty([item['product_id'], item['inventory_id']]) ?? '';
      final productName =
          _firstNonEmpty([item['name'], item['product_name'], productId]) ??
          'Stock Item';
      final sku =
          _firstNonEmpty([
            item['sku'],
            datas['sku'],
            customFields['sku'],
            item['ui_id'],
            productId,
          ]) ??
          '';

      final recordId = rawItems.length == 1 ? movementId : '${movementId}_$i';
      records.add(
        StockMovementRecord(
          id: recordId,
          reference: reference,
          type: movementType,
          productId: productId,
          productName: productName,
          sku: sku,
          variantId: _firstNonEmpty([item['variant_id'], variantInfos['id']]),
          variantName: _firstNonEmpty([
            variantInfos['variant_name'],
            variantInfos['name'],
            item['variant_name'],
            item['variant'],
          ]),
          batchId: _firstNonEmpty([item['batch_id'], batchInfos['id']]),
          batchNumber: _firstNonEmpty([
            batchInfos['batch_name'],
            batchInfos['name'],
            item['batch_name'],
            item['batch'],
          ]),
          mfgDate: _parseDateTime(
            batchInfos['manufacturing_date'] ?? batchInfos['mfg_date'],
          ),
          expDate: _parseDateTime(
            batchInfos['expiry_date'] ?? batchInfos['exp_date'],
          ),
          serialNumbers: _extractSerialNames(
            item['serialno_infos'] ??
                item['serial_numbers'] ??
                item['serial_info'],
          ),
          quantity: signedQty,
          stocksBefore: before,
          stocksAfter: after,
          sourceLocation: locations.$1,
          destinationLocation: locations.$2,
          timestamp: timestamp,
          executedBy: executedBy,
          notes: notes,
        ),
      );
    }

    return records;
  }

  static MovementType _parseMovementType(String raw) {
    final upper = raw.toUpperCase();
    if (upper.contains('OPENING')) return MovementType.opening;
    if (upper.contains('STOCK_CREATED') ||
        upper.contains('STOCK CREATED') ||
        upper == 'CREATED') {
      return MovementType.stockCreated;
    }
    if (upper.contains('PURCHASE_CANCEL')) return MovementType.purchaseCancel;
    if (upper.contains('PURCHASE_UPDATE') || upper.contains('PURCHASE_EDIT')) {
      return MovementType.purchaseUpdate;
    }
    if (upper.contains('PO_') || upper == 'PO_PURCHASE') {
      return MovementType.poPurchase;
    }
    if (upper.contains('PURCHASE_RETURN')) return MovementType.purchaseReturn;
    if (upper.contains('PURCHASE')) return MovementType.purchase;
    if (upper.contains('EXCHANGE_IN') || upper.contains('SALES_EXCHANGE_IN')) {
      return MovementType.saleReturn;
    }
    if (upper.contains('EXCHANGE_OUT') ||
        upper.contains('SALES_EXCHANGE_OUT')) {
      return MovementType.sales;
    }
    if (upper.contains('RETURN')) return MovementType.saleReturn;
    if (upper.contains('SALES') ||
        upper.contains('ORDER') ||
        upper.contains('EXCHANGE')) {
      return MovementType.sales;
    }
    if (upper.contains('TRANSFER')) return MovementType.transfer;
    if (upper.contains('PRODUCTION')) return MovementType.production;
    return MovementType.stockAdjustment;
  }

  static (String, String) _locationsForType(String rawType) {
    if (rawType.contains('SALES')) {
      return rawType.contains('RETURN')
          ? ('Customer', 'Warehouse')
          : ('Warehouse', 'Customer');
    }
    if (rawType == 'CREATED' ||
        rawType.contains('STOCK_CREATED') ||
        rawType.contains('STOCK CREATED')) {
      return ('Product', 'Warehouse');
    }
    if (rawType.contains('PURCHASE') || rawType.contains('PO_')) {
      return ('Supplier', 'Warehouse');
    }
    if (rawType.contains('ADJUSTMENT')) {
      return ('Stock', 'Adjusted');
    }
    return ('System', 'Warehouse');
  }

  static List<Map<String, dynamic>> _normalizeItems(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  static Map<String, dynamic> _asMap(dynamic val) {
    if (val is Map<String, dynamic>) return val;
    if (val is Map) return Map<String, dynamic>.from(val);
    return const {};
  }

  static List<String> _extractSerialNames(dynamic raw) {
    if (raw is! List) return const [];
    final out = <String>[];
    for (final s in raw) {
      if (s is String && s.trim().isNotEmpty) {
        out.add(s.trim());
      } else if (s is Map) {
        final name = _firstNonEmpty([
          s['name'],
          s['serial_number'],
          s['serial'],
        ]);
        if (name != null) out.add(name);
      }
    }
    return out;
  }

  static String? _appendReferenceToNotes(String? notes, String? relUiId) {
    final cleanRef = relUiId?.trim();
    if (cleanRef == null || cleanRef.isEmpty) return notes;
    if (notes == null || notes.trim().isEmpty) return cleanRef;
    if (notes.contains(cleanRef)) return notes;
    return '$notes ($cleanRef)';
  }

  static String? _firstNonEmpty(List<dynamic> values) {
    for (final v in values) {
      if (v != null) {
        final s = v.toString().trim();
        if (s.isNotEmpty && s != 'null' && s != 'undefined') return s;
      }
    }
    return null;
  }

  static double _toDouble(dynamic val) {
    if (val == null) return 0.0;
    if (val is num) return val.toDouble();
    return double.tryParse(val.toString().trim()) ?? 0.0;
  }

  static DateTime? _parseDateTime(dynamic val) {
    if (val == null) return null;
    if (val is DateTime) return val;
    return DateTime.tryParse(val.toString().trim());
  }
}
