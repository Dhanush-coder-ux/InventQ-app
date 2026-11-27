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
  }) {
    final pricingInfos = _asMap(raw['pricing_infos'] ?? raw['price_infos']);
    final stockInfos = _asMap(raw['stock_infos'] ?? raw['stocks_infos']);
    final typeInfos = _asMap(raw['type_infos']);
    final unitInfos = _asMap(raw['unit_infos']);
    final categoryInfos = _asMap(raw['category_infos']);
    final reorderInfos = _asMap(raw['reorder_point_infos']);
    final locationInfos = _asMap(raw['storage_location_infos']);
    final customFields = _asMap(raw['custom_fields']);
    final additionalInfos = _asMap(raw['additional_infos'] ?? raw['datas']);

    final id = _firstNonEmpty([raw['id'], raw['_id'], raw['product_id']]) ?? '';
    final name = _firstNonEmpty([raw['name'], raw['product_name']]) ?? 'Unnamed Product';
    final brand = _firstNonEmpty([
          raw['brand'],
          customFields['brand'],
          additionalInfos['brand'],
        ]) ??
        'Generic';

    final categoryId = _firstNonEmpty([
          raw['category_id'],
          categoryInfos['id'],
        ]) ??
        'cat-misc';
    final categoryName = _firstNonEmpty([
          raw['category_name'],
          categoryInfos['name'],
          raw['category'],
          categoryNamesById[categoryId],
        ]) ??
        'General';

    final unitId = _firstNonEmpty([
          raw['unit_id'],
          unitInfos['id'],
        ]) ??
        'unit-pcs';
    final unitName = _firstNonEmpty([
          raw['unit_name'],
          unitInfos['name'],
          raw['unit'],
          unitNamesById[unitId],
        ]) ??
        'Pieces';

    final barcode = _firstNonEmpty([raw['barcode'], customFields['barcode']]) ?? '';
    final sku = _firstNonEmpty([
          raw['sku'],
          customFields['sku'],
          additionalInfos['sku'],
          barcode,
          if (id.length >= 6) id.substring(id.length - 6),
        ]) ??
        '';

    final hsnCode = _firstNonEmpty([
      raw['hsn_code'],
      raw['hsn'],
      customFields['hsn'],
      additionalInfos['hsn'],
    ]);

    final mrp = _toDoubleOrNull(
      raw['mrp'] ?? pricingInfos['mrp'] ?? customFields['mrp'] ?? additionalInfos['mrp'],
    );
    final sellingPrice = _toDoubleOrNull(
          raw['sell_price'] ??
              pricingInfos['sell_price'] ??
              pricingInfos['selling_price'] ??
              raw['online_sell_price'] ??
              pricingInfos['online_sell_price'] ??
              customFields['sell_price'],
        ) ??
        0.0;
    final costPrice = _toDoubleOrNull(
          raw['buy_price'] ??
              pricingInfos['buy_price'] ??
              customFields['buy_price'] ??
              customFields['cost_to_make'],
        ) ??
        0.0;

    final buyPriceTaxInclusive = _toBool(
          raw['buy_price_tax_inclusive'] ??
              raw['cost_price_tax_inclusive'] ??
              customFields['buy_price_tax_inclusive'] ??
              customFields['cost_price_tax_inclusive'],
        ) ??
        false;

    final gstRate = _parseGst(
      raw['gst'] ?? pricingInfos['gst'] ?? customFields['gst'] ?? '0%',
    );

    final discountPercent = _toDoubleOrNull(
          raw['discount_percent'] ??
              pricingInfos['discount_percent'] ??
              customFields['discount_percent'],
        ) ??
        0.0;
    final discountAmount = _toDoubleOrNull(
          raw['discount_amount'] ?? pricingInfos['discount_amount'],
        ) ??
        0.0;
    final offerValidUntil = _toDateTimeOrNull(
      raw['offer_valid_until'] ??
          pricingInfos['offer_valid_until'] ??
          customFields['offer_valid_until'],
    );

    final subUnits = _parseSubUnits(unitInfos['sub_units'] ?? raw['sub_units']);
    final variants = _parseVariants(
      raw['variant_infos'] ?? raw['variants'] ?? raw['combinations'],
      fallbackMrp: mrp,
      fallbackSell: sellingPrice,
      fallbackCost: costPrice,
    );
    final batches = _parseBatches(
      raw['batch_infos'] ?? raw['batches'],
      fallbackCost: costPrice,
    );
    final serials = _extractAllSerials(
      raw: raw,
      customFields: customFields,
    );

    final hasVariants =
        (_toBool(typeInfos['has_variant']) ?? false) || variants.isNotEmpty;
    final batchTracking =
        (_toBool(typeInfos['has_batch']) ?? false) || batches.isNotEmpty;
    final serialTracking =
        (_toBool(typeInfos['has_serialno']) ?? false) || serials.isNotEmpty;
    final trackStock = _toBool(raw['have_tracking'] ?? raw['track_stock']) ?? true;

    final currentStock = _toDoubleOrNull(
          stockInfos['available_stocks'] ??
              stockInfos['physical_stocks'] ??
              stockInfos['stocks'] ??
              raw['stocks'] ??
              raw['quantity'],
        ) ??
        0.0;
    final openingStock =
        _toDoubleOrNull(customFields['opening_stock']) ?? currentStock;
    final reorderPoint = _toDoubleOrNull(
          reorderInfos['reorder_point'] ?? raw['reorder_point'],
        ) ??
        1.0;
    final maxStock = _toDoubleOrNull(
      customFields['max_stock'] ?? additionalInfos['max_stock'] ?? raw['max_stock'],
    );
    final location = _firstNonEmpty([
      locationInfos['storage_location'],
      locationInfos['name'],
      raw['storage_location'],
    ]);
    final visibleOnline = _toBool(raw['visible_online']) ?? true;

    final images = _parseStringList(
      raw['images'] ?? customFields['images'] ?? additionalInfos['images'],
    );

    final createdAt = _toDateTimeOrNull(raw['created_at']) ?? DateTime.now();
    final updatedAt = _toDateTimeOrNull(raw['updated_at']) ?? createdAt;

    return ProductModel(
      id: id,
      name: name,
      brand: brand,
      categoryId: categoryId,
      categoryName: categoryName,
      unitId: unitId,
      unitName: unitName,
      description: _firstNonEmpty([raw['description']]),
      barcode: barcode,
      sku: sku,
      hsnCode: hsnCode,
      mrp: mrp,
      sellingPrice: sellingPrice,
      costPrice: costPrice,
      buyPriceTaxInclusive: buyPriceTaxInclusive,
      gstRate: gstRate,
      discountPercent: discountPercent,
      discountAmount: discountAmount,
      offerValidUntil: offerValidUntil,
      trackStock: trackStock,
      openingStock: openingStock,
      currentStock: currentStock,
      reorderPoint: reorderPoint,
      maxStock: maxStock,
      location: location,
      visibleOnline: visibleOnline,
      hasVariants: hasVariants,
      batchTracking: batchTracking,
      serialTracking: serialTracking,
      subUnits: subUnits,
      variants: variants,
      batches: batches,
      serials: serials,
      imageUrls: images,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  /// Builds `CreateProdInvSchema` payload for `POST /inventories`.
  static Map<String, dynamic> toCreatePayload(
    ProductModel p, {
    required String shopId,
    required String categoryId,
    required String unitId,
  }) {
    final base = _sharedPayloadFields(
      p,
      shopId: shopId,
      categoryId: categoryId,
      unitId: unitId,
    );

    // Description is a required non-null string in CreateProdInvSchema.
    base['description'] = (p.description ?? '').trim().isNotEmpty
        ? p.description!.trim()
        : p.name.trim();
    base['sku'] = p.sku.trim();
    base['is_initial_stock'] = p.trackStock && p.openingStock > 0;

    if (p.hasVariants && p.variants.isNotEmpty) {
      base['variant_types'] = _extractVariantTypes(p.variants);
      base['variant_infos'] = p.variants
          .map((v) => _variantPayload(v, p, includeId: false))
          .toList();
    } else if (p.batchTracking && p.batches.isNotEmpty) {
      base['batches'] = p.batches.map((b) {
        return {
          'name': b.batchNumber,
          'manufacturing_date': _dateOnly(b.mfgDate),
          'expiry_date': _dateOnly(b.expDate),
          'stocks': b.initialQty > 0 ? b.initialQty : b.currentQty,
          'buy_price': b.costPrice,
          'sell_price': p.sellingPrice,
        };
      }).toList();
    } else if (p.trackStock && p.openingStock > 0) {
      base['stocks'] = p.openingStock;
      if (p.serialTracking && p.serials.isNotEmpty) {
        base['serial_numbers'] = p.serials.map((s) => s.serialNumber).toList();
      }
    }

    return base;
  }

  /// Builds `UpdateProdInvSchema` payload for `PUT /inventories`.
  static Map<String, dynamic> toUpdatePayload(
    ProductModel p, {
    required String shopId,
    required String categoryId,
    required String unitId,
  }) {
    final base = _sharedPayloadFields(
      p,
      shopId: shopId,
      categoryId: categoryId,
      unitId: unitId,
    );
    base['id'] = p.id;
    base['description'] = p.description?.trim();

    if (p.hasVariants && p.variants.isNotEmpty) {
      base['variant_types'] = _extractVariantTypes(p.variants);
      base['variant_infos'] = p.variants
          .map((v) => _variantPayload(v, p, includeId: true))
          .toList();
    }

    return base;
  }

  static Map<String, dynamic> _sharedPayloadFields(
    ProductModel p, {
    required String shopId,
    required String categoryId,
    required String unitId,
  }) {
    final gstStr = '${p.gstRate.toStringAsFixed(p.gstRate == p.gstRate.roundToDouble() ? 0 : 1)}%';
    return {
      'shop_id': shopId,
      'category_id': categoryId,
      'unit_id': unitId,
      'name': p.name.trim(),
      'brand': p.brand.trim().isNotEmpty ? p.brand.trim() : null,
      'barcode': p.hasVariants ? null : (p.barcode.trim().isNotEmpty ? p.barcode.trim() : null),
      'type_infos': {
        'has_variant': p.hasVariants,
        'has_batch': p.batchTracking,
        'has_serialno': p.serialTracking,
      },
      'have_tracking': p.trackStock,
      'storage_location': (p.location ?? '').trim().isNotEmpty ? p.location!.trim() : null,
      'buy_price': p.costPrice,
      'sell_price': p.sellingPrice,
      'online_sell_price': p.sellingPrice,
      'mrp': (p.mrp != null && p.mrp! > 0) ? p.mrp : null,
      'discount_percent': p.discountPercent,
      'offer_valid_until':
          p.offerValidUntil != null ? _dateOnly(p.offerValidUntil!) : null,
      'gst': gstStr,
      'reorder_point': p.reorderPoint,
      'visible_online': p.visibleOnline,
      'custom_fields': {
        'brand': p.brand.trim(),
        'sku': p.sku.trim(),
        if (p.hsnCode != null && p.hsnCode!.trim().isNotEmpty)
          'hsn': p.hsnCode!.trim(),
        if (p.mrp != null && p.mrp! > 0) 'mrp': p.mrp,
        if (p.maxStock != null) 'max_stock': p.maxStock,
        'sell_price': p.sellingPrice,
        'buy_price': p.costPrice,
        'cost_to_make': p.costPrice,
        'buy_price_tax_inclusive': p.buyPriceTaxInclusive,
        'cost_price_tax_inclusive': p.buyPriceTaxInclusive,
        'cost_tax_type': p.buyPriceTaxInclusive ? 'inclusive' : 'exclusive',
        'opening_stock': p.openingStock,
        'discount_percent': p.discountPercent,
        if (p.imageUrls.isNotEmpty) 'images': p.imageUrls,
      },
    };
  }

  static Map<String, dynamic> _variantPayload(
    ProductVariantModel v,
    ProductModel parent, {
    required bool includeId,
  }) {
    final isExistingId = includeId &&
        v.id.isNotEmpty &&
        !v.id.startsWith('var-') &&
        !v.id.startsWith('sku-');

    return {
      if (isExistingId) 'id': v.id,
      'name': v.displayName,
      'sku': v.sku,
      'barcode': (v.barcode ?? '').trim().isNotEmpty ? v.barcode!.trim() : null,
      'buy_price': v.costPrice,
      'sell_price': v.sellingPrice,
      'online_sell_price': v.sellingPrice,
      'mrp': (v.mrp != null && v.mrp! > 0) ? v.mrp : parent.mrp,
      'reorder_point': v.reorderPoint,
      'visible_online': parent.visibleOnline,
      if (!includeId && parent.trackStock && v.stock > 0) 'stocks': v.stock,
    };
  }

  static List<Map<String, dynamic>> _extractVariantTypes(
    List<ProductVariantModel> variants,
  ) {
    final Map<String, Set<String>> grouped = {};
    for (final v in variants) {
      for (final entry in v.attributes.entries) {
        grouped.putIfAbsent(entry.key, () => <String>{}).add(entry.value);
      }
    }
    return grouped.entries
        .map((e) => {'name': e.key, 'values': e.value.toList()})
        .toList();
  }

  static List<ProductVariantModel> _parseVariants(
    dynamic raw, {
    required double? fallbackMrp,
    required double fallbackSell,
    required double fallbackCost,
  }) {
    final list = _normalizeCollection(raw);
    return list.asMap().entries.map((entry) {
      final idx = entry.key;
      final v = entry.value;
      final pricing = _asMap(v['pricing_infos'] ?? v['price_infos']);
      final stock = _asMap(v['stock_infos'] ?? v['stocks_infos']);
      final reorder = _asMap(v['reorder_point_infos']);
      final datas = _asMap(v['datas']);

      final id = _firstNonEmpty([v['id'], v['_id'], v['variant_id']]) ?? 'var-$idx';
      final name = _firstNonEmpty([v['variant_name'], v['name']]) ?? 'Variant ${idx + 1}';
      final attrs = _parseVariantAttributes(v['attributes'], name);
      final barcode = _firstNonEmpty([v['barcode'], datas['barcode']]);
      final sku = _firstNonEmpty([v['sku'], datas['sku'], barcode]) ?? id;

      var qty = _toDoubleOrNull(
        stock['available_stocks'] ??
            stock['physical_stocks'] ??
            v['stocks'] ??
            v['stock'] ??
            datas['stocks'],
      );
      if (qty == null) {
        final nestedBatches = _normalizeCollection(v['batch_infos'] ?? v['batches']);
        if (nestedBatches.isNotEmpty) {
          qty = nestedBatches.fold<double>(0.0, (sum, b) {
            final bs = _asMap(b['stock_infos'] ?? b['stocks_infos']);
            return sum +
                (_toDoubleOrNull(
                      bs['available_stocks'] ?? bs['physical_stocks'] ?? b['stocks'],
                    ) ??
                    0.0);
          });
        }
      }

      return ProductVariantModel(
        id: id,
        sku: sku,
        barcode: barcode,
        attributes: attrs,
        sellingPrice: _toDoubleOrNull(
              pricing['sell_price'] ?? v['sell_price'] ?? v['price'] ?? datas['sell_price'],
            ) ??
            fallbackSell,
        costPrice: _toDoubleOrNull(
              pricing['buy_price'] ?? v['buy_price'] ?? datas['buy_price'],
            ) ??
            fallbackCost,
        mrp: _toDoubleOrNull(v['mrp'] ?? pricing['mrp']) ?? fallbackMrp,
        stock: qty ?? 0.0,
        reorderPoint: _toDoubleOrNull(reorder['reorder_point'] ?? v['reorder_point']) ?? 1.0,
        isActive: _toBool(v['is_active']) ?? true,
      );
    }).toList();
  }

  static Map<String, String> _parseVariantAttributes(dynamic rawAttrs, String name) {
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
      final expInfos = _asMap(b['expiration_infos']);

      final id = _firstNonEmpty([b['id'], b['_id'], b['batch_id']]) ?? 'batch-$idx';
      final number = _firstNonEmpty([
            b['batch_number'],
            b['batch_name'],
            b['batch_no'],
            b['name'],
          ]) ??
          'BATCH-${idx + 1}';

      final mfg = _toDateTimeOrNull(
            b['mfg_date'] ??
                b['manufacturing_date'] ??
                expInfos['manufacturing_date'],
          ) ??
          now;
      final exp = _toDateTimeOrNull(
            b['expiry_date'] ??
                b['exp_date'] ??
                expInfos['expiry_date'],
          ) ??
          now.add(const Duration(days: 180));

      final currentQty = _toDoubleOrNull(
            stock['available_stocks'] ??
                stock['physical_stocks'] ??
                b['stocks'] ??
                b['current_qty'],
          ) ??
          0.0;
      final initialQty =
          _toDoubleOrNull(b['initial_qty'] ?? stock['physical_stocks']) ?? currentQty;

      return ProductBatchModel(
        id: id,
        batchNumber: number,
        mfgDate: mfg,
        expDate: exp,
        initialQty: initialQty,
        currentQty: currentQty,
        costPrice: _toDoubleOrNull(pricing['buy_price'] ?? b['buy_price']) ?? fallbackCost,
      );
    }).toList();
  }

  static List<ProductSubUnitModel> _parseSubUnits(dynamic raw) {
    if (raw is! List) return const [];
    final out = <ProductSubUnitModel>[];
    for (final entry in raw.whereType<Map>()) {
      final m = Map<String, dynamic>.from(entry);
      final name = _firstNonEmpty([m['name'], m['unit_name']]);
      final factor = _toDoubleOrNull(m['factor']);
      if (name != null && factor != null && factor > 0) {
        out.add(
          ProductSubUnitModel(
            name: name,
            shortName: _firstNonEmpty([m['short_name'], m['shortName']]),
            factor: factor,
          ),
        );
      }
    }
    return out;
  }

  static List<ProductSerialModel> _extractAllSerials({
    required Map<String, dynamic> raw,
    required Map<String, dynamic> customFields,
  }) {
    final all = <ProductSerialModel>[];
    final seen = <String>{};

    void append(List<ProductSerialModel> list) {
      for (final s in list) {
        final key = '${s.variantId ?? ""}|${s.batchId ?? ""}|${s.serialNumber}';
        if (seen.add(key)) {
          all.add(s);
        }
      }
    }

    append(
      _parseSerials(
        raw['serialno_infos'] ??
            raw['serial_numbers'] ??
            customFields['serial_numbers'],
      ),
    );

    final rawVariants = _normalizeCollection(
      raw['variant_infos'] ?? raw['variants'] ?? raw['combinations'],
    );
    for (final v in rawVariants) {
      final vid = _firstNonEmpty([v['id'], v['_id'], v['variant_id']]);
      append(
        _parseSerials(
          v['serialno_infos'] ?? v['serial_numbers'],
          defaultVariantId: vid,
        ),
      );
      for (final b in _normalizeCollection(v['batch_infos'] ?? v['batches'])) {
        final bid = _firstNonEmpty([b['id'], b['_id'], b['batch_id']]);
        append(
          _parseSerials(
            b['serialno_infos'] ?? b['serial_numbers'],
            defaultVariantId: vid,
            defaultBatchId: bid,
          ),
        );
      }
    }

    for (final b in _normalizeCollection(raw['batch_infos'] ?? raw['batches'])) {
      final bid = _firstNonEmpty([b['id'], b['_id'], b['batch_id']]);
      append(
        _parseSerials(
          b['serialno_infos'] ?? b['serial_numbers'],
          defaultBatchId: bid,
        ),
      );
    }

    return all;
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
          m['name'],
          m['serial'],
          m['serialno'],
        ]);
        if (serialNumber == null) continue;
        final statusStr = (m['status']?.toString() ?? 'available').toLowerCase();
        final status = SerialStatus.values.firstWhere(
          (e) => e.name == statusStr ||
              (statusStr == 'consumed' && e == SerialStatus.sold),
          orElse: () => SerialStatus.available,
        );
        results.add(
          ProductSerialModel(
            id: _firstNonEmpty([m['id'], m['_id'], m['serialno_id']]) ?? '',
            variantId: _firstNonEmpty([m['variant_id'], m['variantId']]) ??
                defaultVariantId,
            batchId: _firstNonEmpty([m['batch_id'], m['batchId']]) ??
                defaultBatchId,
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

  static List<String> _parseStringList(dynamic val) {
    if (val is! List) return const [];
    return val
        .map((e) => e?.toString().trim() ?? '')
        .where((s) => s.isNotEmpty)
        .toList();
  }

  static String _dateOnly(DateTime dt) => dt.toIso8601String().split('T').first;
}
