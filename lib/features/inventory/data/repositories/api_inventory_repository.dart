import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../products/data/models/product_filter.dart';
import '../../../products/data/models/product_model.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../../utils/stock_calculator.dart';
import '../mappers/inventory_dto_mapper.dart';
import '../models/inventory_filter_model.dart';
import '../models/stock_adjustment_model.dart';
import '../models/stock_item_model.dart';
import '../models/stock_movement_model.dart';
import 'inventory_repository.dart';

/// Live HTTP implementation of [IInventoryRepository] wired to
/// `Hyperlocal-Inventory-Service` (via [IProductRepository]) and
/// `Hyperlocal-StockAdjMov-Service` (`/stockmovadj/*` & `/stockmovadj/cart/*`).
class ApiInventoryRepository implements IInventoryRepository {
  final ApiClient _apiClient;
  final IProductRepository _productRepository;
  final String? Function() _shopIdGetter;

  ApiInventoryRepository({
    required ApiClient apiClient,
    required IProductRepository productRepository,
    required String? Function() shopIdGetter,
  })  : _apiClient = apiClient,
        _productRepository = productRepository,
        _shopIdGetter = shopIdGetter;

  String _requireShopId() {
    final id = _shopIdGetter()?.trim() ?? '';
    if (id.isEmpty || id == 'string') {
      throw const ValidationException(
        message: 'Select an active store before accessing inventory.',
      );
    }
    return id;
  }

  @override
  Future<List<StockItemModel>> getStockItems({StockFilterModel? filter}) async {
    final excludeNonTracked = filter?.stockStatus != StockStatusType.notTracked;
    final products = await _productRepository.getProducts(
      filter: ProductFilter(
        activeOnly: true,
        excludeNonTracking: excludeNonTracked,
      ),
    );
    var items = products.map(InventoryDtoMapper.stockItemFromProduct).toList();
    if (excludeNonTracked) {
      items = items.where((item) => item.haveTracking).toList();
    }

    if (filter != null) {
      items = items.where((item) {
        if (filter.searchQuery.isNotEmpty) {
          final q = filter.searchQuery.toLowerCase();
          final matches = item.name.toLowerCase().contains(q) ||
              item.sku.toLowerCase().contains(q) ||
              item.barcode.toLowerCase().contains(q);
          if (!matches) return false;
        }
        if (filter.category != 'All' &&
            item.category.toLowerCase() != filter.category.toLowerCase()) {
          return false;
        }
        if (filter.stockStatus != null && item.stockStatus != filter.stockStatus) {
          return false;
        }
        if (filter.location != 'All Locations' &&
            item.storageLocation.toLowerCase() != filter.location.toLowerCase()) {
          return false;
        }
        if (filter.hasVariantsOnly && !item.hasVariants) return false;
        if (filter.hasBatchesOnly && !item.hasBatches) return false;
        if (filter.hasSerialsOnly && !item.hasSerials) return false;
        return true;
      }).toList();

      switch (filter.sortOption) {
        case StockSortOption.stockHighToLow:
          items.sort((a, b) => b.totalStock.compareTo(a.totalStock));
          break;
        case StockSortOption.stockLowToHigh:
          items.sort((a, b) => a.totalStock.compareTo(b.totalStock));
          break;
        case StockSortOption.nameAZ:
          items.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
          break;
        case StockSortOption.nameZA:
          items.sort((a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
          break;
        case StockSortOption.priceHighToLow:
          items.sort((a, b) => b.sellPrice.compareTo(a.sellPrice));
          break;
        case StockSortOption.priceLowToHigh:
          items.sort((a, b) => a.sellPrice.compareTo(b.sellPrice));
          break;
        case StockSortOption.dateNewest:
          items.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
          break;
      }
    }

    return items;
  }

  @override
  Future<StockItemModel?> getStockItemById(String id) async {
    final product = await _productRepository.getProductById(id);
    return product == null ? null : InventoryDtoMapper.stockItemFromProduct(product);
  }

  String _movementTypeToApi(MovementType type) {
    switch (type) {
      case MovementType.opening:
        return 'OPENING';
      case MovementType.purchase:
        return 'PURCHASE';
      case MovementType.poPurchase:
        return 'PO_PURCHASE';
      case MovementType.purchaseUpdate:
        return 'PURCHASE_UPDATE';
      case MovementType.purchaseCancel:
        return 'PURCHASE_CANCEL';
      case MovementType.sales:
        return 'SALES';
      case MovementType.saleReturn:
        return 'SALE_RETURN';
      case MovementType.transfer:
        return 'TRANSFER';
      case MovementType.stockAdjustment:
        return 'ADJUSTMENT';
      case MovementType.production:
        return 'PRODUCTION';
    }
  }

  String _formatYmd(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$day';
  }

  @override
  Future<List<StockMovementRecord>> getStockMovements({
    MovementFilterModel? filter,
  }) async {
    final shopId = _requireShopId();
    final q = (filter?.searchQuery ?? '').trim();

    final raw = await _apiClient.get(
      '${ApiEndpoints.stockMovAdj}/by/shop/$shopId',
      queryParameters: {
        'limit': '100',
        'offset': '1',
        if (q.isNotEmpty) 'q': q,
        if (filter?.movementType != null)
          'type': _movementTypeToApi(filter!.movementType!),
        if (filter?.fromDate != null)
          'from_date': _formatYmd(filter!.fromDate!),
        if (filter?.toDate != null) 'to_date': _formatYmd(filter!.toDate!),
      },
    );

    final rawDocs = ApiResponseParser.extractList(raw);
    final records = rawDocs
        .expand(InventoryDtoMapper.stockMovementsFromBackendJson)
        .toList();

    return _applyMovementFilter(records, filter);
  }

  @override
  Future<StockMovementRecord?> getStockMovementById(String id) async {
    final shopId = _requireShopId();
    final parts = id.split('_');
    final baseId = parts.first;
    try {
      final raw = await _apiClient.get(
        '${ApiEndpoints.stockMovAdj}/by/id/$shopId/$baseId',
      );
      final map = ApiResponseParser.extractMap(raw);
      if (map != null) {
        final expanded = InventoryDtoMapper.stockMovementsFromBackendJson(map);
        for (final record in expanded) {
          if (record.id == id || record.id == baseId) return record;
        }
        if (expanded.isNotEmpty) return expanded.first;
      }
    } on ApiException catch (e) {
      if (e.statusCode != 404) rethrow;
    }

    final list = await getStockMovements();
    for (final record in list) {
      if (record.id == id || record.id == baseId) return record;
    }
    return null;
  }

  @override
  Future<Map<String, int>> getInventorySummaryMetrics() async {
    final items = await getStockItems();
    var totalTracked = 0;
    var inStock = 0;
    var lowStock = 0;
    var outOfStock = 0;

    for (final item in items) {
      if (!item.haveTracking) continue;
      totalTracked++;
      switch (item.stockStatus) {
        case StockStatusType.inStock:
          inStock++;
          break;
        case StockStatusType.lowStock:
          lowStock++;
          break;
        case StockStatusType.outOfStock:
          outOfStock++;
          break;
        case StockStatusType.neverStocked:
        case StockStatusType.notTracked:
          break;
      }
    }

    return {
      'totalSkus': totalTracked,
      'available': totalTracked,
      'inStock': inStock,
      'lowStock': lowStock,
      'outOfStock': outOfStock,
    };
  }

  @override
  Future<void> submitStockAdjustment(StockAdjustmentSubmission adjustment) async {
    final shopId = _requireShopId();
    if (adjustment.items.isEmpty) {
      throw const ValidationException(
        message: 'Add at least one item before submitting a stock adjustment.',
      );
    }

    // Step 1: Initialize adjustment cart session (GET /stockmovadj/cart/init).
    final initRaw = await _apiClient.get('${ApiEndpoints.stockMovAdjCart}/init');
    final initMap = ApiResponseParser.extractMap(initRaw) ??
        (initRaw is Map ? Map<String, dynamic>.from(initRaw) : const <String, dynamic>{});
    final sessionId = initMap['session_id']?.toString().trim() ?? '';
    if (sessionId.isEmpty) {
      throw const ApiException(
        statusCode: 502,
        title: 'Stock Adjustment Error',
        message: 'Failed to initialize stock adjustment cart session.',
      );
    }

    // Step 2: Reserve each line item, cancelling session cleanly on failure.
    try {
      for (final item in adjustment.items) {
        List<Map<String, dynamic>>? serialInfos;
        if (item.serialNumbers.isNotEmpty) {
          if (item.type == StockAdjustmentType.increment) {
            serialInfos = item.serialNumbers
                .map((sn) => <String, dynamic>{'name': sn})
                .toList();
          } else {
            final product = await _productRepository.getProductById(item.productId);
            serialInfos = item.serialNumbers.map((sn) {
              final scopedMatch = product?.serials
                  .cast<ProductSerialModel?>()
                  .firstWhere(
                    (s) =>
                        s?.serialNumber == sn &&
                        (item.variantId == null || s?.variantId == item.variantId) &&
                        (item.batchId == null || s?.batchId == item.batchId),
                    orElse: () => null,
                  );
              final match = scopedMatch ??
                  product?.serials.cast<ProductSerialModel?>().firstWhere(
                        (s) => s?.serialNumber == sn,
                        orElse: () => null,
                      );
              return <String, dynamic>{
                if (match != null && match.id.isNotEmpty) 'id': match.id,
                'name': sn,
              };
            }).toList();
          }
        }

        await _apiClient.post(
          '${ApiEndpoints.stockMovAdjCart}/reserve',
          data: {
            'session_id': sessionId,
            'shop_id': shopId,
            'product_id': item.productId,
            'variant_id': item.variantId,
            'batch_id': item.batchId,
            'serialno_infos': ?serialInfos,
            'qty': item.quantity,
            'type': item.type == StockAdjustmentType.increment
                ? 'INCREMENT'
                : 'DECREMENT',
          },
        );
      }

      // Step 3: Commit adjustment ledger & inventory reservations.
      final itemReasons = adjustment.items
          .map(
            (i) =>
                '${i.productName}: ${i.reason.label}${(i.notes ?? '').trim().isNotEmpty ? ' (${i.notes!.trim()})' : ''}',
          )
          .join(' | ');
      final notes = adjustment.notes?.trim() ?? '';
      final description = notes.isNotEmpty
          ? '$notes\n\nReasons: $itemReasons'
          : 'Reasons: $itemReasons';

      await _apiClient.post(
        ApiEndpoints.stockMovAdj,
        data: {
          'shop_id': shopId,
          'type': 'ADJUSTMENT',
          'description': description,
          'session_id': sessionId,
          'date': adjustment.date.toIso8601String().split('T').first,
        },
      );
    } catch (_) {
      try {
        await _apiClient.post(
          '${ApiEndpoints.stockMovAdjCart}/cancel',
          data: {'session_id': sessionId},
        );
      } catch (_) {}
      rethrow;
    }
  }

  @override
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
  }) async {
    // Intentional no-op in live mode: Hyperlocal-Purchase-Service and
    // Hyperlocal-Order-Service mutate inventory and StockAdjMov server-side.
  }

  List<StockMovementRecord> _applyMovementFilter(
    List<StockMovementRecord> records,
    MovementFilterModel? filter,
  ) {
    if (filter == null) return records;

    return records.where((m) {
      if (filter.searchQuery.isNotEmpty) {
        final q = filter.searchQuery.toLowerCase();
        final matches = m.productName.toLowerCase().contains(q) ||
            m.sku.toLowerCase().contains(q) ||
            m.reference.toLowerCase().contains(q) ||
            (m.notes ?? '').toLowerCase().contains(q);
        if (!matches) return false;
      }

      if (filter.direction == MovementDirection.inbound && !m.isInbound) {
        return false;
      }
      if (filter.direction == MovementDirection.outbound && !m.isOutbound) {
        return false;
      }
      if (filter.movementType != null && m.type != filter.movementType) {
        return false;
      }
      if (filter.location != 'All Locations') {
        final loc = filter.location.toLowerCase();
        if (m.sourceLocation.toLowerCase() != loc &&
            m.destinationLocation.toLowerCase() != loc) {
          return false;
        }
      }
      if (filter.fromDate != null && m.timestamp.isBefore(filter.fromDate!)) {
        return false;
      }
      if (filter.toDate != null) {
        final end = DateTime(
          filter.toDate!.year,
          filter.toDate!.month,
          filter.toDate!.day,
          23,
          59,
          59,
        );
        if (m.timestamp.isAfter(end)) return false;
      }
      return true;
    }).toList();
  }
}
