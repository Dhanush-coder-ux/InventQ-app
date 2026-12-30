import 'dart:math';
import 'dart:typed_data';
import 'package:dio/dio.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../../core/utils/excel_import_validator.dart';
import '../../../settings/data/mappers/settings_dto_mapper.dart';
import '../../../settings/data/models/settings_model.dart';
import '../mappers/product_dto_mapper.dart';
import '../models/product_filter.dart';
import '../models/product_model.dart';
import 'product_repository.dart';

/// Live HTTP implementation of [IProductRepository] backed by
/// `inventq-product-service` (`/products/*`), `inventq-inventory-service`
/// (`/inventory/*` for stock/pricing), `inventq-utility-service`
/// (`/catalog/*` categories & units, `/custom-fields/values/*`), and
/// `inventq-stockmovement-service` (`/stock-movements/*` history).
class ApiProductRepository implements IProductRepository {
  final ApiClient _apiClient;
  final String? Function() _shopIdGetter;

  final Map<String, String> _categoryIdToName = {};
  final Map<String, String> _categoryNameToId = {};
  final Map<String, String> _unitIdToName = {};
  final Map<String, String> _unitNameToId = {};
  final Map<String, List<ProductSubUnitModel>> _unitSubUnitsByCode = {};
  List<String>? _cachedBrands;

  ApiProductRepository({
    required ApiClient apiClient,
    required String? Function() shopIdGetter,
  }) : _apiClient = apiClient,
       _shopIdGetter = shopIdGetter;

  String _requireShopId() {
    final id = _shopIdGetter()?.trim() ?? '';
    if (id.isEmpty || id == 'string') {
      throw const ValidationException(
        message: 'Select an active store before managing products.',
      );
    }
    return id;
  }

  String _newIdempotencyKey() {
    final rand = Random.secure();
    final suffix = List.generate(
      8,
      (_) => rand.nextInt(36).toRadixString(36),
    ).join();
    return 'mob-${DateTime.now().microsecondsSinceEpoch}-$suffix';
  }

  Map<String, List<Map<String, dynamic>>> _groupInventoryByProduct(
    List<Map<String, dynamic>> rows,
  ) {
    final out = <String, List<Map<String, dynamic>>>{};
    for (final row in rows) {
      final pid = (row['product_id'] ?? '').toString().trim();
      if (pid.isEmpty) continue;
      out.putIfAbsent(pid, () => <Map<String, dynamic>>[]).add(row);
    }
    return out;
  }

  @override
  Future<List<ProductModel>> getProducts({ProductFilter? filter}) async {
    final shopId = _requireShopId();
    await _ensureCatalogMetadataLoaded(shopId);

    final results = await Future.wait<dynamic>([
      _apiClient.get(
        ApiEndpoints.productsByShop(shopId),
        queryParameters: const <String, dynamic>{'limit': 200, 'offset': 0},
      ),
      _apiClient.get(
        ApiEndpoints.inventoryByShop(shopId),
        queryParameters: const <String, dynamic>{'limit': 200, 'offset': 0},
      ),
    ]);

    final inventoryByProduct = _groupInventoryByProduct(
      ApiResponseParser.extractList(results[1]),
    );

    final items = <ProductModel>[];
    for (final raw in ApiResponseParser.extractList(results[0])) {
      if (filter?.activeOnly == true && raw['is_active'] != true) continue;
      if (filter?.inactiveOnly == true && raw['is_active'] != false) continue;
      final pid = (raw['id'] ?? '').toString();
      items.add(
        ProductDtoMapper.fromBackendJson(
          <String, dynamic>{
            ...raw,
            '_inventory_items': inventoryByProduct[pid] ?? const [],
          },
          categoryNamesById: _categoryIdToName,
          unitNamesById: _unitIdToName,
          unitSubUnitsByCode: _unitSubUnitsByCode,
        ),
      );
    }

    _cachedBrands =
        items
            .map((p) => p.brand.trim())
            .where((b) => b.isNotEmpty)
            .toSet()
            .toList()
          ..sort();

    return _applyFilterAndSort(items, filter);
  }

  Future<List<Map<String, dynamic>>> _fetchInventoryForProduct(
    String shopId,
    String productId,
  ) async {
    try {
      final res = await _apiClient.get(
        ApiEndpoints.inventoryByProduct(productId),
        queryParameters: <String, dynamic>{'shop_id': shopId},
      );
      final map = ApiResponseParser.extractMap(res);
      if (map == null) return const [];
      final inventory = map['inventory'];
      if (inventory is Map) {
        return <Map<String, dynamic>>[Map<String, dynamic>.from(inventory)];
      }
      final variants = map['variants'];
      if (variants is List) {
        return variants
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      if (map.containsKey('product_id') && map.containsKey('id')) {
        return <Map<String, dynamic>>[map];
      }
      return const [];
    } on ApiException catch (e) {
      if (e.statusCode == 404) return const [];
      rethrow;
    }
  }

  Future<List<StockMovementModel>> _fetchProductMovements(
    String shopId,
    String productId,
  ) async {
    try {
      final res = await _apiClient.get(
        ApiEndpoints.stockMovementsByShop(shopId),
        queryParameters: <String, dynamic>{
          'product_id': productId,
          'limit': 100,
          'offset': 0,
        },
      );
      return ProductDtoMapper.stockMovementsFromProductHistory(
        ApiResponseParser.extractList(res),
        productId: productId,
      );
    } catch (_) {
      return const [];
    }
  }

  Future<List<PurchaseHistoryItem>> _fetchProductPurchases(
    String shopId,
    String productId, {
    double fallbackCost = 0.0,
  }) async {
    try {
      final res = await _apiClient.get(
        ApiEndpoints.purchasesProjectionByShop(shopId),
        queryParameters: <String, dynamic>{
          'product_id': productId,
          'limit': 200,
          'offset': 0,
        },
      );
      final rawList = ApiResponseParser.extractList(res);
      if (rawList.isNotEmpty) {
        final parsed = ProductDtoMapper.purchaseHistoryFromProductPurchases(
          rawList,
          productId: productId,
          fallbackCost: fallbackCost,
        );
        if (parsed.isNotEmpty) return parsed;
      }
    } catch (_) {
      // Fallback to shop purchase listing below
    }
    try {
      final res = await _apiClient.get(
        ApiEndpoints.purchasesByShop(shopId),
        queryParameters: const <String, dynamic>{'limit': 200, 'offset': 0},
      );
      return ProductDtoMapper.purchaseHistoryFromProductPurchases(
        ApiResponseParser.extractList(res),
        productId: productId,
        fallbackCost: fallbackCost,
      );
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<ProductModel?> getProductById(String id) async {
    final shopId = _requireShopId();
    await _ensureCatalogMetadataLoaded(shopId);
    try {
      final raw = await _apiClient.get(
        ApiEndpoints.productById(id),
        queryParameters: <String, dynamic>{'shop_id': shopId},
      );
      final map = ApiResponseParser.extractMap(raw);
      if (map == null) return null;

      final inventoryItems = await _fetchInventoryForProduct(shopId, id);
      final base = ProductDtoMapper.fromBackendJson(
        <String, dynamic>{...map, '_inventory_items': inventoryItems},
        categoryNamesById: _categoryIdToName,
        unitNamesById: _unitIdToName,
        unitSubUnitsByCode: _unitSubUnitsByCode,
      );
      final results = await Future.wait<dynamic>([
        _fetchProductMovements(shopId, id),
        _fetchProductPurchases(shopId, id, fallbackCost: base.costPrice),
        getProductCustomFieldValues(id),
      ]);
      return base.copyWith(
        stockMovements: results[0] as List<StockMovementModel>,
        purchaseHistory: results[1] as List<PurchaseHistoryItem>,
        customFieldValues: results[2] as Map<String, String>,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  @override
  Future<ProductModel?> getProductByBarcode(String barcode) async {
    final clean = barcode.trim();
    if (clean.isEmpty) return null;
    final shopId = _requireShopId();
    await _ensureCatalogMetadataLoaded(shopId);

    List<ProductModel> matches;
    try {
      final res = await _apiClient.get(
        ApiEndpoints.productsSearch,
        queryParameters: <String, dynamic>{
          'shop_id': shopId,
          'q': clean,
          'limit': 50,
        },
      );
      matches = ApiResponseParser.extractList(res)
          .map(
            (raw) => ProductDtoMapper.fromBackendJson(
              raw,
              categoryNamesById: _categoryIdToName,
              unitNamesById: _unitIdToName,
              unitSubUnitsByCode: _unitSubUnitsByCode,
            ),
          )
          .toList();
    } catch (_) {
      matches = await getProducts(filter: ProductFilter(query: clean));
    }

    final lower = clean.toLowerCase();
    for (final p in matches) {
      if (p.barcode.toLowerCase() == lower || p.sku.toLowerCase() == lower) {
        return p;
      }
      if (p.variants.any(
        (v) =>
            (v.barcode ?? '').toLowerCase() == lower ||
            v.sku.toLowerCase() == lower,
      )) {
        return p;
      }
    }
    return null;
  }

  @override
  Future<List<String>> getCategories() async {
    final shopId = _requireShopId();
    final rows = await _fetchCategoriesRaw(shopId);
    _indexMetadata(rows, _categoryIdToName, _categoryNameToId);
    return _categoryIdToName.values.toSet().toList()..sort();
  }

  @override
  Future<List<String>> getUnits() async {
    final rows = await _fetchUnitsRaw();
    _indexMetadata(rows, _unitIdToName, _unitNameToId);
    return _unitIdToName.values.toSet().toList()..sort();
  }

  @override
  Future<List<String>> getBrands() async {
    if (_cachedBrands != null) return List<String>.unmodifiable(_cachedBrands!);
    final products = await getProducts();
    return products
        .map((p) => p.brand.trim())
        .where((b) => b.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
  }

  @override
  Future<ProductModel> createProduct(ProductModel product) async {
    final shopId = _requireShopId();
    await _ensureCatalogMetadataLoaded(shopId);
    final categoryId = _resolveCategoryCode(product);
    final unitId = _resolveUnitCode(product);

    final payload = ProductDtoMapper.toCreatePayload(
      product,
      shopId: shopId,
      categoryId: categoryId,
      unitId: unitId,
    );

    final raw = await _apiClient.post(
      ApiEndpoints.products,
      data: payload,
      options: Options(headers: {'X-Idempotency-Key': _newIdempotencyKey()}),
    );
    final map = ApiResponseParser.extractMap(raw);
    if (map == null) {
      return product.copyWith(categoryId: categoryId, unitId: unitId);
    }

    final createdId = (map['id'] ?? '').toString().trim();
    var created = ProductDtoMapper.fromBackendJson(
      map,
      categoryNamesById: _categoryIdToName,
      unitNamesById: _unitIdToName,
      unitSubUnitsByCode: _unitSubUnitsByCode,
    );

    if (createdId.isNotEmpty) {
      final stockPayloads = ProductDtoMapper.toOpeningStockPayloads(
        product,
        shopId: shopId,
        productId: createdId,
      );
      if (stockPayloads.isNotEmpty) {
        for (final stockPayload in stockPayloads) {
          await _apiClient.post(
            ApiEndpoints.inventoryStockIn,
            data: stockPayload,
            options: Options(
              headers: {'X-Idempotency-Key': _newIdempotencyKey()},
            ),
          );
        }
        await _apiClient.post(
          ApiEndpoints.productsActivate,
          data: <String, dynamic>{'product_id': createdId},
        );
        final refreshed = await getProductById(createdId);
        if (refreshed != null) created = refreshed;
      }
    }
    return created;
  }

  @override
  Future<ProductModel> updateProduct(ProductModel product) async {
    final shopId = _requireShopId();
    await _ensureCatalogMetadataLoaded(shopId);
    final categoryId = _resolveCategoryCode(product);
    final unitId = _resolveUnitCode(product);

    final payload = ProductDtoMapper.toUpdatePayload(
      product,
      shopId: shopId,
      categoryId: categoryId,
      unitId: unitId,
    );

    final raw = await _apiClient.patch(
      ApiEndpoints.productById(product.id),
      queryParameters: <String, dynamic>{'shop_id': shopId},
      data: payload,
    );
    final map = ApiResponseParser.extractMap(raw);
    if (product.hasVariants && map?['variants'] is! List) {
      if (_shopIdGetter() != shopId) {
        throw StateError('Active shop changed while saving the product.');
      }
      final refreshed = await getProductById(product.id);
      if (refreshed != null) return refreshed;
    }
    if (map == null) {
      return product.copyWith(
        categoryId: categoryId,
        unitId: unitId,
        updatedAt: DateTime.now(),
      );
    }
    return ProductDtoMapper.fromBackendJson(
      map,
      categoryNamesById: _categoryIdToName,
      unitNamesById: _unitIdToName,
      unitSubUnitsByCode: _unitSubUnitsByCode,
    );
  }

  @override
  Future<bool> deleteProduct(String id) async {
    final shopId = _requireShopId();
    await _apiClient.delete(
      ApiEndpoints.productById(id),
      queryParameters: <String, dynamic>{'shop_id': shopId},
    );
    return true;
  }

  @override
  Future<void> bulkDeleteProducts(List<String> ids) async {
    for (final id in ids) {
      await deleteProduct(id);
    }
  }

  @override
  Future<Uint8List> exportProducts({
    required String format,
    required String scope,
    ProductFilter? filter,
    List<ProductModel>? visibleProducts,
    int startIndex = 0,
    int endIndex = 50,
  }) async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Product export/download is not supported by the inventq backend API.',
    );
  }

  @override
  Future<List<Map<String, dynamic>>> getProductNames() async {
    final products = await getProducts();
    return products
        .map(
          (p) => <String, dynamic>{
            'id': p.id,
            'name': p.name,
            'sku': p.sku,
            'barcode': p.barcode,
          },
        )
        .toList();
  }

  @override
  Future<int> bulkImportProducts(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return 0;
    final shopId = _requireShopId();
    await _ensureCatalogMetadataLoaded(shopId);

    final items = <Map<String, dynamic>>[];
    final rowNumbers = <int>[];
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final name = '${row['name'] ?? row['Name'] ?? row['product_name'] ?? ''}'
          .trim();
      if (name.isEmpty) continue;
      final catInput =
          '${row['category'] ?? row['Category'] ?? row['category_name'] ?? ''}'
              .trim();
      final unitInput =
          '${row['unit'] ?? row['Unit'] ?? row['unit_name'] ?? 'pcs'}'.trim();

      final categoryCode =
          _categoryNameToId[catInput.toLowerCase()] ??
          (catInput.isNotEmpty
              ? catInput
              : (_categoryIdToName.keys.firstOrNull ?? 'general'));
      final unitCode =
          _unitNameToId[unitInput.toLowerCase()] ??
          (unitInput.isNotEmpty
              ? unitInput
              : (_unitIdToName.keys.firstOrNull ?? 'pcs'));

      final sellPrice =
          double.tryParse(
            '${row['sell_price'] ?? row['selling_price'] ?? row['Selling Price'] ?? 0}',
          ) ??
          0.0;
      final buyPriceRaw =
          row['buy_price'] ?? row['cost_price'] ?? row['Cost Price'];
      final buyPrice = buyPriceRaw != null && '$buyPriceRaw'.trim().isNotEmpty
          ? double.tryParse('$buyPriceRaw')
          : null;
      final gst =
          double.tryParse(
            '${row['gst'] ?? row['gst_rate'] ?? row['GST %'] ?? 0}'.replaceAll(
              '%',
              '',
            ),
          ) ??
          0.0;
      final rawTracked = row['have_tracking'] ?? row['track_stock'];
      final isTracked = rawTracked == null
          ? true
          : !const {
              'false',
              '0',
              'no',
              'n',
            }.contains('$rawTracked'.trim().toLowerCase());
      final rawStocks =
          row['opening_stock'] ?? row['stocks'] ?? row['stock'] ?? row['Stock'];
      final parsedStocks = rawStocks != null && '$rawStocks'.trim().isNotEmpty
          ? double.tryParse('$rawStocks')
          : null;
      final hasLimitedStock = !isTracked && parsedStocks != null;
      final parsedMrp = double.tryParse('${row['mrp'] ?? row['MRP'] ?? ''}');
      final effectiveMrp = (parsedMrp == null || parsedMrp <= 0)
          ? (sellPrice > 0 ? sellPrice : null)
          : (sellPrice > parsedMrp ? sellPrice : parsedMrp);

      items.add(<String, dynamic>{
        'name': name,
        if ('${row['brand'] ?? row['Brand'] ?? ''}'.trim().isNotEmpty)
          'brand': '${row['brand'] ?? row['Brand'] ?? ''}'.trim(),
        'category': categoryCode,
        'unit': unitCode,
        if ('${row['description'] ?? row['Description'] ?? ''}'
            .trim()
            .isNotEmpty)
          'description': '${row['description'] ?? row['Description']}'.trim(),
        'mrp': ?effectiveMrp,
        if (!isTracked && buyPrice != null) 'buy_price': buyPrice,
        'sell_price': sellPrice,
        'gst_percent': gst,
        'have_tracking': isTracked,
        if (!isTracked) ...{
          'not_tracked_type': hasLimitedStock ? 'LIMITED' : 'UNLIMITED',
          if (hasLimitedStock) 'stock_qty': parsedStocks,
        },
      });
      rowNumbers.add(int.tryParse('${row['_rowIndex'] ?? ''}') ?? (i + 2));
    }

    if (items.isEmpty) {
      throw const ValidationException(
        message: 'No valid product rows found to import.',
      );
    }

    try {
      await _apiClient.post(
        ApiEndpoints.automationImport,
        data: <String, dynamic>{
          'service': 'product',
          'shop_id': shopId,
          'items': items,
          'row_numbers': rowNumbers,
          'completed': false,
        },
      );
      return items.length;
    } catch (e) {
      if (!ExcelImportValidator.isAutomationUnavailable(e)) rethrow;
      // Fallback to direct product bulk-import when automation service is unavailable.
      final res = await _apiClient.post(
        ApiEndpoints.productsBulkImport,
        data: <String, dynamic>{'shop_id': shopId, 'items': items},
      );
      final map =
          ApiResponseParser.extractMap(res) ?? const <String, dynamic>{};
      final createdCount =
          int.tryParse(
            '${map['created_count'] ?? map['imported_count'] ?? 0}',
          ) ??
          0;
      final rawErrors = map['errors'];
      if (rawErrors is List && rawErrors.isNotEmpty) {
        throw ValidationException(
          message: ExcelImportValidator.formatDirectBulkErrors(
            succeededCount: createdCount,
            errors: rawErrors,
            rowNumbers: rowNumbers,
          ),
        );
      }
      return createdCount > 0 ? createdCount : items.length;
    }
  }

  @override
  Future<bool> checkSkuAvailable(String sku, {String? excludeProductId}) async {
    final clean = sku.trim().toLowerCase();
    if (clean.isEmpty) return true;
    final matches = await getProducts(filter: ProductFilter(query: sku.trim()));
    return !matches.any((p) {
      if (excludeProductId != null && p.id == excludeProductId) return false;
      if (p.sku.toLowerCase() == clean) return true;
      return p.variants.any((v) => v.sku.toLowerCase() == clean);
    });
  }

  @override
  Future<bool> checkProductNameAvailable(String name) async {
    final clean = name.trim().toLowerCase();
    if (clean.isEmpty) return true;
    final products = await getProducts();
    return !products.any((p) => p.name.trim().toLowerCase() == clean);
  }

  @override
  Future<List<String>> uploadProductImages(
    String productId,
    List<String> filePaths,
  ) async {
    final shopId = _requireShopId();
    if (filePaths.isEmpty) return const [];
    final files = <MultipartFile>[];
    for (final path in filePaths.take(3)) {
      if (path.trim().isEmpty) continue;
      files.add(await ApiClient.multipartFileFromPath(path));
    }
    if (files.isEmpty) return const [];

    final formData = FormData.fromMap(<String, dynamic>{'files': files});
    final raw = await _apiClient.postMultipart(
      ApiEndpoints.productImages(productId),
      formData: formData,
      queryParameters: <String, dynamic>{'shop_id': shopId},
    );
    final map = ApiResponseParser.extractMap(raw);
    final urls = map?['image_urls'];
    if (urls is List) {
      return urls
          .map((e) => e?.toString().trim() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
    }
    final refreshed = await getProductById(productId);
    return refreshed?.imageUrls ?? const [];
  }

  @override
  Future<void> deleteProductImages(String productId, List<String> urls) async {
    _requireShopId();
    throw const ApiException(
      statusCode: 501,
      title: 'Not Supported',
      message:
          'Deleting product images is not supported; upload replacements with replace=true instead.',
    );
  }

  Future<Map<String, dynamic>> _fetchRawCustomFieldValues(
    String shopId,
    String productId,
  ) async {
    final res = await _apiClient.get(
      ApiEndpoints.customFieldValuesByEntity('product', productId),
      queryParameters: <String, dynamic>{'shop_id': shopId},
    );
    final map = ApiResponseParser.extractMap(res) ?? <String, dynamic>{};
    final values = map['values'];
    return values is Map
        ? Map<String, dynamic>.from(values)
        : <String, dynamic>{};
  }

  Future<List<CustomFieldDefinition>> _fetchCustomFieldDefinitions(
    String shopId,
  ) async {
    final res = await _apiClient.get(
      ApiEndpoints.customFieldDefinitionsByShop(shopId),
      queryParameters: <String, dynamic>{'entity_type': 'product'},
    );
    return ApiResponseParser.extractList(
      res,
    ).map(SettingsDtoMapper.customFieldFromApi).toList();
  }

  @override
  Future<Map<String, String>> getProductCustomFieldValues(
    String productId,
  ) async {
    final shopId = _requireShopId();
    try {
      final rawValues = await _fetchRawCustomFieldValues(shopId, productId);
      final defs = await _fetchCustomFieldDefinitions(shopId);
      final keyToId = <String, String>{
        for (final d in defs)
          if (d.fieldName.isNotEmpty && d.id.isNotEmpty) d.fieldName: d.id,
      };
      return <String, String>{
        for (final e in rawValues.entries)
          keyToId[e.key] ?? e.key: e.value?.toString() ?? '',
      };
    } catch (_) {
      return const {};
    }
  }

  @override
  Future<void> upsertProductCustomFieldValues(
    String productId,
    Map<String, String> values,
  ) async {
    final shopId = _requireShopId();
    if (values.isEmpty) return;

    final defs = await _fetchCustomFieldDefinitions(shopId);
    final idToKey = <String, String>{
      for (final d in defs)
        if (d.id.isNotEmpty && d.fieldName.isNotEmpty) d.id: d.fieldName,
    };

    final merged = await _fetchRawCustomFieldValues(shopId, productId);
    for (final e in values.entries) {
      merged[idToKey[e.key] ?? e.key] = e.value;
    }
    if (merged.isEmpty) return;

    final raw = await _apiClient.get(
      ApiEndpoints.productById(productId),
      queryParameters: <String, dynamic>{'shop_id': shopId},
    );
    final category = (ApiResponseParser.extractMap(raw)?['category'] ?? '')
        .toString()
        .trim();

    await _apiClient.post(
      ApiEndpoints.customFieldValues,
      data: <String, dynamic>{
        'shop_id': shopId,
        'entity_type': 'product',
        'entity_id': productId,
        if (category.isNotEmpty) 'category': category,
        'values': merged,
      },
    );
  }

  Future<void> _ensureCatalogMetadataLoaded(String shopId) async {
    if (_categoryIdToName.isEmpty) {
      try {
        final cats = await _fetchCategoriesRaw(shopId);
        _indexMetadata(cats, _categoryIdToName, _categoryNameToId);
      } catch (_) {}
    }
    if (_unitIdToName.isEmpty || _unitSubUnitsByCode.isEmpty) {
      try {
        final units = await _fetchUnitsRaw(shopId);
        _indexMetadata(units, _unitIdToName, _unitNameToId);
        _indexUnitSubUnits(units);
      } catch (_) {}
    }
  }

  Future<List<Map<String, dynamic>>> _fetchCategoriesRaw(String shopId) async {
    final raw = await _apiClient.get(
      ApiEndpoints.catalogProductCategories,
      queryParameters: <String, dynamic>{'shop_id': shopId},
    );
    return ApiResponseParser.extractList(raw);
  }

  Future<List<Map<String, dynamic>>> _fetchUnitsRaw([String? shopId]) async {
    final raw = await _apiClient.get(
      ApiEndpoints.catalogUnits,
      queryParameters: (shopId != null && shopId.isNotEmpty)
          ? <String, dynamic>{'shop_id': shopId}
          : null,
    );
    return ApiResponseParser.extractList(raw);
  }

  void _indexUnitSubUnits(List<Map<String, dynamic>> rawUnits) {
    _unitSubUnitsByCode.clear();
    for (final row in rawUnits) {
      final rawSubs = row['sub_units'];
      if (rawSubs is! List || rawSubs.isEmpty) continue;
      final parsed = <ProductSubUnitModel>[];
      for (final s in rawSubs) {
        if (s is! Map) continue;
        final code = (s['sub_unit_code'] ?? s['name'] ?? s['code'] ?? '')
            .toString()
            .trim();
        final rawConversionFactor = s['conversion_factor'];
        final rawFactor = double.tryParse(
          '${rawConversionFactor ?? s['factor'] ?? ''}',
        );
        if (code.isNotEmpty &&
            rawFactor != null &&
            rawFactor.isFinite &&
            rawFactor > 0) {
          // Backend `conversion_factor` stores sub-units per base unit (e.g.
          // 1000 for kg -> g, 1000000 for kg -> mg), while Flutter Billing
          // stores base-units per sub-unit (0.001 for g, 0.000001 for mg).
          final normalizedFactor =
              rawConversionFactor != null && rawFactor > 1.0
              ? 1.0 / rawFactor
              : rawFactor;
          parsed.add(
            ProductSubUnitModel(
              name: code,
              shortName: (s['short_name'] ?? code).toString().trim(),
              factor: normalizedFactor,
            ),
          );
        }
      }
      if (parsed.isEmpty) continue;
      for (final key in [row['code'], row['symbol'], row['name']]) {
        final k = (key ?? '').toString().trim().toLowerCase();
        if (k.isNotEmpty) _unitSubUnitsByCode[k] = parsed;
      }
    }
  }

  void _indexMetadata(
    List<Map<String, dynamic>> rawList,
    Map<String, String> idToName,
    Map<String, String> nameToId,
  ) {
    idToName.clear();
    nameToId.clear();
    for (final row in rawList) {
      final id = (row['code'] ?? row['id'] ?? row['_id'] ?? '')
          .toString()
          .trim();
      final name = (row['name'] ?? row['short_name'] ?? '').toString().trim();
      if (id.isNotEmpty && name.isNotEmpty) {
        idToName[id] = name;
        nameToId[name.toLowerCase()] = id;
      }
    }
  }

  String _resolveCategoryCode(ProductModel product) {
    final id = product.categoryId.trim();
    if (_categoryIdToName.containsKey(id)) return id;
    final byName = _categoryNameToId[product.categoryName.trim().toLowerCase()];
    if (byName != null) return byName;
    if (id.isNotEmpty) return id;
    if (_categoryIdToName.isNotEmpty) {
      throw ValidationException(
        message:
            'Category "${product.categoryName}" is not configured for this shop. Please select or create a valid category.',
      );
    }
    return 'general';
  }

  String _resolveUnitCode(ProductModel product) {
    final id = product.unitId.trim();
    if (_unitIdToName.containsKey(id)) return id;
    final byName = _unitNameToId[product.unitName.trim().toLowerCase()];
    if (byName != null) return byName;
    if (id.isNotEmpty) return id;
    if (_unitIdToName.isNotEmpty) {
      throw ValidationException(
        message:
            'Unit "${product.unitName}" is not configured for this shop. Please select or create a valid unit.',
      );
    }
    return 'pcs';
  }

  List<ProductModel> _applyFilterAndSort(
    List<ProductModel> items,
    ProductFilter? filter,
  ) {
    if (filter == null) return items;

    final filtered = items.where((p) {
      if (filter.excludeNonTracking && !p.trackStock) return false;
      if (filter.untrackedOnly && p.trackStock) return false;
      if (filter.query.isNotEmpty) {
        final q = filter.query.toLowerCase();
        final matchesName = p.name.toLowerCase().contains(q);
        final matchesSku = p.sku.toLowerCase().contains(q);
        final matchesBarcode = p.barcode.toLowerCase().contains(q);
        final matchesBrand = p.brand.toLowerCase().contains(q);
        if (!matchesName && !matchesSku && !matchesBarcode && !matchesBrand) {
          return false;
        }
      }

      if (filter.categoryId != null && filter.categoryId!.isNotEmpty) {
        if (p.categoryId != filter.categoryId &&
            p.categoryName.toLowerCase() != filter.categoryId!.toLowerCase()) {
          return false;
        }
      }

      if (filter.brand != null && filter.brand!.isNotEmpty) {
        if (p.brand != filter.brand) return false;
      }

      switch (filter.stockStatus) {
        case StockFilterStatus.all:
          break;
        case StockFilterStatus.inStock:
          if (p.isOutOfStock || p.isLowStock) return false;
          break;
        case StockFilterStatus.lowStock:
          if (!p.isLowStock) return false;
          break;
        case StockFilterStatus.outOfStock:
          if (!p.isOutOfStock) return false;
          break;
      }

      switch (filter.trackingType) {
        case TrackingFilterType.all:
          break;
        case TrackingFilterType.simple:
          if (p.hasVariants || p.batchTracking || p.serialTracking) {
            return false;
          }
          break;
        case TrackingFilterType.variants:
          if (!p.hasVariants) return false;
          break;
        case TrackingFilterType.batch:
          if (!p.batchTracking) return false;
          break;
        case TrackingFilterType.serial:
          if (!p.serialTracking) return false;
          break;
      }

      return true;
    }).toList();

    switch (filter.sortBy) {
      case ProductSortBy.nameAsc:
        filtered.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
        break;
      case ProductSortBy.nameDesc:
        filtered.sort(
          (a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()),
        );
        break;
      case ProductSortBy.stockLowHigh:
        filtered.sort((a, b) => a.effectiveStock.compareTo(b.effectiveStock));
        break;
      case ProductSortBy.stockHighLow:
        filtered.sort((a, b) => b.effectiveStock.compareTo(a.effectiveStock));
        break;
      case ProductSortBy.priceLowHigh:
        filtered.sort((a, b) => a.sellingPrice.compareTo(b.sellingPrice));
        break;
      case ProductSortBy.priceHighLow:
        filtered.sort((a, b) => b.sellingPrice.compareTo(a.sellingPrice));
        break;
      case ProductSortBy.newest:
        filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
    }

    return filtered;
  }
}
