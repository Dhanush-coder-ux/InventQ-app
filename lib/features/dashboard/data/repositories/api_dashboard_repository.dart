import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_response_parser.dart';
import '../mappers/dashboard_dto_mapper.dart';
import '../models/dashboard_models.dart';
import 'dashboard_repository.dart';

/// Live API implementation of [IDashboardRepository] backed by
/// `Hyperlocal-Analytics-Service` (`/analytics-dashboard/` & `/analytics-dashboard/sync`)
/// plus optional enrichment calls matching `AnalyticDashboard.tsx`.
class ApiDashboardRepository implements IDashboardRepository {
  final ApiClient _apiClient;
  final String? Function()? _userIdGetter;
  final bool Function()? _gstRegisteredGetter;

  const ApiDashboardRepository({
    required ApiClient apiClient,
    String? Function()? userIdGetter,
    bool Function()? gstRegisteredGetter,
  })  : _apiClient = apiClient,
        _userIdGetter = userIdGetter,
        _gstRegisteredGetter = gstRegisteredGetter;

  Future<List<Map<String, dynamic>>> _fetchAllPages(
    String path, {
    Map<String, dynamic> baseQueryParameters = const <String, dynamic>{},
    int limit = 200,
    int maxPages = 25,
  }) async {
    final all = <Map<String, dynamic>>[];
    final seenIds = <String>{};

    for (var page = 1; page <= maxPages; page++) {
      final pageItems = await _safeFetchList(
        path,
        queryParameters: <String, dynamic>{
          ...baseQueryParameters,
          'limit': limit,
          if (page > 1) 'offset': page,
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
    final effectiveGstRegistered = _gstRegisteredGetter?.call() ?? isGstRegistered;
    final range = DashboardDtoMapper.periodDateRangeOrNull(
      period,
      customStart: customStart,
      customEnd: customEnd,
    );
    final queryParams = <String, dynamic>{
      'shop_id': cleanShopId,
      if (range != null) 'start_date': DashboardDtoMapper.formatYmd(range.start),
      if (range != null) 'end_date': DashboardDtoMapper.formatYmd(range.end),
      if (cleanSupplierId != null && cleanSupplierId.isNotEmpty)
        'supplier_id': cleanSupplierId,
    };

    final unifiedFuture = _apiClient.get(
      '${ApiEndpoints.analyticsDashboard}/',
      queryParameters: queryParams,
    );
    final ordersFuture = _fetchAllPages(
      '${ApiEndpoints.orders}/$cleanShopId',
    );
    final purchasesFuture = _fetchAllPages(
      '${ApiEndpoints.purchases}/by/shop/$cleanShopId',
      baseQueryParameters: const <String, dynamic>{
        'exclude_cancel': 'true',
        'exclude_draft': 'true',
      },
    );
    final productsFuture = _fetchAllPages(
      '${ApiEndpoints.inventories}/by/shop/$cleanShopId',
    );
    final suppliersFuture = _fetchAllPages(
      '${ApiEndpoints.suppliers}/by/shop/$cleanShopId',
    );

    final results = await Future.wait<dynamic>([
      unifiedFuture,
      ordersFuture,
      purchasesFuture,
      productsFuture,
      suppliersFuture,
    ]);

    return DashboardDtoMapper.fromUnifiedPayload(
      results[0],
      period: period,
      customStart: customStart,
      customEnd: customEnd,
      supplierId: cleanSupplierId,
      isGstRegistered: effectiveGstRegistered,
      orders: results[1] as List<Map<String, dynamic>>,
      purchases: results[2] as List<Map<String, dynamic>>,
      products: results[3] as List<Map<String, dynamic>>,
      suppliers: results[4] as List<Map<String, dynamic>>,
    );
  }

  @override
  Future<void> syncDashboard({required String shopId}) async {
    final cleanShopId = shopId.trim();
    if (cleanShopId.isEmpty || cleanShopId == 'string') {
      throw StateError('No active shop selected for analytics sync.');
    }
    final userId = _userIdGetter?.call()?.trim();
    await _apiClient.post(
      '${ApiEndpoints.analyticsDashboard}/sync',
      data: const <String, dynamic>{},
      queryParameters: <String, dynamic>{
        'shop_id': cleanShopId,
        if (userId != null && userId.isNotEmpty) 'user_id': userId,
      },
    );
  }
}
