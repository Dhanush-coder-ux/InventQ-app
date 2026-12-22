import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../models/custom_field.dart';
import '../models/customer_ledger_model.dart';
import '../models/customer_model.dart';
import '../repositories/customer_repository.dart';
import '../../../sales/data/models/sale_record_model.dart';
import '../../../dashboard/data/providers/list_analytics.dart';
import '../../../settings/data/providers/settings_providers.dart';

final customerListQueryProvider = StateProvider<String>((ref) => '');

final customerListFilterProvider =
    StateProvider<CustomerFilter>((ref) => CustomerFilter.all);

final customerFromDateProvider = StateProvider<DateTime?>((ref) => null);

final customerToDateProvider = StateProvider<DateTime?>((ref) => null);

final customersListProvider = FutureProvider<List<CustomerModel>>((ref) async {
  final repo = ref.watch(customerRepositoryProvider);
  final query = ref.watch(customerListQueryProvider);
  final filter = ref.watch(customerListFilterProvider);
  final fromDate = ref.watch(customerFromDateProvider);
  final toDate = ref.watch(customerToDateProvider);
  return repo.getCustomers(
    query: query,
    filter: filter,
    fromDate: fromDate,
    toDate: toDate,
  );
});

/// Aggregate KPIs computed from all non-walk-in customers.
class CustomerDirectoryStats {
  final int totalCount;
  final int activeCount;
  final int outstandingCount;
  final double? totalOutstanding;

  const CustomerDirectoryStats({
    required this.totalCount,
    this.activeCount = 0,
    required this.outstandingCount,
    required this.totalOutstanding,
  });
}

final customerDirectoryStatsProvider =
    FutureProvider<CustomerDirectoryStats>((ref) async {
  final repo = ref.watch(customerRepositoryProvider);
  final client = ref.watch(apiClientProvider);
  final shopId = ref.watch(activeShopIdProvider);
  final analytics = await loadListAnalytics(ref, 'customer');
  if (analytics != null) {
    double? outstanding;
    try {
      final raw = await client.get(ApiEndpoints.ordersOutstandingSummary, queryParameters: {'shop_id': shopId});
      final summary = ApiResponseParser.extractMap(raw);
      outstanding = (summary?['total_outstanding_amount'] as num?)?.toDouble();
    } on ApiException {
      // The directory counts remain available if the balance request fails.
    }
    return CustomerDirectoryStats(
      totalCount: analyticsMetric(analytics, 'total_customers').toInt(),
      activeCount: analyticsMetric(analytics, 'active_customers').toInt(),
      outstandingCount: analyticsMetric(analytics, 'customers_with_outstanding').toInt(),
      totalOutstanding: outstanding,
    );
  }
  final all = await repo.getCustomers(filter: CustomerFilter.all);
  return CustomerDirectoryStats(
    totalCount: all.length,
    activeCount: all.where((c) => c.isActive).length,
    outstandingCount: all.where((c) => c.hasOutstanding).length,
    totalOutstanding: all.fold<double>(0.0, (s, c) => s + c.outstanding),
  );
});

final customerDetailProvider =
    FutureProvider.family<CustomerModel?, String>((ref, customerId) async {
  final repo = ref.watch(customerRepositoryProvider);
  return repo.getCustomerById(customerId);
});

final customerOrdersProvider =
    FutureProvider.family<List<SaleRecordModel>, String>((ref, customerId) async {
  final repo = ref.watch(customerRepositoryProvider);
  return repo.getCustomerOrders(customerId);
});

final customerLedgerProvider =
    FutureProvider.family<List<CustomerLedgerEntry>, String>((ref, customerId) async {
  final repo = ref.watch(customerRepositoryProvider);
  return repo.getClearingHistory(customerId);
});

final customFieldDefinitionsProvider =
    FutureProvider<List<CustomFieldDefinition>>((ref) async {
  ref.watch(settingsDataVersionProvider);
  final repo = ref.watch(customerRepositoryProvider);
  return repo.getCustomFieldDefinitions();
});
