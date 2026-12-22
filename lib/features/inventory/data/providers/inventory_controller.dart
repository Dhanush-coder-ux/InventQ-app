import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../dashboard/data/providers/list_analytics.dart';
import '../../../products/presentation/controllers/product_controller.dart';
import '../models/stock_item_model.dart';
import '../models/stock_movement_model.dart';
import '../models/stock_adjustment_model.dart';
import '../models/inventory_filter_model.dart';
import '../repositories/inventory_repository.dart';
import '../../utils/stock_calculator.dart';

/// Filter provider for the Live Stock catalog
final stockFilterProvider = StateProvider<StockFilterModel>((ref) {
  return const StockFilterModel();
});

/// Filter provider for Stock Movements
final movementFilterProvider = StateProvider<MovementFilterModel>((ref) {
  return const MovementFilterModel();
});

/// Summary KPIs provider (Available, Low Stock, Out of Stock)
final inventorySummaryProvider = FutureProvider.autoDispose<Map<String, int>>((ref) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final analytics = await loadListAnalytics(ref, 'inventory');
  if (analytics != null) {
    return {
      'totalSkus': analyticsMetric(analytics, 'total_items').toInt(),
      'available': (analyticsMetric(analytics, 'total_items') - analyticsMetric(analytics, 'out_of_stock_items')).toInt(),
      'lowStock': analyticsMetric(analytics, 'low_stock_items').toInt(),
      'outOfStock': analyticsMetric(analytics, 'out_of_stock_items').toInt(),
    };
  }
  final totals = await repo.getInventorySummaryMetrics();
  return {...totals, 'available': (totals['totalSkus'] ?? 0) - (totals['outOfStock'] ?? 0)};
});

final stockMovementSummaryProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final filter = ref.watch(movementFilterProvider);
  final repo = ref.watch(inventoryRepositoryProvider);
  final metrics = await loadListAnalytics(ref, 'stock_movement', fromDate: filter.fromDate, toDate: filter.toDate);
  if (metrics != null) return metrics;
  final records = await repo.getStockMovements();
  return {
    'total_movements': records.length,
    'total_stock_in_count': records.where((record) => record.isInbound).length,
    'total_stock_out_count': records.where((record) => record.isOutbound).length,
  };
});

/// Live stock list provider watching filters
final stockListProvider = FutureProvider.autoDispose<List<StockItemModel>>((ref) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final filter = ref.watch(stockFilterProvider);
  if (filter.stockStatus == StockStatusType.inStock) {
    final stocked = await repo.getStockItems(filter: filter.copyWith(clearStatus: true));
    return stocked.where((item) => item.totalStock > 0).toList();
  }
  return repo.getStockItems(filter: filter);
});

/// Stock movements provider watching movement filters
final stockMovementsProvider = FutureProvider.autoDispose<List<StockMovementRecord>>((ref) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  final filter = ref.watch(movementFilterProvider);
  return repo.getStockMovements(filter: filter);
});

/// Single stock item detail provider
final stockItemDetailProvider = FutureProvider.family<StockItemModel?, String>((ref, id) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  return repo.getStockItemById(id);
});

/// Single stock movement detail provider
final stockMovementDetailProvider = FutureProvider.family<StockMovementRecord?, String>((ref, id) async {
  final repo = ref.watch(inventoryRepositoryProvider);
  return repo.getStockMovementById(id);
});

/// Controller for executing stock adjustments
class StockAdjustmentNotifier extends StateNotifier<AsyncValue<void>> {
  final Ref ref;

  StockAdjustmentNotifier(this.ref) : super(const AsyncValue.data(null));

  Future<bool> submitAdjustment(StockAdjustmentSubmission submission) async {
    state = const AsyncValue.loading();
    try {
      final repo = ref.read(inventoryRepositoryProvider);
      await repo.submitStockAdjustment(submission);

      // Invalidate relevant inventory and product providers to update UI immediately
      ref.invalidate(stockListProvider);
      ref.invalidate(stockMovementsProvider);
      ref.invalidate(inventorySummaryProvider);
      ref.invalidate(productsListProvider);
      for (final item in submission.items) {
        ref.invalidate(productDetailProvider(item.productId));
        ref.invalidate(stockItemDetailProvider(item.productId));
      }

      state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }
}

final stockAdjustmentControllerProvider =
    StateNotifierProvider<StockAdjustmentNotifier, AsyncValue<void>>((ref) {
  return StockAdjustmentNotifier(ref);
});
