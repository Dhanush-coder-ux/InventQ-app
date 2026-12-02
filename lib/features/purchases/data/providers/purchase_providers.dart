import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../customers/data/models/custom_field.dart';
import '../../../settings/data/providers/settings_providers.dart';
import '../models/purchase_model.dart';
import '../repositories/purchase_repository.dart';

class PurchaseSettingsState {
  final bool directPurchase;
  final bool poGrn;
  final bool isGstRegistered;

  const PurchaseSettingsState({
    this.directPurchase = true,
    this.poGrn = true,
    this.isGstRegistered = true,
  });

  PurchaseSettingsState copyWith({
    bool? directPurchase,
    bool? poGrn,
    bool? isGstRegistered,
  }) {
    return PurchaseSettingsState(
      directPurchase: directPurchase ?? this.directPurchase,
      poGrn: poGrn ?? this.poGrn,
      isGstRegistered: isGstRegistered ?? this.isGstRegistered,
    );
  }
}

final purchaseSettingsProvider =
    StateProvider<PurchaseSettingsState>((ref) {
  final gst = ref.watch(gstConfigProvider).valueOrNull;
  return PurchaseSettingsState(
    isGstRegistered: gst?.isGstRegistered ?? true,
  );
});

final purchaseFilterProvider = StateProvider<PurchaseFilterModel>((ref) {
  return const PurchaseFilterModel();
});

final purchaseListProvider = FutureProvider<List<PurchaseModel>>((ref) async {
  final repo = ref.watch(purchaseRepositoryProvider);
  final filter = ref.watch(purchaseFilterProvider);
  return repo.getPurchases(filter: filter);
});

class PurchaseHistoryStats {
  final int totalCount;
  final int outstandingCount;
  final int returnsCount;
  final double totalOutstandingAmount;

  const PurchaseHistoryStats({
    required this.totalCount,
    required this.outstandingCount,
    required this.returnsCount,
    required this.totalOutstandingAmount,
  });
}

final purchaseHistoryStatsProvider = FutureProvider<PurchaseHistoryStats>((ref) async {
  final repo = ref.watch(purchaseRepositoryProvider);
  final all = await repo.getPurchases();
  final outstanding = all.where((p) => p.effectiveOutstanding > 0.009).toList();
  final withReturns = all.where((p) => p.hasReturns).toList();
  return PurchaseHistoryStats(
    totalCount: all.length,
    outstandingCount: outstanding.length,
    returnsCount: withReturns.length,
    totalOutstandingAmount: outstanding.fold(0.0, (s, p) => s + p.effectiveOutstanding),
  );
});

final poSearchQueryProvider = StateProvider<String>((ref) => '');
final poStatusFilterProvider = StateProvider<PurchaseStatus?>((ref) => null);

final purchaseOrderListProvider = FutureProvider<List<PurchaseModel>>((ref) async {
  final repo = ref.watch(purchaseRepositoryProvider);
  final query = ref.watch(poSearchQueryProvider);
  final status = ref.watch(poStatusFilterProvider);
  return repo.getPurchaseOrders(searchQuery: query, status: status);
});

class GrnStats {
  final int totalOrders;
  final int pendingCount;
  final int partialCount;
  final double totalOrderValue;

  const GrnStats({
    required this.totalOrders,
    required this.pendingCount,
    required this.partialCount,
    required this.totalOrderValue,
  });
}

final grnStatsProvider = FutureProvider<GrnStats>((ref) async {
  final repo = ref.watch(purchaseRepositoryProvider);
  final pos = await repo.getPurchaseOrders();
  return GrnStats(
    totalOrders: pos.length,
    pendingCount: pos.where((p) => p.status == PurchaseStatus.pending).length,
    partialCount: pos.where((p) => p.status == PurchaseStatus.partial).length,
    totalOrderValue: pos.fold(0.0, (s, p) => s + p.grandTotal),
  );
});

final purchaseDetailProvider =
    FutureProvider.family<PurchaseModel?, String>((ref, id) async {
  final repo = ref.watch(purchaseRepositoryProvider);
  return repo.getPurchaseById(id);
});

final purchasesBySupplierProvider =
    FutureProvider.family<List<PurchaseModel>, String>((ref, supplierId) async {
  final repo = ref.watch(purchaseRepositoryProvider);
  return repo.getPurchasesBySupplier(supplierId);
});

final purchaseCustomFieldsProvider =
    FutureProvider<List<CustomFieldDefinition>>((ref) async {
  ref.watch(settingsDataVersionProvider);
  final repo = ref.watch(purchaseRepositoryProvider);
  return repo.getPurchaseCustomFields();
});

final purchaseDraftsProvider = FutureProvider<List<PurchaseLocalDraft>>((ref) async {
  final repo = ref.watch(purchaseRepositoryProvider);
  return repo.getLocalDrafts();
});
