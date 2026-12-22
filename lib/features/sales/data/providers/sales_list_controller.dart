import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../dashboard/data/providers/list_analytics.dart';
import '../../../settings/data/providers/settings_providers.dart';
import '../models/sale_record_model.dart';
import '../models/sales_filter_model.dart';
import '../repositories/sales_repository.dart';

final salesFilterProvider = StateProvider<SalesFilterModel>((ref) {
  return const SalesFilterModel();
});

final salesListProvider = FutureProvider<List<SaleRecordModel>>((ref) async {
  final repo = ref.watch(salesRepositoryProvider);
  final filters = ref.watch(salesFilterProvider);
  return repo.getSales(filters: filters);
});

final salesKpisProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final repo = ref.watch(salesRepositoryProvider);
  final filter = ref.watch(salesFilterProvider);
  final gst = ref.watch(gstConfigProvider).valueOrNull;
  final analytics = await loadListAnalytics(
    ref,
    'order',
    fromDate: filter.fromDate,
    toDate: filter.toDate,
    includeGst: gst?.isGstRegistered ?? true,
  );
  if (analytics != null) {
    final revenue = analyticsMetric(analytics, 'total_revenue');
    return {
      'total_revenue': revenue,
      'total_orders': analyticsMetric(analytics, 'total_orders'),
      'offline_orders': analyticsMetric(analytics, 'offline_orders'),
      'online_orders': analyticsMetric(analytics, 'online_orders'),
      'order_returns': analyticsMetric(analytics, 'order_returns'),
      'order_exchanges': analyticsMetric(analytics, 'order_exchanges'),
    };
  }
  return repo.getSalesKpis();
});

final saleDetailProvider = FutureProvider.family<SaleRecordModel?, String>((
  ref,
  id,
) async {
  final repo = ref.watch(salesRepositoryProvider);
  return repo.getSaleById(id);
});
