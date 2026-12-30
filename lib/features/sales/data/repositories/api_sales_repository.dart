import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../billing/data/models/customer_model.dart';
import '../../../billing/data/models/payment_split_model.dart';
import '../../../customers/data/adapters/customer_adapter.dart';
import '../../../customers/data/mappers/customer_dto_mapper.dart';
import '../../../products/data/mappers/product_dto_mapper.dart';
import '../mappers/order_dto_mapper.dart';
import '../models/return_request_model.dart';
import '../models/sale_record_model.dart';
import '../models/sales_filter_model.dart';
import 'sales_repository.dart';

/// Live API implementation of [ISalesRepository] backed by
/// InventQ Order Service (`/orders/*`).
class ApiSalesRepository implements ISalesRepository {
  final ApiClient _apiClient;
  final String? Function() _shopIdGetter;

  const ApiSalesRepository({
    required ApiClient apiClient,
    required String? Function() shopIdGetter,
  }) : _apiClient = apiClient,
       _shopIdGetter = shopIdGetter;

  String _requireShopId() {
    final shopId = _shopIdGetter()?.trim() ?? '';
    if (shopId.isEmpty || shopId == 'string') {
      throw StateError('No active shop selected for sales operation.');
    }
    return shopId;
  }

  Future<CustomerModel?> _loadCustomer(String shopId, String id) async {
    if (_shopIdGetter() != shopId) return null;
    try {
      final raw = await _apiClient.get(
        ApiEndpoints.customerById(id),
        queryParameters: {'shop_id': shopId},
      );
      final map = ApiResponseParser.extractMap(raw);
      if (map == null || map.isEmpty || _shopIdGetter() != shopId) return null;
      final customer = CustomerAdapter.toBillingModel(
        CustomerDtoMapper.fromBackendJson(map),
      );
      return customer.id == id && !customer.isWalkIn ? customer : null;
    } on ApiException {
      // A linked customer still exists on the sale if contact details cannot load.
      return null;
    }
  }

  Future<List<SaleReturnRecordModel>?> _loadReturnHistory(
    String shopId,
    String id,
  ) async {
    if (_shopIdGetter() != shopId) return null;
    try {
      final raw = await _apiClient.get(
        ApiEndpoints.orderReturnsExchanges(id),
        queryParameters: {'shop_id': shopId},
      );
      final records = ApiResponseParser.extractList(raw);
      if (_shopIdGetter() != shopId || records.isEmpty) return null;
      return records.map(OrderDtoMapper.returnFromBackendJson).toList();
    } on ApiException {
      // Older records can still show badges based on status and item quantities.
      return null;
    }
  }

  @override
  Future<List<SaleRecordModel>> getSales({
    SalesFilterModel? filters,
    int limit = 200,
    bool includeHistory = true,
  }) async {
    final shopId = _requireShopId();
    final safeLimit = limit.clamp(1, 200);
    final q = filters?.searchQuery.trim() ?? '';
    final origin = filters?.origin?.toUpperCase();
    final returnFilter = filters?.isReturnFilter ?? false;
    final pageSize = returnFilter ? 200 : safeLimit;
    final channel = origin == 'OFFLINE_SALES_RETURN' ? 'OFFLINE' : origin;
    final orders = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (var offset = 0; orders.length < safeLimit; offset += pageSize) {
      if (_shopIdGetter() != shopId) return const [];
      final page = ApiResponseParser.extractList(
        await _apiClient.get(
          ApiEndpoints.ordersByShop(shopId),
          queryParameters: {
            'limit': pageSize,
            'offset': offset,
            if (channel == 'OFFLINE' || channel == 'ONLINE') 'channel': channel,
          },
        ),
      );
      final fresh = page
          .where((row) => seen.add((row['id'] ?? row['order_id']).toString()))
          .toList();
      orders.addAll(
        returnFilter
            ? fresh.where(
                (row) => OrderDtoMapper.fromBackendJson(row).hasReturnActivity,
              )
            : fresh,
      );
      if (!returnFilter || page.length < pageSize || fresh.isEmpty) break;
    }
    final ids = orders
        .map(OrderDtoMapper.customerIdNeedingLookup)
        .whereType<String>()
        .toSet()
        .toList();
    final customers = <String, CustomerModel>{};
    const batchSize = 8;
    for (var offset = 0; offset < ids.length; offset += batchSize) {
      await Future.wait(
        ids.skip(offset).take(batchSize).map((id) async {
          final customer = await _loadCustomer(shopId, id);
          if (customer != null) customers[id] = customer;
        }),
      );
    }
    final mapped = <SaleRecordModel>[];
    for (var offset = 0; offset < orders.length; offset += batchSize) {
      mapped.addAll(
        await Future.wait(
          orders.skip(offset).take(batchSize).map((order) async {
            final customer =
                customers[OrderDtoMapper.customerIdNeedingLookup(order)];
            final sale = OrderDtoMapper.fromBackendJson(
              order,
              fallbackCustomer: customer,
            );
            if (!includeHistory ||
                !(sale.hasReturn || sale.hasExchange) ||
                sale.id.isEmpty) {
              return sale;
            }
            final history = await _loadReturnHistory(shopId, sale.id);
            return history == null
                ? sale
                : OrderDtoMapper.fromBackendJson(
                    order,
                    fallbackCustomer: customer,
                    returnHistory: history,
                  );
          }),
        ),
      );
    }
    Iterable<SaleRecordModel> result = mapped.where((s) {
      if (s.origin.toUpperCase() != 'ONLINE') return true;
      if (returnFilter ||
          (filters?.status != null && filters!.status!.isNotEmpty)) {
        return true;
      }
      return const {
        'DELIVERED',
        'COMPLETED',
        'RETURNED',
        'PARTIALLY_RETURNED',
        'EXCHANGED',
        'RETURN_REQUESTED',
        'EXCHANGE_REQUESTED',
      }.contains(s.statusKey);
    });

    if (filters != null) {
      if (q.isNotEmpty) {
        final lower = q.toLowerCase();
        result = result.where(
          (s) =>
              s.uiId.toLowerCase().contains(lower) ||
              (s.customer?.name.toLowerCase().contains(lower) ?? false) ||
              (s.customer?.phone.contains(lower) ?? false) ||
              s.items.any(
                (i) =>
                    i.name.toLowerCase().contains(lower) ||
                    i.barcode.contains(lower),
              ),
        );
      }
      result = result.where(filters.matchesTransaction);
      if (filters.paymentMethod != null && filters.paymentMethod!.isNotEmpty) {
        final pm = filters.paymentMethod!.toUpperCase();
        result = result.where(
          (s) => s.paymentInfos.keys.any((k) => k.toUpperCase() == pm),
        );
      }
      if (filters.status != null && filters.status!.isNotEmpty) {
        final st = filters.status!.toLowerCase();
        result = result.where((s) => s.status.toLowerCase() == st);
      }
      if (filters.fromDate != null) {
        final start = DateTime(
          filters.fromDate!.year,
          filters.fromDate!.month,
          filters.fromDate!.day,
        );
        result = result.where((s) => !s.date.isBefore(start));
      }
      if (filters.toDate != null) {
        final end = DateTime(
          filters.toDate!.year,
          filters.toDate!.month,
          filters.toDate!.day,
          23,
          59,
          59,
        );
        result = result.where((s) => !s.date.isAfter(end));
      }
    }

    final indexed = result.toList().asMap().entries.toList()
      ..sort((a, b) {
        final cmp = b.value.date.compareTo(a.value.date);
        return cmp != 0 ? cmp : a.key.compareTo(b.key);
      });
    return indexed.take(safeLimit).map((e) => e.value).toList();
  }

  @override
  Future<SaleRecordModel?> getSaleById(String id) async {
    final shopId = _requireShopId();
    dynamic raw;
    try {
      raw = await _apiClient.get(
        ApiEndpoints.orderById(id),
        queryParameters: {'shop_id': shopId},
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
    final map = ApiResponseParser.extractMap(raw);
    if (map == null || map.isEmpty) return null;
    final customerId = OrderDtoMapper.customerIdNeedingLookup(map);
    final customer = customerId == null
        ? null
        : await _loadCustomer(shopId, customerId);
    final missingProductIds = <String>{};
    var sale = OrderDtoMapper.fromBackendJson(
      map,
      fallbackCustomer: customer,
      fallbackItemUnit: (productId, _, _) {
        if (productId.isNotEmpty) missingProductIds.add(productId);
        return null;
      },
      fallbackItemName: (productId) {
        if (productId.isEmpty) return null;
        missingProductIds.add(productId);
        return 'Item ($productId)';
      },
    );
    if (missingProductIds.isNotEmpty && _shopIdGetter() == shopId) {
      final catalog = <String, ({String name, String unit})>{};
      await Future.wait(
        missingProductIds.map((id) async {
          try {
            final raw = await _apiClient.get(
              ApiEndpoints.productById(id),
              queryParameters: {'shop_id': shopId},
            );
            final product = ApiResponseParser.extractMap(raw);
            if (product != null && product.isNotEmpty) {
              final mapped = ProductDtoMapper.fromBackendJson(product);
              catalog[id] = (
                name: product['name']?.toString().trim() ?? '',
                unit: mapped.unitName,
              );
            }
          } on ApiException {
            // Reprints can still open when a product is unavailable.
          }
        }),
      );
      if (_shopIdGetter() == shopId && catalog.isNotEmpty) {
        sale = OrderDtoMapper.fromBackendJson(
          map,
          fallbackCustomer: customer,
          fallbackItemUnit: (productId, _, _) => catalog[productId]?.unit,
          fallbackItemName: (productId) {
            if (productId.isEmpty) return null;
            final name = catalog[productId]?.name ?? '';
            return name.isEmpty
                ? 'Item ($productId)'
                : '$name (current catalog)';
          },
        );
      }
    }
    if (!(sale.hasReturn || sale.hasExchange)) return sale;
    final history = await _loadReturnHistory(shopId, id);
    return history == null ? sale : sale.copyWith(returns: history);
  }

  @override
  Future<Map<String, dynamic>> getSalesKpis() async {
    final sales = await getSales(includeHistory: false);
    final completedSales = sales
        .where(
          (s) => const {
            'COMPLETED',
            'CONFIRMED',
            'DELIVERED',
          }.contains(s.statusKey),
        )
        .toList();
    final totalRevenue = completedSales.fold<double>(
      0.0,
      (sum, s) => sum + s.calculationInfos.payable,
    );
    final offlineCount = completedSales
        .where((s) => s.origin.toUpperCase() == 'OFFLINE')
        .length;
    final onlineCount = completedSales
        .where((s) => s.origin.toUpperCase() == 'ONLINE')
        .length;
    final totalDiscounts = completedSales.fold<double>(
      0.0,
      (sum, s) => sum + s.calculationInfos.totalDiscountGiven,
    );
    final aov = completedSales.isNotEmpty
        ? totalRevenue / completedSales.length
        : 0.0;

    return {
      'total_revenue': totalRevenue,
      'offline_orders': offlineCount,
      'online_orders': onlineCount,
      'average_order_value': aov,
      'total_discount_given': totalDiscounts,
      'total_orders': completedSales.length,
    };
  }

  static double _roundQty4(double value) {
    final rounded = (value * 10000).roundToDouble() / 10000.0;
    return rounded < 0.0001 ? 0.0001 : rounded;
  }

  @override
  Future<SaleRecordModel> processReturn(ReturnRequestModel request) async {
    final shopId = _requireShopId();
    final nonZero = request.items.where((i) => i.returnQty > 0).toList();
    if (nonZero.isEmpty) {
      throw ArgumentError('Select at least one item to return.');
    }
    final sale = await getSaleById(request.orderId);
    if (sale == null) {
      throw StateError('Order not found for return: ${request.orderId}');
    }
    if (request.mode == ReturnMode.refund
        ? !sale.canRefund
        : !sale.canExchange) {
      throw StateError(
        'This sale is no longer eligible for this return or exchange.',
      );
    }

    if (request.mode == ReturnMode.refund) {
      final items = nonZero.map((retItem) {
        return {
          'order_item_id': retItem.itemId,
          'return_qty': _roundQty4(retItem.returnQty),
          'serial_numbers': retItem.selectedSerials,
        };
      }).toList();
      final splits = request.settlementPayments
          .where((p) => p.amount > 0)
          .map((p) => {'payment_method': p.mode.apiKey, 'amount': p.amount})
          .toList();
      await _apiClient.post(
        ApiEndpoints.orderReturn(sale.id),
        queryParameters: {'shop_id': shopId},
        data: {
          'items': items,
          'payment_splits': splits.isEmpty ? null : splits,
          if (request.notes.trim().isNotEmpty) 'note': request.notes.trim(),
        },
      );
    } else {
      if (request.replacementItems.isEmpty) {
        throw ArgumentError(
          'Replacement items cannot be empty for an exchange.',
        );
      }
      final exchangeItems = nonZero.map((i) {
        return {
          'order_item_id': i.itemId,
          'return_qty': _roundQty4(i.returnQty),
          'serial_numbers': i.selectedSerials,
        };
      }).toList();

      final replacementItems = request.replacementItems.map((rep) {
        if (rep.qty <= 0 || !rep.qty.isFinite) {
          throw ArgumentError(
            'Enter a positive replacement quantity for ${rep.name}.',
          );
        }
        if (rep.isSerialTracked &&
            rep.serialNumbers.where((s) => s.trim().isNotEmpty).length !=
                rep.qty.round()) {
          throw ArgumentError(
            'Replacement item ${rep.name} requires ${rep.qty.round()} serial(s).',
          );
        }
        return <String, dynamic>{
          'product_id': rep.inventoryId,
          if (rep.variantId != null && rep.variantId!.isNotEmpty)
            'variant_id': rep.variantId,
          if (rep.batchNumber != null && rep.batchNumber!.isNotEmpty)
            'batch_name': rep.batchNumber,
          'qty': _roundQty4(rep.qty),
          'unit': rep.unit,
          'unit_factor': rep.unitFactor,
          'serial_numbers': rep.serialNumbers,
        };
      }).toList();

      final payments = request.settlementPayments
          .where((p) => p.amount > 0)
          .map((p) => {'payment_method': p.mode.apiKey, 'amount': p.amount})
          .toList();

      await _apiClient.post(
        ApiEndpoints.orderExchange(sale.id),
        queryParameters: {'shop_id': shopId},
        data: {
          'return_items': exchangeItems,
          'exchange_items': replacementItems,
          'payment_splits': payments.isEmpty ? null : payments,
          if (request.notes.trim().isNotEmpty) 'note': request.notes.trim(),
        },
      );
    }

    final refreshed = await getSaleById(sale.id);
    return refreshed ?? sale;
  }
}
