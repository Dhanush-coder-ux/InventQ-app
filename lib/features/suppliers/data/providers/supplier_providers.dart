import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  final double totalPayablesDue;

  const SupplierDirectoryStats({
    required this.totalCount,
    required this.outstandingCount,
    required this.totalPayablesDue,
  });
}

final supplierDirectoryStatsProvider = FutureProvider<SupplierDirectoryStats>((ref) async {
  final repo = ref.watch(supplierRepositoryProvider);
  final all = await repo.getSuppliers();
  return SupplierDirectoryStats(
    totalCount: all.length,
    outstandingCount: all.where((s) => s.hasOutstanding).length,
    totalPayablesDue: all.fold<double>(0.0, (sum, s) => sum + s.outstanding),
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
