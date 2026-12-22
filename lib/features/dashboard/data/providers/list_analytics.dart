import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/api_config.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';

Future<Map<String, dynamic>?> loadListAnalytics(
  Ref ref,
  String service, {
  DateTime? fromDate,
  DateTime? toDate,
  bool includeGst = true,
}) async {
  if (ref.watch(appDataModeProvider) == DataSourceMode.mock) return null;
  final shopId = ref.watch(activeShopIdProvider);
  if (shopId == null || shopId.trim().isEmpty) {
    throw StateError('Select an active shop to load analytics.');
  }
  String date(DateTime value) => value.toIso8601String().split('T').first;
  final raw = await ref.watch(apiClientProvider).get(
    ApiEndpoints.analyticsService(service),
    queryParameters: {
      'shop_id': shopId,
      'start_date': fromDate == null ? '1970-01-01' : date(fromDate),
      'end_date': date(toDate ?? DateTime.now()),
      'include_gst': includeGst,
    },
  );
  final response = ApiResponseParser.extractMap(raw);
  final metrics = ApiResponseParser.extractMap(response?['kpi']);
  if (response?['shop_id'] != shopId || metrics == null || metrics.isEmpty) {
    throw StateError('Analytics did not return $service metrics for this shop.');
  }
  return metrics;
}

num analyticsMetric(Map<String, dynamic> metrics, String key) {
  final value = metrics[key];
  if (value is num) return value;
  throw StateError('Analytics did not return a number for $key.');
}
