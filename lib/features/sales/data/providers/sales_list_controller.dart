import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  return repo.getSalesKpis();
});

final saleDetailProvider = FutureProvider.family<SaleRecordModel?, String>((ref, id) async {
  final repo = ref.watch(salesRepositoryProvider);
  return repo.getSaleById(id);
});
