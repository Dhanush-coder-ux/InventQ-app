import 'dart:math';
import 'package:dio/dio.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../../core/utils/excel_import_validator.dart';
import '../../../products/data/models/product_filter.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../../utils/stock_calculator.dart';
import '../mappers/inventory_dto_mapper.dart';
import '../models/inventory_filter_model.dart';
import '../models/stock_adjustment_model.dart';
import '../models/stock_item_model.dart';
import '../models/stock_movement_model.dart';
import 'inventory_repository.dart';

/// Live HTTP implementation of [IInventoryRepository] backed by
/// `inventq-inventory-service` (stock via [IProductRepository]) and
/// `inventq-stockmovement-service` (`/stock-movements/*` ledger & adjustments).
class ApiInventoryRepository implements IInventoryRepository {
  final ApiClient _apiClient;
  final IProductRepository _productRepository;
  final String? Function() _shopIdGetter;

  ApiInventoryRepository({
    required ApiClient apiClient,
    required IProductRepository productRepository,
    required String? Function() shopIdGetter,
  }) : _apiClient = apiClient,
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
          final matches =
              item.name.toLowerCase().contains(q) ||
              item.sku.toLowerCase().contains(q) ||
              item.barcode.toLowerCase().contains(q);
          if (!matches) return false;
        }
        if (filter.category != 'All' &&
            item.category.toLowerCase() != filter.category.toLowerCase()) {
          return false;
        }
        if (filter.stockStatus != null &&
            item.stockStatus != filter.stockStatus &&
            !(filter.stockStatus == StockStatusType.outOfStock &&
                item.stockStatus == StockStatusType.neverStocked)) {
          return false;
        }
        if (filter.location != 'All Locations' &&
            item.storageLocation.toLowerCase() !=
                filter.location.toLowerCase()) {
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
          items.sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
          break;
        case StockSortOption.nameZA:
          items.sort(
            (a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()),
          );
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
    return product == null
        ? null
        : InventoryDtoMapper.stockItemFromProduct(product);
  }

  String _newIdempotencyKey() {
    final rand = Random.secure();
    final suffix = List.generate(
      8,
      (_) => rand.nextInt(36).toRadixString(36),
    ).join();
    return 'mob-${DateTime.now().microsecondsSinceEpoch}-$suffix';
  }

  @override
  Future<List<StockMovementRecord>> getStockMovements({
    MovementFilterModel? filter,
  }) async {
    final shopId = _requireShopId();

    final raw = await _apiClient.get(
      ApiEndpoints.stockMovementsByShop(shopId),
      queryParameters: const <String, dynamic>{'limit': 200, 'offset': 0},
    );

    final productLookup = <String, ({String name, String sku})>{};
    try {
      for (final p in await _productRepository.getProducts()) {
        productLookup[p.id] = (name: p.name, sku: p.sku);
      }
    } catch (_) {
      // Name/SKU enrichment only; the ledger record itself is still returned.
    }

    final records = ApiResponseParser.extractList(raw)
        .expand(
          (doc) => InventoryDtoMapper.stockMovementsFromBackendJson(
            doc,
            productLookup: productLookup,
          ),
        )
        .toList();

    return _applyMovementFilter(records, filter);
  }

  @override
  Future<StockMovementRecord?> getStockMovementById(String id) async {
    final shopId = _requireShopId();
    final baseId = id.split('_').first;
    try {
      final raw = await _apiClient.get(
        ApiEndpoints.stockMovementById(baseId),
        queryParameters: <String, dynamic>{'shop_id': shopId},
      );
      final map = ApiResponseParser.extractMap(raw);
      if (map != null) {
        final expanded = InventoryDtoMapper.stockMovementsFromBackendJson(map);
        if (expanded.isNotEmpty) return expanded.first;
      }
    } on ApiException catch (e) {
      if (e.statusCode != 404) rethrow;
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
  Future<void> submitStockAdjustment(
    StockAdjustmentSubmission adjustment,
  ) async {
    final shopId = _requireShopId();
    if (adjustment.items.isEmpty) {
      throw const ValidationException(
        message: 'Add at least one item before submitting a stock adjustment.',
      );
    }

    for (final item in adjustment.items) {
      final delta =
          (item.type == StockAdjustmentType.increment
                  ? item.quantity
                  : -item.quantity)
              .round();
      if (delta == 0) continue;

      final reasonParts = <String>[
        item.reason.label,
        if ((item.notes ?? '').trim().isNotEmpty) item.notes!.trim(),
      ];
      var reason = reasonParts.join(' - ');
      if (reason.trim().length < 2) reason = 'Stock adjustment';
      if (reason.length > 300) reason = reason.substring(0, 300);

      await _apiClient.post(
        ApiEndpoints.stockMovementsAdjust,
        data: <String, dynamic>{
          'shop_id': shopId,
          'product_id': item.productId,
          if ((item.variantId ?? '').trim().isNotEmpty)
            'variant_id': item.variantId,
          if ((item.batchName ?? '').trim().isNotEmpty)
            'batch_name': item.batchName!.trim(),
          'delta_qty': delta,
          'reason': reason,
        },
        options: Options(headers: {'X-Idempotency-Key': _newIdempotencyKey()}),
      );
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
    // Intentional no-op in live mode: `inventq-purchase-service` and
    // `inventq-order-service` mutate inventory and stock movements server-side.
  }

  List<StockMovementRecord> _applyMovementFilter(
    List<StockMovementRecord> records,
    MovementFilterModel? filter,
  ) {
    if (filter == null) return records;

    return records.where((m) {
      if (filter.searchQuery.isNotEmpty) {
        final q = filter.searchQuery.toLowerCase();
        final matches =
            m.productName.toLowerCase().contains(q) ||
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

  @override
  Future<int> bulkImportInventory(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return 0;
    final shopId = _requireShopId();
    final items = <Map<String, dynamic>>[];
    final rowNumbers = <int>[];

    double parseNum(dynamic raw, [double fallback = 0.0]) {
      if (raw == null) return fallback;
      if (raw is num) return raw.toDouble();
      final cleaned = '$raw'.replaceAll(',', '').trim();
      return double.tryParse(cleaned) ?? fallback;
    }

    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final name = '${row['name'] ?? row['Name'] ?? row['product_name'] ?? ''}'
          .trim();
      final productId = '${row['product_id'] ?? ''}'.trim();
      if (name.isEmpty && productId.isEmpty) continue;

      final category = '${row['category'] ?? row['Category'] ?? 'general'}'
          .trim();
      final brand = '${row['brand'] ?? row['Brand'] ?? ''}'.trim();
      final unit = '${row['unit'] ?? row['Unit'] ?? 'pcs'}'.trim();
      final storage = '${row['storage_location'] ?? row['location'] ?? ''}'
          .trim();
      final mrpRaw = row['mrp'] ?? row['MRP'];
      final rawTracked = row['have_tracking'] ?? row['track_stock'];
      final isTracked = rawTracked == null
          ? true
          : !const {
              'false',
              '0',
              'no',
              'n',
            }.contains('$rawTracked'.trim().toLowerCase());
      final qtyRaw =
          row['qty'] ??
          row['opening_stock'] ??
          row['stock_qty'] ??
          row['stocks'];
      final hasQty = qtyRaw != null && '$qtyRaw'.trim().isNotEmpty;
      final hasLimitedStock =
          !isTracked &&
          hasQty &&
          double.tryParse('$qtyRaw'.replaceAll(',', '').trim()) != null;

      items.add(<String, dynamic>{
        if (productId.isNotEmpty) 'product_id': productId,
        if (name.isNotEmpty) 'name': name,
        if (brand.isNotEmpty) 'brand': brand,
        'category': category.isEmpty ? 'general' : category,
        'unit': unit.isEmpty ? 'pcs' : unit,
        if (mrpRaw != null && '$mrpRaw'.trim().isNotEmpty)
          'mrp': parseNum(mrpRaw),
        'gst_percent': parseNum(
          row['gst_percent'] ?? row['gst'] ?? row['tax_rate'],
        ),
        'have_tracking': isTracked,
        if (!isTracked) ...{
          'not_tracked_type': hasLimitedStock ? 'LIMITED' : 'UNLIMITED',
          if (hasLimitedStock) 'qty': parseNum(qtyRaw),
        } else
          'qty': parseNum(qtyRaw),
        'buy_price': parseNum(row['buy_price'] ?? row['cost_price']),
        'offline_sell_price': parseNum(
          row['offline_sell_price'] ?? row['sell_price'],
        ),
        // Product service requires rop >= 1 (default=1); inventory schema defaults
        // omitted offline_rop to 0, which fails downstream product creation.
        'offline_rop': (() {
          final rop = parseNum(
            row['offline_rop'] ?? row['reorder_point'],
          ).round();
          return rop >= 1 ? rop : 1;
        })(),
        if (storage.isNotEmpty) 'storage_location': storage,
      });
      rowNumbers.add(int.tryParse('${row['_rowIndex'] ?? ''}') ?? (i + 2));
    }

    if (items.isEmpty) return 0;

    try {
      await _apiClient.post(
        ApiEndpoints.automationImport,
        data: <String, dynamic>{
          'service': 'inventory',
          'shop_id': shopId,
          'completed': false,
          'items': items,
          'row_numbers': rowNumbers,
        },
        options: Options(headers: {'X-Idempotency-Key': _newIdempotencyKey()}),
      );
      return items.length;
    } catch (e) {
      if (!ExcelImportValidator.isAutomationUnavailable(e)) rethrow;
      // Fallback to direct inventory bulk-import one item at a time because
      // inventq-inventory-service calls Product Service with a 5.0s httpx timeout
      // and concurrent batches can hit Elasticsearch latency timeouts.
      var importedCount = 0;
      final errors = <Map<String, dynamic>>[];
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        try {
          final res = await _apiClient.post(
            ApiEndpoints.inventoryBulkImport,
            data: <String, dynamic>{
              'shop_id': shopId,
              'completed': false,
              'items': [item],
            },
            options: Options(
              headers: {'X-Idempotency-Key': _newIdempotencyKey()},
            ),
          );
          final map =
              ApiResponseParser.extractMap(res) ?? const <String, dynamic>{};
          final count =
              int.tryParse(
                '${map['imported_count'] ?? map['created_count'] ?? 0}',
              ) ??
              0;
          final rawErrors = map['errors'];
          if (rawErrors is List && rawErrors.isNotEmpty) {
            for (final entry in rawErrors) {
              errors.add(<String, dynamic>{
                'index': i,
                'name': item['name'] ?? '',
                'error': entry is Map
                    ? (entry['error'] ??
                          entry['reason'] ??
                          entry['message'] ??
                          entry['detail'] ??
                          'Unknown error')
                    : '$entry',
              });
            }
          } else {
            importedCount += count > 0 ? count : 1;
          }
        } catch (rowErr) {
          errors.add(<String, dynamic>{
            'index': i,
            'name': item['name'] ?? '',
            'error': ExcelImportValidator.extractErrorMessage(rowErr),
          });
        }
      }
      if (errors.isNotEmpty) {
        throw ValidationException(
          message: ExcelImportValidator.formatDirectBulkErrors(
            succeededCount: importedCount,
            errors: errors,
            rowNumbers: rowNumbers,
          ),
        );
      }
      return importedCount;
    }
  }
}
