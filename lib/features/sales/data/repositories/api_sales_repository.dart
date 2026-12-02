import 'dart:math' as math;
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../billing/data/models/payment_split_model.dart';
import '../mappers/order_dto_mapper.dart';
import '../models/return_request_model.dart';
import '../models/sale_record_model.dart';
import '../models/sales_filter_model.dart';
import 'sales_repository.dart';

/// Live API implementation of [ISalesRepository] backed by
/// `Hyperlocal-Order-Service` (`/orders/*`, `/returns`, `/exchanges`).
class ApiSalesRepository implements ISalesRepository {
  final ApiClient _apiClient;
  final String? Function() _shopIdGetter;

  const ApiSalesRepository({
    required ApiClient apiClient,
    required String? Function() shopIdGetter,
  })  : _apiClient = apiClient,
        _shopIdGetter = shopIdGetter;

  String _requireShopId() {
    final shopId = _shopIdGetter()?.trim() ?? '';
    if (shopId.isEmpty || shopId == 'string') {
      throw StateError('No active shop selected for sales operation.');
    }
    return shopId;
  }

  @override
  Future<List<SaleRecordModel>> getSales({
    SalesFilterModel? filters,
    int limit = 200,
  }) async {
    final shopId = _requireShopId();
    final q = filters?.searchQuery.trim() ?? '';
    final params = <String, dynamic>{
      'limit': limit,
      'offset': 1,
      'online_delivered_only': true,
      if (q.isNotEmpty) 'q': q,
      if (filters?.origin != null && filters!.origin!.isNotEmpty)
        'origin': filters.origin!.toUpperCase(),
      if (filters?.paymentMethod != null && filters!.paymentMethod!.isNotEmpty)
        'payment_method': filters.paymentMethod!.toUpperCase(),
      if (filters?.status != null && filters!.status!.isNotEmpty)
        'status': filters.status!.toUpperCase() == 'CANCELLED'
            ? 'CANCELED'
            : filters.status!.toUpperCase(),
      if (filters?.fromDate != null)
        'from_date': filters!.fromDate!.toIso8601String().split('T').first,
      if (filters?.toDate != null)
        'to_date': filters!.toDate!.toIso8601String().split('T').first,
    };

    final raw = await _apiClient.get(
      '${ApiEndpoints.orders}/$shopId',
      queryParameters: params,
    );

    Iterable<SaleRecordModel> result = ApiResponseParser.extractList(raw)
        .map((e) => OrderDtoMapper.fromBackendJson(e))
        .where((s) {
          if (s.origin.toUpperCase() != 'ONLINE') return true;
          if (filters?.status != null && filters!.status!.isNotEmpty) return true;
          final st = s.status.toUpperCase();
          return st == 'DELIVERED' || st == 'COMPLETED' || st == 'RETURNED';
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
      if (filters.origin != null && filters.origin!.isNotEmpty) {
        final orig = filters.origin!.toUpperCase();
        result = result.where((s) => s.origin.toUpperCase() == orig);
      }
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

    final list = result.toList()..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  @override
  Future<SaleRecordModel?> getSaleById(String id) async {
    final shopId = _requireShopId();
    dynamic raw;
    try {
      raw = await _apiClient.get('${ApiEndpoints.orders}/$shopId/$id');
    } on ApiException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
    final map = ApiResponseParser.extractMap(raw);
    if (map == null || map.isEmpty) return null;
    return OrderDtoMapper.fromBackendJson(map);
  }

  @override
  Future<Map<String, dynamic>> getSalesKpis() async {
    final sales = await getSales();
    final completedSales = sales
        .where(
          (s) =>
              s.status.toLowerCase() == 'completed' ||
              s.status.toLowerCase() == 'delivered',
        )
        .toList();
    final totalRevenue = completedSales.fold<double>(
      0.0,
      (sum, s) => sum + s.calculationInfos.payable,
    );
    final offlineCount =
        completedSales.where((s) => s.origin.toUpperCase() == 'OFFLINE').length;
    final onlineCount =
        completedSales.where((s) => s.origin.toUpperCase() == 'ONLINE').length;
    final totalDiscounts = completedSales.fold<double>(
      0.0,
      (sum, s) => sum + s.calculationInfos.totalDiscountGiven,
    );
    final aov =
        completedSales.isNotEmpty ? totalRevenue / completedSales.length : 0.0;

    return {
      'total_revenue': totalRevenue,
      'offline_orders': offlineCount,
      'online_orders': onlineCount,
      'average_order_value': aov,
      'total_discount_given': totalDiscounts,
      'total_orders': completedSales.length,
    };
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

    if (request.mode == ReturnMode.refund) {
      final remainingPayments = <String, double>{};
      for (final p in request.settlementPayments) {
        if (p.amount > 0) {
          remainingPayments[p.mode.apiKey] =
              (remainingPayments[p.mode.apiKey] ?? 0.0) + p.amount;
        }
      }
      final fallbackMode = sale.paymentInfos.isNotEmpty
          ? sale.paymentInfos.keys.first.toUpperCase()
          : 'CASH';

      for (final retItem in nonZero) {
        final orig = sale.items.cast<SaleItemModel?>().firstWhere(
              (i) =>
                  i != null &&
                  (i.id == retItem.itemId || i.productId == retItem.productId),
              orElse: () => null,
            );
        final itemAmt = orig != null && orig.quantity > 0
            ? (orig.finalInclusive / orig.quantity) * retItem.returnQty
            : 0.0;

        final itemPayments = <String, double>{};
        var needed = itemAmt;
        for (final entry in remainingPayments.entries.toList()) {
          if (needed <= 0.001) break;
          if (entry.value > 0) {
            final alloc = math.min(entry.value, needed);
            itemPayments[entry.key] = (alloc * 100).round() / 100.0;
            remainingPayments[entry.key] = entry.value - alloc;
            needed -= alloc;
          }
        }
        if (needed > 0.001) {
          itemPayments[fallbackMode] =
              ((itemPayments[fallbackMode] ?? 0.0) + needed);
        }
        if (itemPayments.isEmpty) {
          itemPayments[fallbackMode] = 0.0;
        }

        final serialInfos = _buildValidatedSerialInfos(
          serialNumbers: retItem.selectedSerials,
          primaryIds: retItem.selectedSerialIds,
          fallbackIds: orig?.serialIds ?? const {},
          contextLabel: 'return item ${orig?.name ?? retItem.productId}',
        );

        await _apiClient.post(
          ApiEndpoints.returns,
          data: {
            'order_id': sale.id,
            'shop_id': shopId,
            'payment_infos': itemPayments,
            'items': [
              {
                'order_item_id': retItem.itemId,
                'quantity': retItem.returnQty,
                'unit': retItem.unit,
                'reason': request.notes.trim().isNotEmpty
                    ? request.notes.trim()
                    : retItem.reason.displayName,
                if (serialInfos.isNotEmpty) 'serialno_infos': serialInfos,
              },
            ],
          },
        );
      }
    } else {
      if (request.replacementItems.isEmpty) {
        throw ArgumentError(
          'Replacement items cannot be empty for an exchange.',
        );
      }
      final exchangeItems = nonZero.map((i) {
        final orig = sale.items.cast<SaleItemModel?>().firstWhere(
              (s) => s != null && (s.id == i.itemId || s.productId == i.productId),
              orElse: () => null,
            );
        final serialInfos = _buildValidatedSerialInfos(
          serialNumbers: i.selectedSerials,
          primaryIds: i.selectedSerialIds,
          fallbackIds: orig?.serialIds ?? const {},
          contextLabel: 'exchange return item ${orig?.name ?? i.productId}',
        );
        return {
          'order_item_id': i.itemId,
          'quantity': i.returnQty,
          'unit': i.unit,
          'reason': request.notes.trim().isNotEmpty
              ? request.notes.trim()
              : i.reason.displayName,
          'serialno_infos': serialInfos,
        };
      }).toList();

      final replacementItems = request.replacementItems.map((rep) {
        if (rep.isSerialTracked &&
            rep.serialNumbers.where((s) => s.trim().isNotEmpty).length !=
                rep.qty.round()) {
          throw ArgumentError(
            'Replacement item ${rep.name} requires ${rep.qty.round()} serial(s).',
          );
        }
        final serialInfos = _buildValidatedSerialInfos(
          serialNumbers: rep.serialNumbers,
          primaryIds: rep.serialIds,
          contextLabel: 'replacement item ${rep.name}',
        );
        return <String, dynamic>{
          'product_id': rep.inventoryId,
          if (rep.variantId != null && rep.variantId!.isNotEmpty)
            'variant_id': rep.variantId,
          if (rep.batchId != null && rep.batchId!.isNotEmpty)
            'batch_id': rep.batchId,
          'quantity': rep.qty,
          'unit': rep.unit,
          'serialno_infos': serialInfos,
        };
      }).toList();

      final payments = request.settlementPayments
          .where((p) => p.amount > 0)
          .map((p) => {'method': p.mode.apiKey, 'amount': p.amount})
          .toList();

      final custId = (sale.customer != null && !sale.customer!.isWalkIn)
          ? sale.customer!.id
          : null;

      await _apiClient.post(
        ApiEndpoints.exchanges,
        data: {
          'shop_id': shopId,
          'original_order_id': sale.id,
          'customer_id': ?custId,
          'reason': request.notes.trim().isNotEmpty
              ? request.notes.trim()
              : nonZero.first.reason.displayName,
          'payments': payments,
          'exchange_items': exchangeItems,
          'replacement_items': replacementItems,
        },
      );
    }

    final refreshed = await getSaleById(sale.id);
    return refreshed ?? sale;
  }

  List<Map<String, dynamic>> _buildValidatedSerialInfos({
    required List<String> serialNumbers,
    required Map<String, String> primaryIds,
    Map<String, String> fallbackIds = const {},
    required String contextLabel,
  }) {
    final result = <Map<String, dynamic>>[];
    for (final raw in serialNumbers) {
      final sn = raw.trim();
      if (sn.isEmpty) continue;
      final realId = (primaryIds[sn] ?? fallbackIds[sn] ?? '').trim();
      if (realId.isEmpty || realId.startsWith('ser-')) {
        throw ArgumentError(
          'Missing valid backend serial ID for serial "$sn" on $contextLabel.',
        );
      }
      result.add({'id': realId, 'name': sn});
    }
    return result;
  }
}
