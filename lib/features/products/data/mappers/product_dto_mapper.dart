import '../../../../core/utils/asset_url.dart';
import '../models/product_model.dart';

/// Bidirectional DTO mapper translating `Hyperlocal-Inventory-Service` nested
/// JSON envelopes (`pricing_infos`, `stock_infos`, `type_infos`, `variant_infos`,
/// `batch_infos`, `serialno_infos`, `custom_fields`) into [ProductModel] and back.
class ProductDtoMapper {
  ProductDtoMapper._();

  static ProductModel fromBackendJson(
    Map<String, dynamic> raw, {
    Map<String, String> categoryNamesById = const {},
    Map<String, String> unitNamesById = const {},
    List<StockMovementModel> stockMovements = const [],
    List<PurchaseHistoryItem> purchaseHistory = const [],
    Map<String, String> customFieldValues = const {},
  }) {
    final invItems = _normalizeCollection(raw['_inventory_items']);
    final inventory = invItems.isNotEmpty
        ? invItems.first
        : const <String, dynamic>{};
    final variantsRaw = _normalizeCollection(
      raw['variants'] ?? raw['variant_infos'],
    );

    final id = _firstNonEmpty([raw['id'], raw['_id'], raw['product_id']]) ?? '';
    final name =
        _firstNonEmpty([raw['name'], raw['product_name']]) ?? 'Unnamed Product';
    final brand = _firstNonEmpty([raw['brand']]) ?? 'Generic';

    final categoryCode =
        _firstNonEmpty([
          raw['category'],
          _asMap(raw['category_infos'])['code'],
        ]) ??
        'general';
    final categoryName =
        _firstNonEmpty([
          categoryNamesById[categoryCode],
          raw['category_name'],
          _asMap(raw['category_infos'])['name'],
        ]) ??
        categoryCode;

    final unitCode =
        _firstNonEmpty([raw['unit'], _asMap(raw['unit_infos'])['code']]) ??
        'pcs';
    final unitName =
        _firstNonEmpty([
          unitNamesById[unitCode],
          raw['unit_name'],
          _asMap(raw['unit_infos'])['name'],
        ]) ??
        unitCode;

    final barcode =
        _firstNonEmpty([raw['barcode'], inventory['barcode']]) ?? '';
    final sku = _firstNonEmpty([raw['sku'], inventory['sku'], barcode]) ?? '';

    final mrp =
        _toDoubleOrNull(raw['mrp'] ?? _asMap(raw['pricing_infos'])['mrp']) ??
        _toDoubleOrNull(
          variantsRaw.isNotEmpty ? variantsRaw.first['mrp'] : null,
        );
    final sellingPrice =
        _toDoubleOrNull(
          inventory['offline_sell_price'] ??
              raw['sell_price'] ??
              raw['selling_price'] ??
              _asMap(raw['pricing_infos'])['sell_price'],
        ) ??
        0.0;
    final onlineSellingPrice = _toDoubleOrNull(
      inventory['online_sell_price'] ?? raw['online_sell_price'],
    );
    final suppliedCost = _toDoubleOrNull(
      inventory['buy_price'] ??
          raw['buy_price'] ??
          _asMap(raw['pricing_infos'])['buy_price'],
    );
    final costPrice = suppliedCost ?? 0.0;

    final gstRate =
        _toDoubleOrNull(raw['gst_percent']) ??
        _parseGst(raw['gst'] ?? _asMap(raw['pricing_infos'])['gst'] ?? '0%');

    final rawDiscountType = (raw['discount_type'] ?? '')
        .toString()
        .toUpperCase();
    final discountType = rawDiscountType == 'AMOUNT' ? 'price' : 'percent';
    final discountValue = _toDoubleOrNull(raw['discount_value']) ?? 0.0;
    final discountPercent = discountType == 'percent' ? discountValue : 0.0;
    final discountAmount = discountType == 'price' ? discountValue : 0.0;

    final productType = (raw['product_type'] ?? '').toString().toUpperCase();
    final variants = _parseVariants(
      variantsRaw,
      inventoryItems: invItems,
      fallbackMrp: mrp,
      fallbackSell: sellingPrice,
      fallbackCost: suppliedCost,
    );
    final batches = _parseBatches(
      inventory['batches'] ?? raw['batches'],
      fallbackCost: costPrice,
    );
    final serials = _parseSerials(
      inventory['serials'] ?? raw['serial_numbers'],
    );

    final hasVariants = productType == 'VARIANT' || variants.isNotEmpty;
    final batchTracking =
        _toBool(raw['is_batch_tracked'] ?? raw['batch_tracking']) ??
        batches.isNotEmpty;
    final serialTracking =
        _toBool(raw['is_serial_tracked'] ?? raw['serial_tracking']) ??
        serials.isNotEmpty;
    final trackStock =
        _toBool(raw['have_tracking'] ?? raw['track_stock']) ?? true;

    final currentStock = invItems.isEmpty
        ? (_toDoubleOrNull(raw['stock_qty'] ?? raw['stocks'] ?? raw['quantity']) ?? 0.0)
        : invItems.fold<double>(
            0.0,
            (sum, e) =>
                sum +
                (_toDoubleOrNull(
                      e['available_qty'] ?? e['stock_qty'] ?? e['stocks'],
                    ) ??
                    0.0),
          );
    final openingStock = _toDoubleOrNull(raw['opening_stock']) ?? currentStock;
    final reorderPoint =
        _toDoubleOrNull(
          inventory['offline_rop'] ?? raw['rop'] ?? raw['reorder_point'],
        ) ??
        1.0;
    final maxStock = _toDoubleOrNull(raw['max_stock']);
    final location = _firstNonEmpty([
      inventory['storage_location'],
      raw['storage_location'],
    ]);

    final bool visibleOnline;
    if (raw['is_online'] is bool) {
      visibleOnline = raw['is_online'] as bool;
    } else {
      visibleOnline = raw['visible_online'] == true;
    }

    final imageSet = <String>{};
    void addImageSource(dynamic src) {
      if (src == null) return;
      if (src is List) {
        for (final item in src) {
          addImageSource(item);
        }
        return;
      }
      final str = src.toString().trim();
      if (str.isEmpty || str == 'null' || str == 'undefined') return;
      if (str.startsWith('[') && str.endsWith(']')) {
        final inner = str.substring(1, str.length - 1).trim();
        if (inner.isNotEmpty) {
          for (final part in inner.split(',')) {
            final cleanPart = part
                .trim()
                .replaceAll('"', '')
                .replaceAll("'", '');
            if (cleanPart.isNotEmpty &&
                !cleanPart.toLowerCase().contains('placeholder')) {
              final resolved = AssetUrl.resolve(cleanPart);
              if (resolved.isNotEmpty) imageSet.add(resolved);
            }
          }
        }
        return;
      }
      if (!str.toLowerCase().contains('placeholder')) {
        final resolved = AssetUrl.resolve(str);
        if (resolved.isNotEmpty) imageSet.add(resolved);
      }
    }

    for (final src in [
      raw['image_urls'],
      raw['images'],
      raw['image_url'],
      raw['image'],
      raw['image_paths'],
    ]) {
      addImageSource(src);
    }

    final createdAt = _toDateTimeOrNull(raw['created_at']) ?? DateTime.now();
    final updatedAt = _toDateTimeOrNull(raw['updated_at']) ?? createdAt;

    final rawGstType = (inventory['gst_type'] ??
            raw['gst_type'] ??
            _asMap(raw['pricing_infos'])['gst_type'] ??
            '')
        .toString()
        .trim()
        .toUpperCase();
    final buyPriceTaxInclusive =
        _toBool(
          inventory['buy_price_tax_inclusive'] ??
              raw['buy_price_tax_inclusive'] ??
              raw['cost_price_tax_inclusive'] ??
              _asMap(raw['pricing_infos'])['buy_price_tax_inclusive'] ??
              _asMap(raw['pricing_infos'])['cost_price_tax_inclusive'],
        ) ??
        (rawGstType == 'EXCLUSIVE' ? false : true);

    return ProductModel(
      id: id,
      name: name,
      brand: brand,
      categoryId: categoryCode,
      categoryName: categoryName,
      unitId: unitCode,
      unitName: unitName,
      description: _firstNonEmpty([raw['description']]),
      barcode: barcode,
      sku: sku,
      hsnCode: _firstNonEmpty([raw['legacy_hsn_code'], raw['hsn_code']]),
      mrp: mrp,
      sellingPrice: sellingPrice,
      onlineSellingPrice: onlineSellingPrice,
      costPrice: costPrice,
      costPriceIsDefault: suppliedCost == null,
      buyPriceTaxInclusive: buyPriceTaxInclusive,
      gstRate: gstRate,
      discountType: discountType,
      discountPercent: discountPercent,
      discountAmount: discountAmount,
      offerValidUntil: null,
      trackStock: trackStock,
      notTrackedType: trackStock
          ? null
          : ((raw['not_tracked_type']?.toString().trim().isNotEmpty ?? false)
              ? raw['not_tracked_type'].toString().trim().toUpperCase()
              : 'UNLIMITED'),
      openingStock: openingStock,
      currentStock: currentStock,
      reorderPoint: reorderPoint,
      maxStock: maxStock,
      location: location,
      visibleOnline: visibleOnline,
      hasVariants: hasVariants,
      batchTracking: batchTracking,
      serialTracking: serialTracking,
      subUnits: const [],
      variants: variants,
      batches: batches,
      serials: serials,
      stockMovements: stockMovements,
      purchaseHistory: purchaseHistory,
      imageUrls: imageSet.toList(),
      customFieldValues: customFieldValues,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  /// Builds the flat `ProductCreateRequest` for `POST /products`.
  static Map<String, dynamic> toCreatePayload(
    ProductModel p, {
    required String shopId,
    required String categoryId,
    required String unitId,
  }) {
    final isVariant = p.hasVariants && p.variants.isNotEmpty;
    return <String, dynamic>{
      'shop_id': shopId,
      'name': p.name.trim(),
      'brand': p.brand.trim().isEmpty ? 'GEN' : p.brand.trim(),
      'category': categoryId,
      'unit': unitId,
      'description': (p.description ?? '').trim().isEmpty
          ? null
          : p.description!.trim(),
      'mrp': p.mrp,
      'sell_price': p.sellingPrice,
      'gst_percent': p.gstRate,
      'discount_type': p.discountType == 'price' ? 'AMOUNT' : 'PERCENT',
      'discount_value': p.discountType == 'price'
          ? p.discountAmount
          : p.discountPercent,
      'product_type': isVariant ? 'VARIANT' : 'SIMPLE',
      'is_batch_tracked': p.batchTracking,
      'is_serial_tracked': p.serialTracking,
      'is_online': p.visibleOnline,
      'have_tracking': p.trackStock,
      if (!p.trackStock)
        'not_tracked_type': (p.notTrackedType ?? 'UNLIMITED').toUpperCase(),
      'is_active': !p.trackStock,
      'rop': p.reorderPoint.round(),
      if ((p.location ?? '').trim().isNotEmpty)
        'storage_location': p.location!.trim(),
      if (!p.trackStock) 'buy_price': p.costPrice,
      if (!p.trackStock) 'buy_price_tax_inclusive': p.buyPriceTaxInclusive,
      if (!p.trackStock) 'cost_to_make': p.costPrice,
      if (!p.trackStock &&
          !isVariant &&
          (p.notTrackedType ?? 'UNLIMITED').toUpperCase() == 'LIMITED')
        'stock_qty': p.openingStock,
      if (isVariant)
        'variants': p.variants.map((v) => _variantPayload(v, p)).toList(),
    };
  }

  /// Builds the flat `ProductUpdateRequest` for
  /// `PATCH /products/{product_id}?shop_id=`.
  static Map<String, dynamic> toUpdatePayload(
    ProductModel p, {
    required String shopId,
    required String categoryId,
    required String unitId,
  }) {
    return <String, dynamic>{
      'name': p.name.trim(),
      'brand': p.brand.trim().isEmpty ? 'GEN' : p.brand.trim(),
      'category': categoryId,
      'description': (p.description ?? '').trim().isEmpty
          ? null
          : p.description!.trim(),
      'mrp': p.mrp,
      'sell_price': p.sellingPrice,
      'gst_percent': p.gstRate,
      'discount_type': p.discountType == 'price' ? 'AMOUNT' : 'PERCENT',
      'discount_value': p.discountType == 'price'
          ? p.discountAmount
          : p.discountPercent,
      'is_online': p.visibleOnline,
      'have_tracking': p.trackStock,
      'not_tracked_type': p.trackStock
          ? null
          : (p.notTrackedType ?? 'UNLIMITED').toUpperCase(),
      'rop': p.reorderPoint.round(),
      if ((p.location ?? '').trim().isNotEmpty)
        'storage_location': p.location!.trim(),
      if (!p.trackStock) 'buy_price': p.costPrice,
      if (!p.trackStock) 'buy_price_tax_inclusive': p.buyPriceTaxInclusive,
      if (!p.trackStock) 'cost_to_make': p.costPrice,
      if (!p.trackStock &&
          !(p.hasVariants && p.variants.isNotEmpty) &&
          (p.notTrackedType ?? 'UNLIMITED').toUpperCase() == 'LIMITED')
        'stock_qty': p.currentStock,
      if (p.hasVariants && p.variants.isNotEmpty)
        'variants': [
          for (final variant in p.variants)
            {
              if (variant.id.trim().isNotEmpty && !variant.id.startsWith('var-gen-'))
                'id': variant.id,
              'name': variant.displayName,
              'attributes': variant.attributes,
              'sell_price': variant.sellingPrice,
              if (variant.mrp != null) 'mrp': variant.mrp,
              'gst_percent': p.gstRate,
              'discount_type': p.discountType == 'price' ? 'AMOUNT' : 'PERCENT',
              'discount_value': p.discountType == 'price'
                  ? p.discountAmount
                  : p.discountPercent,
              'is_online': p.visibleOnline,
              'rop': variant.reorderPoint.round(),
              if (!p.trackStock) 'buy_price': variant.costPrice,
              if (!p.trackStock) 'cost_to_make': variant.costPrice,
              if (!p.trackStock &&
                  (p.notTrackedType ?? 'UNLIMITED').toUpperCase() == 'LIMITED')
                'stock_qty': variant.stock,
            },
        ],
    };
  }

  static Map<String, dynamic> _variantPayload(
    ProductVariantModel v,
    ProductModel parent,
  ) {
    final isTracked = parent.trackStock;
    return <String, dynamic>{
      'name': v.displayName,
      'attributes': v.attributes,
      'mrp': v.mrp ?? parent.mrp ?? v.sellingPrice,
      'sell_price': v.sellingPrice,
      'gst_percent': parent.gstRate,
      'discount_type': parent.discountType == 'price' ? 'AMOUNT' : 'PERCENT',
      'discount_value': parent.discountType == 'price'
          ? parent.discountAmount
          : parent.discountPercent,
      'is_online': parent.visibleOnline,
      'is_active': !isTracked,
      'rop': v.reorderPoint.round(),
      if (!isTracked) 'buy_price': v.costPrice,
      if (!isTracked) 'cost_to_make': v.costPrice,
      if (!isTracked &&
          (parent.notTrackedType ?? 'UNLIMITED').toUpperCase() == 'LIMITED')
        'stock_qty': v.stock,
    };
  }

  /// Opening-stock `POST /inventory/stock-in` payloads for a newly created
  /// product. Empty when the product is not tracked or has no opening stock.
  static List<Map<String, dynamic>> toOpeningStockPayloads(
    ProductModel p, {
    required String shopId,
    required String productId,
  }) {
    if (!p.trackStock) return const [];
    final payloads = <Map<String, dynamic>>[];
    if (p.hasVariants && p.variants.isNotEmpty) {
      for (final v in p.variants) {
        final qty = v.stock.round();
        if (qty <= 0) continue;
        payloads.add(<String, dynamic>{
          'shop_id': shopId,
          'product_id': productId,
          'variant_id': v.id,
          'qty': qty,
          'buy_price': v.costPrice,
          'offline_sell_price': v.sellingPrice,
          'online_sell_price': v.sellingPrice,
          'offline_rop': v.reorderPoint.round(),
          'is_batch_tracked': p.batchTracking,
          'is_serial_tracked': p.serialTracking,
          'source_type': 'OPENING_STOCK',
        });
      }
      return payloads;
    }
    final qty = p.openingStock.round();
    if (qty <= 0) return const [];
    payloads.add(<String, dynamic>{
      'shop_id': shopId,
      'product_id': productId,
      'sku': p.sku,
      'qty': qty,
      'buy_price': p.costPrice,
      'offline_sell_price': p.sellingPrice,
      'online_sell_price': p.onlineSellingPrice ?? p.sellingPrice,
      'offline_rop': p.reorderPoint.round(),
      if ((p.location ?? '').trim().isNotEmpty)
        'storage_location': p.location!.trim(),
      'is_batch_tracked': p.batchTracking,
      'is_serial_tracked': p.serialTracking,
      if (p.batches.isNotEmpty)
        'batches': p.batches
            .map(
              (b) => <String, dynamic>{
                'batch_name': b.batchNumber,
                'mfg_date': _dateOnly(b.mfgDate),
                'expiry_date': _dateOnly(b.expDate),
                'qty': (b.initialQty > 0 ? b.initialQty : b.currentQty).round(),
                'buy_price': b.costPrice,
                'offline_sell_price': p.sellingPrice,
                'online_sell_price': p.onlineSellingPrice ?? p.sellingPrice,
              },
            )
            .toList(),
      if (p.serials.isNotEmpty)
        'serial_numbers': p.serials.map((s) => s.serialNumber).toList(),
      'source_type': 'OPENING_STOCK',
    });
    return payloads;
  }

  static List<ProductVariantModel> _parseVariants(
    List<Map<String, dynamic>> list, {
    List<Map<String, dynamic>> inventoryItems = const [],
    required double? fallbackMrp,
    required double fallbackSell,
    required double? fallbackCost,
  }) {
    return list.asMap().entries.map((entry) {
      final idx = entry.key;
      final v = entry.value;
      final id =
          _firstNonEmpty([v['id'], v['_id'], v['variant_id']]) ?? 'var-$idx';
      final inv = inventoryItems.firstWhere(
        (e) => (e['variant_id'] ?? '').toString() == id,
        orElse: () => const <String, dynamic>{},
      );
      final name =
          _firstNonEmpty([v['name'], v['variant_name']]) ??
          'Variant ${idx + 1}';
      final attrs = _parseVariantAttributes(v['attributes'], name);
      final barcode = _firstNonEmpty([v['variant_barcode'], v['barcode']]);
      final sku = _firstNonEmpty([v['variant_sku'], v['sku'], barcode]) ?? id;
      final stock =
          _toDoubleOrNull(inv['available_qty'] ?? inv['stock_qty'] ?? v['stock_qty']) ?? 0.0;

      final suppliedCost =
          _toDoubleOrNull(v['buy_price'] ?? inv['buy_price']) ?? fallbackCost;
      return ProductVariantModel(
        id: id,
        sku: sku,
        barcode: barcode,
        attributes: attrs,
        sellingPrice:
            _toDoubleOrNull(v['sell_price'] ?? inv['offline_sell_price']) ??
            fallbackSell,
        costPrice: suppliedCost ?? 0.0,
        costPriceIsDefault: suppliedCost == null,
        mrp: _toDoubleOrNull(v['mrp']) ?? fallbackMrp,
        stock: stock,
        reorderPoint: _toDoubleOrNull(v['rop'] ?? inv['offline_rop']) ?? 1.0,
        isActive: v['is_active'] == true,
      );
    }).toList();
  }

  static Map<String, String> _parseVariantAttributes(
    dynamic rawAttrs,
    String name,
  ) {
    if (rawAttrs is Map && rawAttrs.isNotEmpty) {
      return rawAttrs.map((k, v) => MapEntry(k.toString(), v.toString()));
    }
    final result = <String, String>{};
    for (final segment in name.split('/')) {
      final clean = segment.trim();
      if (clean.isEmpty) continue;
      if (clean.contains(':')) {
        final parts = clean.split(':');
        final key = parts.first.trim();
        final val = parts.sublist(1).join(':').trim();
        if (key.isNotEmpty && val.isNotEmpty) {
          result[key] = val;
        }
      } else {
        result['Option'] = clean;
      }
    }
    return result.isEmpty ? {'Variant': name} : result;
  }

  static List<ProductBatchModel> _parseBatches(
    dynamic raw, {
    required double fallbackCost,
  }) {
    final list = _normalizeCollection(raw);
    final now = DateTime.now();
    return list.asMap().entries.map((entry) {
      final idx = entry.key;
      final b = entry.value;
      final stock = _asMap(b['stock_infos'] ?? b['stocks_infos']);
      final pricing = _asMap(b['pricing_infos'] ?? b['price_infos']);

      final id =
          _firstNonEmpty([b['id'], b['_id'], b['batch_id']]) ?? 'batch-$idx';
      final number =
          _firstNonEmpty([
            b['batch_name'],
            b['batch_number'],
            b['batch_no'],
            b['name'],
          ]) ??
          'BATCH-${idx + 1}';

      final mfg =
          _toDateTimeOrNull(b['mfg_date'] ?? b['manufacturing_date']) ?? now;
      final exp =
          _toDateTimeOrNull(b['expiry_date'] ?? b['exp_date']) ??
          now.add(const Duration(days: 180));

      final qty =
          _toDoubleOrNull(
            stock['available_stocks'] ??
                stock['physical_stocks'] ??
                b['qty'] ??
                b['stocks'] ??
                b['current_qty'],
          ) ??
          0.0;

      return ProductBatchModel(
        id: id,
        batchNumber: number,
        mfgDate: mfg,
        expDate: exp,
        initialQty: _toDoubleOrNull(b['initial_qty']) ?? qty,
        currentQty: qty,
        costPrice:
            _toDoubleOrNull(pricing['buy_price'] ?? b['buy_price']) ??
            fallbackCost,
      );
    }).toList();
  }

  static List<ProductSerialModel> _parseSerials(
    dynamic raw, {
    String? defaultVariantId,
    String? defaultBatchId,
  }) {
    if (raw is! List) return const [];
    final results = <ProductSerialModel>[];
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is String && item.trim().isNotEmpty) {
        results.add(
          ProductSerialModel(
            id: '',
            variantId: defaultVariantId,
            batchId: defaultBatchId,
            serialNumber: item.trim(),
            status: SerialStatus.available,
          ),
        );
      } else if (item is Map) {
        final m = Map<String, dynamic>.from(item);
        final serialNumber = _firstNonEmpty([
          m['serial_number'],
          m['serial_no'],
          m['name'],
          m['serial'],
          m['serialno'],
        ]);
        if (serialNumber == null) continue;
        final statusStr = (m['status']?.toString() ?? 'available')
            .toLowerCase();
        final status = SerialStatus.values.firstWhere(
          (e) =>
              e.name == statusStr ||
              (statusStr == 'consumed' && e == SerialStatus.sold),
          orElse: () => SerialStatus.available,
        );
        results.add(
          ProductSerialModel(
            id: _firstNonEmpty([m['id'], m['_id'], m['serialno_id']]) ?? '',
            variantId:
                _firstNonEmpty([m['variant_id'], m['variantId']]) ??
                defaultVariantId,
            batchId:
                _firstNonEmpty([m['batch_id'], m['batchId']]) ?? defaultBatchId,
            serialNumber: serialNumber,
            status: status,
            createdAt: _toDateTimeOrNull(m['created_at']),
          ),
        );
      }
    }
    return results;
  }

  static List<Map<String, dynamic>> _normalizeCollection(dynamic raw) {
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((e) => e['id'] != null || e.isNotEmpty)
          .toList();
    }
    if (raw is Map) {
      if (raw.containsKey('id') || raw.containsKey('name')) {
        return [Map<String, dynamic>.from(raw)];
      }
      return raw.values
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return const {};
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

  static double? _toDoubleOrNull(dynamic val) {
    if (val == null) return null;
    if (val is num) return val.toDouble();
    return double.tryParse(val.toString().trim());
  }

  static bool? _toBool(dynamic val) {
    if (val is bool) return val;
    if (val is String) {
      final lower = val.trim().toLowerCase();
      if (lower == 'true') return true;
      if (lower == 'false') return false;
    }
    return null;
  }

  static double _parseGst(dynamic val) {
    if (val is num) return val.toDouble();
    if (val == null) return 0.0;
    final cleaned = val.toString().replaceAll(RegExp(r'[^0-9.]'), '');
    return double.tryParse(cleaned) ?? 0.0;
  }

  static DateTime? _toDateTimeOrNull(dynamic val) {
    if (val == null) return null;
    if (val is DateTime) return val;
    return DateTime.tryParse(val.toString().trim());
  }

  static String _dateOnly(DateTime dt) => dt.toIso8601String().split('T').first;

  /// Parses `GET /stock-movements/shop/{shop_id}?product_id=` records into
  /// [StockMovementModel] entries for [ProductDetailScreen].
  static List<StockMovementModel> stockMovementsFromProductHistory(
    List<Map<String, dynamic>> rawDocs, {
    String? productId,
    String? productName,
  }) {
    final rows = <StockMovementModel>[];
    for (final doc in rawDocs) {
      final pid = _firstNonEmpty([doc['product_id'], doc['inventory_id']]);
      if (productId != null && pid != null && pid != productId) continue;

      final sourceType =
          (doc['source_type'] ??
                  doc['movement_type'] ??
                  doc['type'] ??
                  'ADJUSTMENT')
              .toString()
              .toUpperCase();
      final displayType = sourceType
          .split('_')
          .where((w) => w.isNotEmpty)
          .map(
            (w) => w == 'PO' ? 'PO' : '${w[0]}${w.substring(1).toLowerCase()}',
          )
          .join(' ');

      final id =
          _firstNonEmpty([doc['id'], doc['stock_movement_id'], doc['_id']]) ??
          'mov-${rows.length}';
      final uiId = _firstNonEmpty([doc['ui_id']]);
      final ref =
          uiId ?? (id.length >= 8 ? id.substring(0, 8).toUpperCase() : id);
      final ts =
          _toDateTimeOrNull(
            doc['created_at'] ?? doc['adjusted_date'] ?? doc['date'],
          ) ??
          DateTime.now();
      final qty =
          _toDoubleOrNull(doc['change_qty'] ?? doc['qty'] ?? doc['stocks']) ??
          0.0;
      final beforeQty = _toDoubleOrNull(
        doc['before_qty'] ?? doc['stocks_before'] ?? doc['previous_qty'],
      );
      final afterQty =
          _toDoubleOrNull(
            doc['after_qty'] ?? doc['stocks_after'] ?? doc['new_qty'],
          ) ??
          (beforeQty != null ? beforeQty + qty : null);
      final variantName = _firstNonEmpty([
        doc['variant_name'],
        doc['variant_label'],
      ]);
      final sourceCategory = sourceType.contains('PURCHASE') ||
              sourceType.contains('OPENING')
          ? 'purchase'
          : sourceType.contains('EXCHANGE')
          ? 'exchange'
          : sourceType.contains('RETURN')
          ? 'return'
          : sourceType.contains('SALE') || sourceType.contains('ORDER')
          ? 'sales'
          : 'stock';

      rows.add(
        StockMovementModel(
          id: id,
          type: displayType.isEmpty ? 'Adjustment' : displayType,
          sourceCategory: sourceCategory,
          quantity: qty,
          beforeQty: beforeQty,
          afterQty: afterQty,
          variantName: variantName,
          referenceNo: ref,
          timestamp: ts,
          note: _firstNonEmpty([
            doc['reason'],
            doc['description'],
            doc['notes'],
          ]),
        ),
      );
    }
    rows.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return rows;
  }

  /// Parses `GET /purchases/by/product/{shop_id}/{id}` into [PurchaseHistoryItem]
  /// entries using React's `extractProductLandedCost` (`ProductDetail.tsx:47-143`).
  static List<PurchaseHistoryItem> purchaseHistoryFromProductPurchases(
    List<Map<String, dynamic>> rawPurchases, {
    required String productId,
    double fallbackCost = 0.0,
  }) {
    final rows = <PurchaseHistoryItem>[];
    for (final p in rawPurchases) {
      final status = (p['status'] ?? '').toString().trim().toUpperCase();
      if (status == 'CANCELED' || status == 'CANCELLED' || status == 'DRAFT') {
        continue;
      }

      final calcInfos = _asMap(p['calculations'] ?? p['calculation_infos']);
      final distributeBy = (calcInfos['distribute_by'] ?? 'BY_VALUE')
          .toString()
          .toUpperCase();
      final charges = _asMap(p['charges_infos'] ?? p['charges']);
      final totalCharges =
          (_toDoubleOrNull(charges['transport_charge']) ?? 0.0) +
          (_toDoubleOrNull(charges['other_charge']) ?? 0.0);

      final items = _normalizeCollection(p['items'] ?? p['products']);
      var totalQty = 0.0;
      var totalSubtotal = 0.0;
      for (final it in items) {
        final sInfo = _asMap(it['stocks_infos'] ?? it['stock_infos']);
        final pInfo = _asMap(it['pricing_infos'] ?? it['price_infos']);
        final q =
            _toDoubleOrNull(
              sInfo['stocks'] ?? it['stocks'] ?? it['quantity'],
            ) ??
            0.0;
        final bp =
            _toDoubleOrNull(pInfo['buy_price'] ?? it['buy_price']) ?? 0.0;
        totalQty += q;
        totalSubtotal += q * bp;
      }

      final pid = _firstNonEmpty([p['id'], p['_id']]) ?? 'pur-${rows.length}';
      final poNo =
          _firstNonEmpty([
            p['ui_id'],
            p['po_number'],
            p['invoice_no'],
            p['bill_no'],
            if (pid.length >= 8) pid.substring(0, 8).toUpperCase(),
          ]) ??
          pid;
      final supplierInfos = _asMap(p['supplier_infos'] ?? p['supplier']);
      final vendor =
          _firstNonEmpty([
            supplierInfos['name'],
            supplierInfos['business_name'],
            p['supplier_name'],
            p['vendor_name'],
          ]) ??
          'Supplier';
      final date =
          _toDateTimeOrNull(
            p['purchase_date'] ?? p['order_date'] ?? p['created_at'],
          ) ??
          DateTime.now();

      for (final it in items) {
        final itPid = _firstNonEmpty([
          it['product_id'],
          it['inventory_id'],
          it['id'],
        ]);
        if (itPid != null && itPid != productId) continue;

        final sInfo = _asMap(it['stocks_infos'] ?? it['stock_infos']);
        final pInfo = _asMap(it['pricing_infos'] ?? it['price_infos']);
        final qty =
            _toDoubleOrNull(
              sInfo['stocks'] ?? it['stocks'] ?? it['quantity'],
            ) ??
            0.0;
        var baseBuyPrice =
            _toDoubleOrNull(pInfo['buy_price'] ?? it['buy_price']) ?? 0.0;
        if (baseBuyPrice <= 0 && qty > 0) {
          baseBuyPrice = (_toDoubleOrNull(it['total_amount']) ?? 0.0) / qty;
        }
        if (baseBuyPrice <= 0) baseBuyPrice = fallbackCost;

        var allocatedPerUnit = 0.0;
        if (totalCharges > 0) {
          if (distributeBy.contains('UNIT') && totalQty > 0) {
            allocatedPerUnit = totalCharges / totalQty;
          } else if (distributeBy.contains('EQUAL') && items.isNotEmpty) {
            allocatedPerUnit =
                (totalCharges / items.length) / (qty > 0 ? qty : 1.0);
          } else if (totalSubtotal > 0) {
            allocatedPerUnit = (baseBuyPrice / totalSubtotal) * totalCharges;
          } else if (totalQty > 0) {
            allocatedPerUnit = totalCharges / totalQty;
          }
        }

        double round2(double v) => (v * 100).round() / 100.0;
        final unitRounded = round2(baseBuyPrice);
        final allocRounded = round2(allocatedPerUnit);
        rows.add(
          PurchaseHistoryItem(
            id: '$pid-${rows.length}',
            poNumber: poNo,
            vendorName: vendor,
            date: date,
            unitPrice: unitRounded,
            allocatedCharges: allocRounded,
            landedCost: round2(unitRounded + allocRounded),
            qty: qty,
          ),
        );
      }
    }
    rows.sort((a, b) => b.date.compareTo(a.date));
    return rows;
  }
}
