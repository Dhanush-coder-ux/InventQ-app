import 'dart:typed_data';
import 'package:dio/dio.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../mappers/product_dto_mapper.dart';
import '../models/product_filter.dart';
import '../models/product_model.dart';
import 'product_repository.dart';

/// Live HTTP implementation of [IProductRepository] wired to
/// `Hyperlocal-Inventory-Service` (`/inventories/*`) and
/// `Hyperlocal-Utility-Service` (`/utilities/shop-categories`, `/utilities/shop-units`).
class ApiProductRepository implements IProductRepository {
  final ApiClient _apiClient;
  final String? Function() _shopIdGetter;

  final Map<String, String> _categoryIdToName = {};
  final Map<String, String> _categoryNameToId = {};
  final Map<String, String> _unitIdToName = {};
  final Map<String, String> _unitNameToId = {};
  List<String>? _cachedBrands;

  ApiProductRepository({
    required ApiClient apiClient,
    required String? Function() shopIdGetter,
  })  : _apiClient = apiClient,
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

  @override
  Future<List<ProductModel>> getProducts({ProductFilter? filter}) async {
    final shopId = _requireShopId();
    await _ensureCatalogMetadataLoaded(shopId);

    final q = (filter?.query ?? '').trim();
    final raw = await _apiClient.get(
      '${ApiEndpoints.inventories}/by/shop/$shopId',
      queryParameters: {
        'limit': '200',
        'offset': '1',
        'include_serialno': 'true',
        if (filter?.activeOnly == true) 'active': 'true',
        if (filter?.excludeNonTracking == true) 'exclude_non_tracking': 'true',
        if (q.isNotEmpty) 'q': q,
      },
    );

    final items = ApiResponseParser.extractList(raw)
        .map(
          (item) => ProductDtoMapper.fromBackendJson(
            item,
            categoryNamesById: _categoryIdToName,
            unitNamesById: _unitIdToName,
          ),
        )
        .toList();

    _cachedBrands = items
        .map((p) => p.brand.trim())
        .where((b) => b.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    return _applyFilterAndSort(items, filter);
  }

  @override
  Future<ProductModel?> getProductById(String id) async {
    final shopId = _requireShopId();
    await _ensureCatalogMetadataLoaded(shopId);
    try {
      final raw = await _apiClient.get(
        '${ApiEndpoints.inventories}/by/id/$shopId/$id',
        queryParameters: {'include_serialno': 'true'},
      );
      final map = ApiResponseParser.extractMap(raw);
      if (map == null) return null;

      final baseModel = ProductDtoMapper.fromBackendJson(
        map,
        categoryNamesById: _categoryIdToName,
        unitNamesById: _unitIdToName,
      );

      // Enrich product detail with movements, purchases & custom field values.
      Future<List<Map<String, dynamic>>> safeGetList(
        String path, {
        Map<String, dynamic>? queryParameters,
      }) async {
        try {
          final res = await _apiClient.get(path, queryParameters: queryParameters);
          return ApiResponseParser.extractList(res);
        } catch (_) {
          return const [];
        }
      }

      final enrichments = await Future.wait<List<Map<String, dynamic>>>([
        safeGetList('${ApiEndpoints.stockMovAdj}/by/product/$shopId/$id'),
        safeGetList(
          '${ApiEndpoints.purchases}/by/product/$shopId/$id',
          queryParameters: {'exclude_cancel': 'true', 'exclude_draft': 'true'},
        ),
        safeGetList('${ApiEndpoints.inventoryCustomFields}/values/$shopId/$id'),
      ]);

      final movements = ProductDtoMapper.stockMovementsFromProductHistory(
        enrichments[0],
        productId: baseModel.id,
        productName: baseModel.name,
      );
      final purchases = ProductDtoMapper.purchaseHistoryFromProductPurchases(
        enrichments[1],
        productId: baseModel.id,
        fallbackCost: baseModel.costPrice,
      );
      final cfValues = <String, String>{};
      for (final row in enrichments[2]) {
        final fid = (row['field_id'] ?? row['fieldId'] ?? '').toString().trim();
        if (fid.isNotEmpty) {
          cfValues[fid] = (row['value'] ?? '').toString();
        }
      }

      return baseModel.copyWith(
        stockMovements: movements,
        purchaseHistory: purchases,
        customFieldValues: cfValues,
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

    final matches = await getProducts(filter: ProductFilter(query: clean));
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
    var list = await _fetchCategoriesRaw(shopId);
    if (list.isEmpty) {
      await _apiClient.post('${ApiEndpoints.shopCategories}/$shopId', data: {});
      list = await _fetchCategoriesRaw(shopId);
    }
    _indexMetadata(list, _categoryIdToName, _categoryNameToId);
    final names = _categoryIdToName.values.toSet().toList()..sort();
    return names;
  }

  @override
  Future<List<String>> getUnits() async {
    final shopId = _requireShopId();
    var list = await _fetchUnitsRaw(shopId);
    if (list.isEmpty) {
      await _apiClient.post('${ApiEndpoints.shopUnits}/$shopId', data: {});
      list = await _fetchUnitsRaw(shopId);
    }
    _indexMetadata(list, _unitIdToName, _unitNameToId);
    final names = _unitIdToName.values.toSet().toList()..sort();
    return names;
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
    final categoryId = _resolveCategoryId(product);
    final unitId = _resolveUnitId(product);

    final payload = ProductDtoMapper.toCreatePayload(
      product,
      shopId: shopId,
      categoryId: categoryId,
      unitId: unitId,
    );

    final raw = await _apiClient.post(ApiEndpoints.inventories, data: payload);
    final map = ApiResponseParser.extractMap(raw);
    if (map == null) {
      return product.copyWith(categoryId: categoryId, unitId: unitId);
    }
    return ProductDtoMapper.fromBackendJson(
      map,
      categoryNamesById: _categoryIdToName,
      unitNamesById: _unitIdToName,
    );
  }

  @override
  Future<ProductModel> updateProduct(ProductModel product) async {
    final shopId = _requireShopId();
    await _ensureCatalogMetadataLoaded(shopId);
    final categoryId = _resolveCategoryId(product);
    final unitId = _resolveUnitId(product);

    final payload = ProductDtoMapper.toUpdatePayload(
      product,
      shopId: shopId,
      categoryId: categoryId,
      unitId: unitId,
    );

    final raw = await _apiClient.put(ApiEndpoints.inventories, data: payload);
    final map = ApiResponseParser.extractMap(raw);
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
    );
  }

  @override
  Future<bool> deleteProduct(String id) async {
    final shopId = _requireShopId();
    await _apiClient.delete('${ApiEndpoints.inventories}/$shopId/$id');
    return true;
  }

  @override
  Future<void> bulkDeleteProducts(List<String> ids) async {
    final clean = ids.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (clean.isEmpty) return;
    final shopId = _requireShopId();
    await _apiClient.post(
      '${ApiEndpoints.inventories}/$shopId/bulk-delete',
      data: {'ids': clean},
    );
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
    final shopId = _requireShopId();
    final fmt = format.toLowerCase() == 'csv' ? 'csv' : 'xlsx';
    final body = <String, dynamic>{
      'shop_id': shopId,
      'format': fmt,
      'scope': scope,
      if (filter != null && filter.query.isNotEmpty) 'q': filter.query,
      if (filter?.categoryId != null && filter!.categoryId!.isNotEmpty)
        'category_id': filter.categoryId,
      if (filter?.brand != null && filter!.brand!.isNotEmpty)
        'brand': filter.brand,
      if (scope == 'visible' && visibleProducts != null)
        'product_ids': visibleProducts.map((p) => p.id).toList(),
      if (scope == 'custom') ...{
        'start': startIndex,
        'end': endIndex,
      },
    };
    return _apiClient.downloadBytes(
      '${ApiEndpoints.inventoryExport}/download',
      data: body,
    );
  }

  @override
  Future<List<Map<String, dynamic>>> getProductNames() async {
    final shopId = _requireShopId();
    final raw = await _apiClient.get('${ApiEndpoints.inventories}/names/$shopId');
    return ApiResponseParser.extractList(raw);
  }

  @override
  Future<int> bulkImportProducts(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return 0;
    final shopId = _requireShopId();
    await _ensureCatalogMetadataLoaded(shopId);

    final payloads = <Map<String, dynamic>>[];
    for (final row in rows) {
      final name = '${row['name'] ?? row['Name'] ?? row['product_name'] ?? ''}'
          .trim();
      if (name.isEmpty) continue;
      final catInput =
          '${row['category'] ?? row['Category'] ?? row['category_name'] ?? ''}'
              .trim();
      final unitInput =
          '${row['unit'] ?? row['Unit'] ?? row['unit_name'] ?? 'Pieces'}'
              .trim();
      final catId = _categoryNameToId[catInput.toLowerCase()] ??
          (catInput.isNotEmpty ? catInput : (_categoryIdToName.keys.firstOrNull ?? ''));
      final unitId = _unitNameToId[unitInput.toLowerCase()] ??
          (_unitIdToName.keys.firstOrNull ?? '');

      final sellPrice = double.tryParse(
            '${row['sell_price'] ?? row['selling_price'] ?? row['Selling Price'] ?? 0}',
          ) ??
          0.0;
      final buyPrice = double.tryParse(
            '${row['buy_price'] ?? row['cost_price'] ?? row['Cost Price'] ?? 0}',
          ) ??
          0.0;
      final gst = double.tryParse(
            '${row['gst'] ?? row['gst_rate'] ?? row['GST %'] ?? 18}'
                .replaceAll('%', ''),
          ) ??
          18.0;
      final openingStock = double.tryParse(
            '${row['opening_stock'] ?? row['stock'] ?? row['Stock'] ?? 0}',
          ) ??
          0.0;

      final parsedMrp = double.tryParse('${row['mrp'] ?? row['MRP'] ?? ''}');
      final effectiveMrp = (parsedMrp == null || parsedMrp <= 0)
          ? (sellPrice > 0 ? sellPrice : null)
          : (sellPrice > parsedMrp ? sellPrice : parsedMrp);

      payloads.add({
        'shop_id': shopId,
        'name': name,
        'description': '${row['description'] ?? row['Description'] ?? name}'.trim(),
        'brand': '${row['brand'] ?? row['Brand'] ?? ''}'.trim(),
        'category_id': catId,
        if (catInput.isNotEmpty) 'category_name': catInput,
        'unit_id': unitId,
        if (unitInput.isNotEmpty) 'unit_name': unitInput,
        'sku': '${row['sku'] ?? row['SKU'] ?? ''}'.trim(),
        'barcode': '${row['barcode'] ?? row['Barcode'] ?? ''}'.trim(),
        'hsn_code': '${row['hsn'] ?? row['hsn_code'] ?? row['HSN'] ?? ''}'.trim(),
        'mrp': ?effectiveMrp,
        'sell_price': sellPrice,
        'buy_price': buyPrice,
        'gst': '${gst.toStringAsFixed(gst == gst.roundToDouble() ? 0 : 1)}%',
        'have_tracking': true,
        'stocks': openingStock,
        'opening_stock': openingStock,
        'is_active': openingStock > 0,
        'type_infos': const <String, dynamic>{
          'has_variant': false,
          'has_batch': false,
          'has_serialno': false,
        },
        'reorder_point':
            double.tryParse('${row['reorder_point'] ?? row['Reorder Point'] ?? 5}') ??
                5.0,
      });
    }

    if (payloads.isEmpty) {
      throw const ValidationException(
        message: 'No valid product rows found to import.',
      );
    }

    const chunkSize = 100;
    for (var i = 0; i < payloads.length; i += chunkSize) {
      final end = (i + chunkSize) > payloads.length ? payloads.length : i + chunkSize;
      final chunk = payloads.sublist(i, end);
      await _apiClient.post(
        '${ApiEndpoints.inventories}/bulk-import',
        data: chunk,
      );
    }
    return payloads.length;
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
    final shopId = _requireShopId();
    final raw = await _apiClient.post(
      '${ApiEndpoints.inventories}/check-name',
      data: {'shop_id': shopId, 'name': name.trim()},
    );
    final map = ApiResponseParser.extractMap(raw);
    if (map == null) return true;
    final available = map['available'] ?? map['is_available'];
    if (available is bool) return available;
    final exists = map['exists'] ?? map['is_duplicate'];
    if (exists is bool) return !exists;
    return true;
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
    final formData = FormData.fromMap({
      'shop_id': shopId,
      'product_id': productId,
      'files': files,
    });
    final raw = await _apiClient.postMultipart(
      '${ApiEndpoints.inventories}/upload/images',
      formData: formData,
    );
    final map = ApiResponseParser.extractMap(raw);
    if (map != null) {
      final urls = map['urls'] ?? map['images'] ?? map['image_url'];
      if (urls is List) {
        return urls
            .map((e) => e?.toString().trim() ?? '')
            .where((s) => s.isNotEmpty)
            .toList();
      }
      final single = (map['image_url'] ?? map['url'] ?? '').toString().trim();
      if (single.isNotEmpty && single != 'true') return [single];
    }
    final refreshed = await getProductById(productId);
    return refreshed?.imageUrls ?? const [];
  }

  @override
  Future<void> deleteProductImages(String productId, List<String> urls) async {
    final shopId = _requireShopId();
    final cleanUrls = urls.where((u) => u.trim().isNotEmpty).toList();
    if (cleanUrls.isEmpty) return;
    await _apiClient.delete(
      '${ApiEndpoints.inventories}/upload/images',
      data: {
        'shop_id': shopId,
        'product_id': productId,
        'urls': cleanUrls,
      },
    );
  }

  @override
  Future<Map<String, String>> getProductCustomFieldValues(
    String productId,
  ) async {
    final shopId = _requireShopId();
    try {
      final raw = await _apiClient.get(
        '${ApiEndpoints.inventoryCustomFields}/values/$shopId/$productId',
      );
      final out = <String, String>{};
      for (final row in ApiResponseParser.extractList(raw)) {
        final fid = (row['field_id'] ?? row['fieldId'] ?? '').toString().trim();
        if (fid.isNotEmpty) {
          out[fid] = (row['value'] ?? '').toString();
        }
      }
      return out;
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
    final list = values.entries
        .map((e) => {'field_id': e.key, 'value': e.value})
        .toList();
    await _apiClient.post(
      '${ApiEndpoints.inventoryCustomFields}/values/bulk',
      data: {
        'shop_id': shopId,
        'product_id': productId,
        'value_infos': list,
        'values': list,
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
    if (_unitIdToName.isEmpty) {
      try {
        final units = await _fetchUnitsRaw(shopId);
        _indexMetadata(units, _unitIdToName, _unitNameToId);
      } catch (_) {}
    }
  }

  Future<List<Map<String, dynamic>>> _fetchCategoriesRaw(String shopId) async {
    final raw = await _apiClient.get(
      ApiEndpoints.shopCategories,
      queryParameters: {'shop_id': shopId, 'limit': '100'},
    );
    return ApiResponseParser.extractList(raw);
  }

  Future<List<Map<String, dynamic>>> _fetchUnitsRaw(String shopId) async {
    final raw = await _apiClient.get(
      ApiEndpoints.shopUnits,
      queryParameters: {'shop_id': shopId, 'limit': '100'},
    );
    return ApiResponseParser.extractList(raw);
  }

  void _indexMetadata(
    List<Map<String, dynamic>> rawList,
    Map<String, String> idToName,
    Map<String, String> nameToId,
  ) {
    idToName.clear();
    nameToId.clear();
    for (final row in rawList) {
      final id = (row['id'] ?? row['_id'] ?? '').toString().trim();
      final name = (row['name'] ?? row['short_name'] ?? '').toString().trim();
      if (id.isNotEmpty && name.isNotEmpty) {
        idToName[id] = name;
        nameToId[name.toLowerCase()] = id;
      }
    }
  }

  String _resolveCategoryId(ProductModel product) {
    if (_categoryIdToName.containsKey(product.categoryId)) {
      return product.categoryId;
    }
    final byName = _categoryNameToId[product.categoryName.trim().toLowerCase()];
    if (byName != null) return byName;
    if (!product.categoryId.startsWith('cat-') && product.categoryId.trim().isNotEmpty) {
      return product.categoryId;
    }
    if (_categoryIdToName.isNotEmpty) {
      throw ValidationException(
        message:
            'Category "${product.categoryName}" is not configured for this shop. Please select or create a valid category.',
      );
    }
    return product.categoryId;
  }

  String _resolveUnitId(ProductModel product) {
    if (_unitIdToName.containsKey(product.unitId)) {
      return product.unitId;
    }
    final byName = _unitNameToId[product.unitName.trim().toLowerCase()];
    if (byName != null) return byName;
    if (!product.unitId.startsWith('unit-') && product.unitId.trim().isNotEmpty) {
      return product.unitId;
    }
    if (_unitIdToName.isNotEmpty) {
      throw ValidationException(
        message:
            'Unit "${product.unitName}" is not configured for this shop. Please select or create a valid unit.',
      );
    }
    return product.unitId;
  }

  List<ProductModel> _applyFilterAndSort(
    List<ProductModel> items,
    ProductFilter? filter,
  ) {
    if (filter == null) return items;

    final filtered = items.where((p) {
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
          if (p.hasVariants || p.batchTracking || p.serialTracking) return false;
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
        filtered.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        break;
      case ProductSortBy.nameDesc:
        filtered.sort((a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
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
