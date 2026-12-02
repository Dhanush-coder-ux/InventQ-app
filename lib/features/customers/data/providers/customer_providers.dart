import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/custom_field.dart';
import '../models/customer_ledger_model.dart';
import '../models/customer_model.dart';
import '../repositories/customer_repository.dart';
import '../../../sales/data/models/sale_record_model.dart';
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
  final int creditEnabledCount;
  final int outstandingCount;
  final double totalOutstanding;
  final double totalCreditLimit;

  const CustomerDirectoryStats({
    required this.totalCount,
    required this.creditEnabledCount,
    required this.outstandingCount,
    required this.totalOutstanding,
    required this.totalCreditLimit,
  });
}

final customerDirectoryStatsProvider =
    FutureProvider<CustomerDirectoryStats>((ref) async {
  final repo = ref.watch(customerRepositoryProvider);
  final all = await repo.getCustomers(filter: CustomerFilter.all);
  return CustomerDirectoryStats(
    totalCount: all.length,
    creditEnabledCount: all.where((c) => c.creditInfo.enabled).length,
    outstandingCount: all.where((c) => c.hasOutstanding).length,
    totalOutstanding: all.fold(0.0, (s, c) => s + c.outstanding),
    totalCreditLimit: all.fold(0.0, (s, c) => s + (c.creditInfo.enabled ? c.creditInfo.limit : 0.0)),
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
