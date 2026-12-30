import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../mappers/dashboard_dto_mapper.dart';
import '../models/dashboard_models.dart';
import 'dashboard_repository.dart';

/// Loads live dashboard data through the shared Gateway client.
class ApiDashboardRepository implements IDashboardRepository {
  final ApiClient _apiClient;
  final bool Function()? _gstRegisteredGetter;

  const ApiDashboardRepository({
    required ApiClient apiClient,
    bool Function()? gstRegisteredGetter,
  }) : _apiClient = apiClient,
       _gstRegisteredGetter = gstRegisteredGetter;

  Future<List<Map<String, dynamic>>> _fetchAllPages(
    String path, {
    Map<String, dynamic> baseQueryParameters = const <String, dynamic>{},
    int limit = 200,
    int maxPages = 25,
  }) async {
    final all = <Map<String, dynamic>>[];
    final seenIds = <String>{};

    for (var page = 0; page < maxPages; page++) {
      final pageItems = await _safeFetchList(
        path,
        queryParameters: <String, dynamic>{
          ...baseQueryParameters,
          'limit': limit,
          'offset': page * limit,
        },
      );
      if (pageItems.isEmpty) break;

      var added = 0;
      var hadId = false;
      for (final item in pageItems) {
        final rawId =
            item['id'] ??
            item['_id'] ??
            item['order_id'] ??
            item['purchase_id'] ??
            item['product_id'] ??
            item['supplier_id'];
        final id = rawId?.toString().trim();
        if (id != null && id.isNotEmpty) {
          hadId = true;
          if (!seenIds.add(id)) continue;
        }
        all.add(item);
        added++;
      }

      if (hadId && added == 0) break;
      if (pageItems.length < limit) break;
    }

    return all;
  }

  Future<List<Map<String, dynamic>>> _safeFetchList(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final response = await _apiClient.get(
        path,
        queryParameters: queryParameters,
      );
      return ApiResponseParser.extractList(response);
    } catch (_) {
      return const <Map<String, dynamic>>[];
    }
  }

  Future<dynamic> _fetchKpis(Map<String, dynamic> queryParameters) async {
    try {
      return await _apiClient.get(
        ApiEndpoints.analyticsKpiCards,
        queryParameters: queryParameters,
      );
    } on ApiException {
      return null;
    }
  }

  @override
  Future<DashboardData> getDashboardData({
    required String shopId,
    required DashboardPeriod period,
    DateTime? customStart,
    DateTime? customEnd,
    String? supplierId,
    bool isGstRegistered = true,
  }) async {
    final cleanShopId = shopId.trim();
    if (cleanShopId.isEmpty || cleanShopId == 'string') {
      throw StateError('No active shop selected for analytics dashboard.');
    }

    final cleanSupplierId = supplierId?.trim();
    final effectiveGstRegistered =
        _gstRegisteredGetter?.call() ?? isGstRegistered;
    final now = DateTime.now();
    final range = DashboardDtoMapper.periodDateRangeOrNull(
      period,
      customStart: customStart,
      customEnd: customEnd,
      now: now,
    );
    final queryParams = <String, dynamic>{
      'shop_id': cleanShopId,
      'start_date': range == null
          ? '1970-01-01'
          : DashboardDtoMapper.formatYmd(range.start),
      'end_date': DashboardDtoMapper.formatYmd(range?.end ?? now),
      'include_gst': false,
      if (cleanSupplierId != null && cleanSupplierId.isNotEmpty)
        'supplier_id': cleanSupplierId,
    };

    final unifiedFuture = _apiClient.get(
      ApiEndpoints.analyticsDashboard,
      queryParameters: queryParams,
    );
    final kpisFuture = _fetchKpis(queryParams);
    final ordersFuture = _fetchAllPages(ApiEndpoints.ordersByShop(cleanShopId));
    final purchasesFuture = _fetchAllPages(
      ApiEndpoints.purchasesByShop(cleanShopId),
    );
    final productsFuture = _fetchAllPages(
      ApiEndpoints.productsByShop(cleanShopId),
    );
    final suppliersFuture = _fetchAllPages(
      ApiEndpoints.suppliersByShop(cleanShopId),
    );
    final inventoryFuture = _fetchAllPages(
      ApiEndpoints.inventoryByShop(cleanShopId),
    );

    final results = await Future.wait<dynamic>([
      unifiedFuture,
      ordersFuture,
      purchasesFuture,
      productsFuture,
      suppliersFuture,
      kpisFuture,
      inventoryFuture,
    ]);

    return DashboardDtoMapper.fromUnifiedPayload(
      results[0],
      serviceKpis: results[5],
      period: period,
      customStart: customStart,
      customEnd: customEnd,
      supplierId: cleanSupplierId,
      isGstRegistered: effectiveGstRegistered,
      orders: results[1] as List<Map<String, dynamic>>,
      purchases: results[2] as List<Map<String, dynamic>>,
      products: results[3] as List<Map<String, dynamic>>,
      suppliers: results[4] as List<Map<String, dynamic>>,
      stock: results[6] as List<Map<String, dynamic>>,
      now: now,
    );
  }

  @override
  Future<void> syncDashboard({required String shopId}) async {
    final cleanShopId = shopId.trim();
    if (cleanShopId.isEmpty || cleanShopId == 'string') {
      throw const ApiException(
        statusCode: 400,
        title: 'Invalid shop',
        message: 'Active shop_id is required to sync analytics.',
      );
    }
    try {
      await _apiClient.post(
        ApiEndpoints.automationAnalyticsSync,
        queryParameters: <String, dynamic>{'shop_id': cleanShopId},
        data: const <String, dynamic>{},
      );
    } on ApiException catch (e) {
      // If Automation Service is unreachable from the gateway (e.g. 502/503/504
      // "All connection attempts failed"), fall back to the direct Analytics
      // Service sync endpoint.
      if (e.statusCode == 502 || e.statusCode == 503 || e.statusCode == 504) {
        await _apiClient.post(
          ApiEndpoints.analyticsSync,
          queryParameters: <String, dynamic>{'shop_id': cleanShopId},
          data: const <String, dynamic>{},
        );
        return;
      }
      rethrow;
    }
  }
}
