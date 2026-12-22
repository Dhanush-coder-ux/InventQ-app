import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../dashboard/data/providers/list_analytics.dart';
import '../../../customers/data/models/custom_field.dart';
import '../../../settings/data/providers/settings_providers.dart';
import '../models/supplier_ledger_model.dart';
import '../models/supplier_model.dart';
import '../repositories/supplier_repository.dart';

final supplierFilterProvider = StateProvider<SupplierFilterModel>((ref) {
  return const SupplierFilterModel();
});

final suppliersListProvider = FutureProvider<List<SupplierModel>>((ref) async {
  final repo = ref.watch(supplierRepositoryProvider);
  final filter = ref.watch(supplierFilterProvider);
  return repo.getSuppliers(filter: filter);
});

class SupplierDirectoryStats {
  final int totalCount;
  final int outstandingCount;

  const SupplierDirectoryStats({
    required this.totalCount,
    required this.outstandingCount,
  });
}

final supplierDirectoryStatsProvider = FutureProvider<SupplierDirectoryStats>((ref) async {
  final repo = ref.watch(supplierRepositoryProvider);
  final analytics = await loadListAnalytics(ref, 'supplier');
  if (analytics != null) {
    return SupplierDirectoryStats(
      totalCount: analyticsMetric(analytics, 'total_suppliers').toInt(),
      outstandingCount: analyticsMetric(analytics, 'suppliers_with_outstanding').toInt(),
    );
  }
  final all = await repo.getSuppliers();
  return SupplierDirectoryStats(
    totalCount: all.length,
    outstandingCount: all.where((s) => s.hasOutstanding).length,
  );
});

final supplierDetailProvider =
    FutureProvider.family<SupplierModel?, String>((ref, supplierId) async {
  final repo = ref.watch(supplierRepositoryProvider);
  return repo.getSupplierById(supplierId);
});

final supplierLedgerProvider =
    FutureProvider.family<List<SupplierLedgerEntry>, String>((ref, supplierId) async {
  final repo = ref.watch(supplierRepositoryProvider);
  return repo.getSupplierLedger(supplierId);
});

final supplierCustomFieldDefinitionsProvider =
    FutureProvider<List<CustomFieldDefinition>>((ref) async {
  ref.watch(settingsDataVersionProvider);
  final repo = ref.watch(supplierRepositoryProvider);
  return repo.getCustomFieldDefinitions();
});
