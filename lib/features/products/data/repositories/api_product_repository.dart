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
      return ProductDtoMapper.fromBackendJson(
        map,
        categoryNamesById: _categoryIdToName,
        unitNamesById: _unitIdToName,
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
    if (_categoryIdToName.isNotEmpty) return _categoryIdToName.keys.first;
    return product.categoryId;
  }

  String _resolveUnitId(ProductModel product) {
    if (_unitIdToName.containsKey(product.unitId)) {
      return product.unitId;
    }
    final byName = _unitNameToId[product.unitName.trim().toLowerCase()];
    if (byName != null) return byName;
    if (_unitIdToName.isNotEmpty) return _unitIdToName.keys.first;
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
