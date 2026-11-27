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
    final ordersFuture = _safeFetchList(
      '${ApiEndpoints.orders}/$cleanShopId',
      queryParameters: const <String, dynamic>{'limit': 100},
    );
    final purchasesFuture = _safeFetchList(
      '${ApiEndpoints.purchases}/by/shop/$cleanShopId',
      queryParameters: const <String, dynamic>{
        'limit': 100,
        'exclude_cancel': 'true',
        'exclude_draft': 'true',
      },
    );
    final productsFuture = _safeFetchList(
      '${ApiEndpoints.inventories}/by/shop/$cleanShopId',
      queryParameters: const <String, dynamic>{'limit': 100},
    );
    final suppliersFuture = _safeFetchList(
      '${ApiEndpoints.suppliers}/by/shop/$cleanShopId',
      queryParameters: const <String, dynamic>{'limit': 100},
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
