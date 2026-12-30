import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../inventory/data/models/stock_item_model.dart';
import '../../../inventory/data/repositories/inventory_repository.dart';
import '../../utils/order_serial_helper.dart';
import '../mappers/online_order_dto_mapper.dart';
import '../models/order_filter_model.dart';
import '../models/order_model.dart';
import '../models/order_serial_assignment.dart';
import '../models/return_request_model.dart';
import 'order_repository.dart';

/// Live API implementation of [IOrderRepository] backed by
/// InventQ Order Service (`/orders/*`).
class ApiOrderRepository implements IOrderRepository {
  final ApiClient _apiClient;
  final IInventoryRepository _inventoryRepository;
  final String? Function() _shopIdGetter;

  const ApiOrderRepository({
    required ApiClient apiClient,
    required IInventoryRepository inventoryRepository,
    required String? Function() shopIdGetter,
  }) : _apiClient = apiClient,
       _inventoryRepository = inventoryRepository,
       _shopIdGetter = shopIdGetter;

  String _requireShopId() {
    final shopId = _shopIdGetter()?.trim() ?? '';
    if (shopId.isEmpty || shopId == 'string') {
      throw StateError('No active shop selected for order operation.');
    }
    return shopId;
  }

  bool _matchesDateRange(DateTime dt, DateTime? from, DateTime? to) {
    if (from != null) {
      final start = DateTime(from.year, from.month, from.day);
      if (dt.isBefore(start)) return false;
    }
    if (to != null) {
      final end = DateTime(to.year, to.month, to.day, 23, 59, 59);
      if (dt.isAfter(end)) return false;
    }
    return true;
  }

  @override
  Future<List<OrderModel>> getOrders({OrderFilterModel? filter}) async {
    final shopId = _requireShopId();
    if (filter?.tab == OrderPipelineTab.returnRequests) {
      return const [];
    }
    final q = filter?.searchQuery.trim() ?? '';

    final raw = await _apiClient.get(
      ApiEndpoints.ordersByShop(shopId),
      queryParameters: {'limit': 200, 'offset': 0, 'channel': 'ONLINE'},
    );

    Iterable<OrderModel> result = ApiResponseParser.extractList(raw)
        .map((e) => OnlineOrderDtoMapper.orderFromBackendJson(e))
        .where((o) => o.isOnline);

    if (filter != null) {
      switch (filter.tab) {
        case OrderPipelineTab.all:
        case OrderPipelineTab.returnRequests:
          break;
        case OrderPipelineTab.pending:
          result = result.where((o) => o.status == OrderStatus.pending);
          break;
        case OrderPipelineTab.accepted:
          result = result.where((o) => o.status == OrderStatus.accepted);
          break;
        case OrderPipelineTab.outForDelivery:
          result = result.where((o) => o.status == OrderStatus.outForDelivery);
          break;
        case OrderPipelineTab.delivered:
          result = result.where((o) => o.status.isDeliveredOrCompleted);
          break;
        case OrderPipelineTab.canceled:
          result = result.where((o) => o.status == OrderStatus.canceled);
          break;
      }

      if (filter.hasDateFilter) {
        result = result.where(
          (o) => _matchesDateRange(o.createdAt, filter.fromDate, filter.toDate),
        );
      }

      if (q.isNotEmpty) {
        final lower = q.toLowerCase();
        result = result.where(
          (o) =>
              o.uiId.toLowerCase().contains(lower) ||
              o.id.toLowerCase().contains(lower) ||
              o.customerName.toLowerCase().contains(lower) ||
              o.customerPhone.contains(lower) ||
              o.items.any((it) => it.name.toLowerCase().contains(lower)),
        );
      }
    }

    final list = result.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<Map<String, int>> getOrderStatusCounts({
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    final orders = await getOrders(
      filter: OrderFilterModel(fromDate: fromDate, toDate: toDate),
    );
    final returns = await getReturnRequests(
      filter: ReturnRequestFilterModel(
        statusFilter: 'PENDING',
        fromDate: fromDate,
        toDate: toDate,
      ),
    );

    return {
      'ALL': orders.length,
      'PENDING': orders.where((o) => o.status == OrderStatus.pending).length,
      'ACCEPTED': orders.where((o) => o.status == OrderStatus.accepted).length,
      'OUT_FOR_DELIVERY': orders
          .where((o) => o.status == OrderStatus.outForDelivery)
          .length,
      'DELIVERED': orders.where((o) => o.status.isDeliveredOrCompleted).length,
      'CANCELED': orders.where((o) => o.status == OrderStatus.canceled).length,
      'RETURN_REQUESTS': returns.length,
    };
  }

  @override
  Future<OrderModel?> getOrderById(String id) async {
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

    return OnlineOrderDtoMapper.orderFromBackendJson(map);
  }

  @override
  Future<List<SerialAssignmentItemInput>> getRequiredSerialAssignments(
    String orderId,
  ) async {
    final order = await getOrderById(orderId);
    if (order == null || order.status != OrderStatus.pending) {
      return const [];
    }

    final allStock = await _inventoryRepository.getStockItems();
    final stockMap = <String, StockItemModel>{
      for (final s in allStock) s.id: s,
    };

    return OrderSerialHelper.buildSerialAssignmentItems(order.items, stockMap);
  }

  @override
  Future<OrderModel> updateOrderStatus({
    required String orderId,
    required OrderStatus newStatus,
    List<SerialAssignmentPayload>? serialAssignments,
    String? updatedBy,
  }) async {
    final shopId = _requireShopId();
    final current = await getOrderById(orderId);
    final reissueDeliveryCode =
        current?.status == OrderStatus.outForDelivery &&
        newStatus == OrderStatus.outForDelivery;
    if (current != null &&
        !reissueDeliveryCode &&
        !current.status.canTransitionTo(newStatus)) {
      throw StateError(
        'Invalid status transition from ${current.status.displayLabel} to ${newStatus.displayLabel}.',
      );
    }

    if (newStatus == OrderStatus.accepted &&
        serialAssignments != null &&
        serialAssignments.isNotEmpty) {
      throw UnsupportedError(
        'Serial assignment is not supported by the Order Service status contract.',
      );
    }
    final raw = await _apiClient.patch(
      ApiEndpoints.orderStatus(orderId),
      queryParameters: {'shop_id': shopId},
      data: {
        'status': newStatus == OrderStatus.canceled
            ? 'CANCELLED'
            : newStatus.apiValue,
        if (updatedBy?.trim().isNotEmpty == true)
          'note': 'Updated by ${updatedBy!.trim()}',
      },
    );
    final map = ApiResponseParser.extractMap(raw);
    final refreshed = map == null
        ? await getOrderById(orderId)
        : OnlineOrderDtoMapper.orderFromBackendJson(map);
    if (refreshed != null) return refreshed;
    if (current != null) {
      return current.copyWith(status: newStatus, updatedAt: DateTime.now());
    }
    throw StateError('Order not found after update: $orderId');
  }

  @override
  Future<OrderModel> verifyDeliveryOtp({
    required String orderId,
    required String code,
  }) async {
    final clean = code.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(clean)) {
      throw ArgumentError('Please enter a valid 6-digit delivery OTP code.');
    }
    final shopId = _requireShopId();

    final raw = await _apiClient.patch(
      ApiEndpoints.orderStatus(orderId),
      queryParameters: {'shop_id': shopId},
      data: {'status': 'DELIVERED', 'delivery_otp': clean},
    );
    final map = ApiResponseParser.extractMap(raw);
    final refreshed = map == null
        ? await getOrderById(orderId)
        : OnlineOrderDtoMapper.orderFromBackendJson(map);
    if (refreshed != null) return refreshed;
    throw StateError('Order not found after delivery verification: $orderId');
  }

  @override
  Future<OrderModel> verifyDeliveryFromLink({
    required String shopId,
    required String orderId,
    required String code,
  }) async {
    final cleanShop = shopId.trim();
    final cleanOrder = orderId.trim();
    if (cleanShop.isEmpty || cleanOrder.isEmpty) {
      throw ArgumentError('Shop ID and Order ID are required.');
    }
    if (_requireShopId() != cleanShop) {
      throw StateError('Switch to the shop in the delivery link first.');
    }
    return verifyDeliveryOtp(orderId: cleanOrder, code: code);
  }

  @override
  Future<List<CustomerReturnRequest>> getReturnRequests({
    ReturnRequestFilterModel? filter,
  }) async {
    final shopId = _requireShopId();
    final statusFilter = filter?.statusFilter.trim().toUpperCase();
    final pendingRaw = statusFilter == 'ACCEPTED' || statusFilter == 'REJECTED'
        ? null
        : await _apiClient.get(
            ApiEndpoints.ordersByShop(shopId),
            queryParameters: {'channel': 'ONLINE', 'limit': 200, 'offset': 0},
          );
    final completedRaw = statusFilter == 'PENDING'
        ? null
        : await _apiClient.get(
            ApiEndpoints.returnsExchangesByShop(shopId),
            queryParameters: {'limit': 200, 'offset': 0},
          );
    final result = <CustomerReturnRequest>[];
    for (final orderMap in ApiResponseParser.extractList(pendingRaw)) {
      final status = (orderMap['status'] ?? '').toString().toUpperCase();
      if (status != 'RETURN_REQUESTED' && status != 'EXCHANGE_REQUESTED') {
        continue;
      }
      final order = OnlineOrderDtoMapper.orderFromBackendJson(orderMap);
      result.add(
        CustomerReturnRequest(
          id: order.id,
          orderId: order.id,
          orderUiId: order.uiId,
          shopId: shopId,
          customerId: order.customerId,
          customerName: order.customerName,
          customerPhone: order.customerPhone,
          items: order.items
              .map(
                (i) => CustomerReturnRequestItem(
                  orderItemId: i.id,
                  productId: i.productId,
                  productName: i.name,
                  quantity: (i.quantity - i.returnedQuantity) > 0
                      ? (i.quantity - i.returnedQuantity)
                      : i.quantity,
                  price: i.inclusivePrice,
                  totalAmount: i.total,
                  gstPercent: i.gstRate,
                  gstAmount: i.gstAmount,
                  taxableAmount: (i.total - i.gstAmount) > 0
                      ? (i.total - i.gstAmount)
                      : i.total,
                  unit: i.unit,
                ),
              )
              .toList(),
          requestType: status == 'EXCHANGE_REQUESTED' ? 'EXCHANGE' : 'RETURN',
          description: status == 'RETURN_REQUESTED'
              ? 'Return request'
              : 'Exchange request',
          createdAt: order.createdAt,
          updatedAt: order.updatedAt,
        ),
      );
    }
    for (final record in ApiResponseParser.extractList(completedRaw)) {
      final map = Map<String, dynamic>.from(record);
      final recTypeUpper =
          (map['record_type'] ?? 'RETURN').toString().trim().toUpperCase();
      final isRejected =
          recTypeUpper == 'RETURN_REJECTED' || recTypeUpper == 'REJECTED';
      map['order_ui_id'] ??= map['order_id'];
      map['description'] ??=
          map['note'] ??
          map['reason'] ??
          'Processed ${map['record_type'] ?? 'return'}';
      final returnedItems = map['returned_items'];
      if (map['items'] == null && returnedItems is List) {
        map['items'] = returnedItems.whereType<Map>().map((item) {
          final returned = Map<String, dynamic>.from(item);
          final returnTotal =
              returned['return_total'] ?? returned['line_total'] ?? 0;
          return {
            'order_item_id': returned['order_item_id'],
            'product_id': returned['product_id'],
            'product_name': returned['product_name'] ?? returned['name'],
            'quantity': returned['return_qty'] ?? returned['qty'] ?? 1,
            'price': returned['unit_price'],
            'total_amount': returnTotal,
            'gst_percent': returned['gst_percent'] ?? 0,
            'gst_amount': returned['gst_amount'] ?? 0,
            'taxable_amount': returned['taxable_amount'] ?? returnTotal,
            'unit': returned['unit'] ?? 'pcs',
            'reason': map['note'],
          };
        }).toList();
      }
      map['status'] = isRejected ? 'REJECTED' : 'ACCEPTED';
      final parsed = OnlineOrderDtoMapper.returnRequestFromBackendJson(map);
      result.add(parsed.copyWith(requestType: recTypeUpper));
    }

    Iterable<CustomerReturnRequest> filtered = result;

    if (filter != null) {
      if (statusFilter != null &&
          statusFilter.isNotEmpty &&
          statusFilter != 'ALL') {
        filtered = filtered.where((r) => r.status.apiValue == statusFilter);
      }
      if (filter.fromDate != null || filter.toDate != null) {
        filtered = filtered.where(
          (r) => _matchesDateRange(r.createdAt, filter.fromDate, filter.toDate),
        );
      }
      final q = filter.searchQuery.trim().toLowerCase();
      if (q.isNotEmpty) {
        filtered = filtered.where(
          (r) =>
              r.orderUiId.toLowerCase().contains(q) ||
              r.customerName.toLowerCase().contains(q) ||
              r.customerPhone.contains(q) ||
              r.description.toLowerCase().contains(q),
        );
      }
    }

    final list = filtered.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<CustomerReturnRequest?> getReturnRequestById(String requestId) async {
    final all = await getReturnRequests();
    return all.cast<CustomerReturnRequest?>().firstWhere(
      (r) => r?.id == requestId,
      orElse: () => null,
    );
  }

  @override
  Future<CustomerReturnRequest> createReturnRequest({
    required String orderId,
    required List<CustomerReturnRequestItem> items,
    required String description,
  }) async {
    final cleanDesc = description.trim();
    if (items.isEmpty) {
      throw ArgumentError('Please select at least one item to return.');
    }
    if (cleanDesc.isEmpty) {
      throw ArgumentError('Please provide a description for the return.');
    }
    final shopId = _requireShopId();
    final order = await getOrderById(orderId);
    if (order != null && order.status.isReturnDisallowed) {
      throw StateError(
        'Return requests cannot be submitted for cancelled or rejected orders.',
      );
    }

    final payload = <String, dynamic>{
      'request_type': 'RETURN',
      'reason': cleanDesc,
      'items': items
          .map(
            (i) => {
              'order_item_id': i.orderItemId,
              'return_qty': i.quantity.round(),
            },
          )
          .toList(),
    };

    final raw = await _apiClient.post(
      ApiEndpoints.orderReturnExchangeRequest(order?.id ?? orderId),
      queryParameters: {'shop_id': shopId},
      data: payload,
    );

    final map = ApiResponseParser.extractMap(raw);
    if (map == null) {
      throw StateError('Return request returned no order response.');
    }
    final updated = OnlineOrderDtoMapper.orderFromBackendJson(map);
    return CustomerReturnRequest(
      id: updated.id,
      orderId: updated.id,
      orderUiId: updated.uiId,
      shopId: shopId,
      customerId: updated.customerId,
      customerName: updated.customerName,
      customerPhone: updated.customerPhone,
      items: items,
      description: cleanDesc,
      createdAt: updated.createdAt,
      updatedAt: updated.updatedAt,
    );
  }

  @override
  Future<CustomerReturnRequest> updateReturnRequestStatus({
    required String requestId,
    required ReturnRequestStatus status,
    String? adminNotes,
  }) async {
    if (status == ReturnRequestStatus.rejected) {
      final shopId = _requireShopId();
      final reason = (adminNotes ?? '').trim().isNotEmpty
          ? adminNotes!.trim()
          : 'Return request rejected';
      await _apiClient.post(
        ApiEndpoints.orderReturnRequestReject(requestId),
        queryParameters: {'shop_id': shopId},
        data: {'reason': reason},
      );
      final existing = await getReturnRequestById(requestId);
      if (existing != null) return existing;
      final now = DateTime.now();
      return CustomerReturnRequest(
        id: requestId,
        orderId: requestId,
        orderUiId: requestId,
        shopId: shopId,
        customerName: 'Online Customer',
        customerPhone: '',
        description: reason,
        status: ReturnRequestStatus.rejected,
        adminNotes: reason,
        createdAt: now,
        updatedAt: now,
      );
    }
    throw UnsupportedError(
      'Standalone return request approval is not supported. Process the order through return or exchange.',
    );
  }
}
