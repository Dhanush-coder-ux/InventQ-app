import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../models/inventory_filter_model.dart';
import '../models/stock_adjustment_model.dart';
import '../models/stock_item_model.dart';
import '../models/stock_movement_model.dart';
import 'api_inventory_repository.dart';
import 'mock_inventory_repository.dart';

abstract class IInventoryRepository {
  Future<List<StockItemModel>> getStockItems({StockFilterModel? filter});
  Future<StockItemModel?> getStockItemById(String id);
  Future<List<StockMovementRecord>> getStockMovements({MovementFilterModel? filter});
  Future<StockMovementRecord?> getStockMovementById(String id);
  Future<Map<String, int>> getInventorySummaryMetrics();
  Future<void> submitStockAdjustment(StockAdjustmentSubmission adjustment);
  Future<int> bulkImportInventory(List<Map<String, dynamic>> rows);

  /// Updates stock levels and logs a StockMovementRecord for purchase,
  /// GRN receipt, edit delta, return, or cancellation workflows.
  Future<void> recordPurchaseStockMovement({
    required String productId,
    required String productName,
    String? variantId,
    String? variantName,
    String? batchId,
    String? batchNumber,
    DateTime? mfgDate,
    DateTime? expDate,
    List<String> serialNumbers = const [],
    required double signedQuantity,
    required String referenceNo,
    required MovementType movementType,
    String destinationLocation = 'Main Warehouse',
    String sourceLocation = 'Supplier',
    String? notes,
    double? costPrice,
    double? sellPrice,
    double? mrp,
  });
}

final inventoryRepositoryProvider = Provider<IInventoryRepository>((ref) {
  final mode = ref.watch(appDataModeProvider);
  if (mode == DataSourceMode.mock) {
    return MockInventoryRepository();
  }
  return ApiInventoryRepository(
    apiClient: ref.watch(apiClientProvider),
    productRepository: ref.watch(productRepositoryProvider),
    shopIdGetter: () => ref.read(activeShopIdProvider),
  );
});
