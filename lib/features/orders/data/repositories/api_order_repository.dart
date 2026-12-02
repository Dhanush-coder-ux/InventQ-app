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
/// `Hyperlocal-Order-Service` (`/orders/*`, `/returns/requests/*`).
class ApiOrderRepository implements IOrderRepository {
  final ApiClient _apiClient;
  final IInventoryRepository _inventoryRepository;
  final String? Function() _shopIdGetter;

  const ApiOrderRepository({
    required ApiClient apiClient,
    required IInventoryRepository inventoryRepository,
    required String? Function() shopIdGetter,
  })  : _apiClient = apiClient,
        _inventoryRepository = inventoryRepository,
        _shopIdGetter = shopIdGetter;

  String _requireShopId() {
    final shopId = _shopIdGetter()?.trim() ?? '';
    if (shopId.isEmpty || shopId == 'string') {
      throw StateError('No active shop selected for order operation.');
    }
    return shopId;
  }

  String _formatYmd(DateTime d) => d.toIso8601String().split('T').first;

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

    final statusParam = (filter != null &&
            filter.tab != OrderPipelineTab.all &&
            filter.tab != OrderPipelineTab.returnRequests)
        ? filter.tab.key
        : null;
    final fromDate = filter?.fromDate;
    final toDate = filter?.toDate;
    final q = filter?.searchQuery.trim() ?? '';

    final raw = await _apiClient.get(
      '${ApiEndpoints.orders}/$shopId',
      queryParameters: {
        'limit': 200,
        'offset': 1,
        'origin': 'ONLINE',
        'online_only': true,
        'exclude_offline': true,
        'status': ?statusParam,
        if (q.isNotEmpty) 'q': q,
        if (fromDate != null) 'from_date': _formatYmd(fromDate),
        if (toDate != null) 'to_date': _formatYmd(toDate),
      },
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
      'OUT_FOR_DELIVERY':
          orders.where((o) => o.status == OrderStatus.outForDelivery).length,
      'DELIVERED':
          orders.where((o) => o.status.isDeliveredOrCompleted).length,
      'CANCELED': orders.where((o) => o.status == OrderStatus.canceled).length,
      'RETURN_REQUESTS': returns.length,
    };
  }

  @override
  Future<OrderModel?> getOrderById(String id) async {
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

    List<CustomerReturnRequest> linkedReturns = const [];
    try {
      final retRaw = await _apiClient.get(
        '${ApiEndpoints.orders}/return-requests/$shopId',
        queryParameters: {'order_id': map['id'] ?? id, 'limit': 50, 'offset': 1},
      );
      linkedReturns = ApiResponseParser.extractList(retRaw)
          .map((e) => OnlineOrderDtoMapper.returnRequestFromBackendJson(e))
          .toList();
    } catch (_) {
      // Linked return requests are optional metadata on order detail.
    }

    return OnlineOrderDtoMapper.orderFromBackendJson(
      map,
      linkedReturns: linkedReturns,
    );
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

    return OrderSerialHelper.buildSerialAssignmentItems(
      order.items,
      stockMap,
    );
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
    if (current != null && !current.status.canTransitionTo(newStatus)) {
      throw StateError(
        'Invalid status transition from ${current.status.displayLabel} to ${newStatus.displayLabel}.',
      );
    }

    final isCanceling = newStatus == OrderStatus.canceled;
    final additionalInfos = <String, dynamic>{
      if (updatedBy != null && updatedBy.trim().isNotEmpty)
        'status_updated_by': updatedBy.trim(),
      if (isCanceling) ...{
        'cancelled_by_source': 'INVENTQ',
        'cancelled_by': 'InventQ',
        'cancelled_by_label': 'Cancelled manually by InventQ',
      },
    };

    await _apiClient.put(
      '${ApiEndpoints.orders}/status',
      data: {
        'id': current?.id ?? orderId,
        'shop_id': shopId,
        'status': newStatus.apiValue,
        if (additionalInfos.isNotEmpty) 'additional_infos': additionalInfos,
        if (serialAssignments != null && serialAssignments.isNotEmpty)
          'serial_assignments':
              serialAssignments.map((s) => s.toJson()).toList(),
      },
    );

    final refreshed = await getOrderById(orderId);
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

    await _apiClient.post(
      '${ApiEndpoints.orders}/verify-delivery',
      data: {
        'shop_id': shopId,
        'order_id': orderId,
        'code': clean,
      },
    );

    final refreshed = await getOrderById(orderId);
    if (refreshed != null) return refreshed;
    throw StateError('Order not found after delivery verification: $orderId');
  }

  @override
  Future<OrderModel> verifyDeliveryPublic({
    required String shopId,
    required String orderId,
    required String code,
  }) async {
    final cleanShop = shopId.trim();
    final cleanOrder = orderId.trim();
    final cleanCode = code.trim();
    if (cleanShop.isEmpty || cleanOrder.isEmpty) {
      throw ArgumentError('Shop ID and Order ID are required.');
    }
    if (!RegExp(r'^\d{6}$').hasMatch(cleanCode)) {
      throw ArgumentError('Please enter a valid 6-digit delivery OTP code.');
    }

    final raw = await _apiClient.post(
      '${ApiEndpoints.orders}/verify-delivery',
      data: {
        'shop_id': cleanShop,
        'order_id': cleanOrder,
        'code': cleanCode,
      },
    );

    final map = ApiResponseParser.extractMap(raw);
    if (map != null && (map['order'] is Map || map['id'] != null)) {
      final orderMap = map['order'] is Map
          ? Map<String, dynamic>.from(map['order'] as Map)
          : map;
      return OnlineOrderDtoMapper.orderFromBackendJson(orderMap);
    }

    return OrderModel(
      id: cleanOrder,
      uiId: cleanOrder,
      customerId: '',
      customerName: 'Customer',
      customerPhone: '',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      status: OrderStatus.delivered,
      items: const [],
      subtotal: 0,
      gstAmount: 0,
      gstPercentLabel: '0%',
      cgst: 0,
      sgst: 0,
      grandTotal: 0,
      paymentMethod: '',
    );
  }

  @override
  Future<List<CustomerReturnRequest>> getReturnRequests({
    ReturnRequestFilterModel? filter,
  }) async {
    final shopId = _requireShopId();
    final statusFilter = filter?.statusFilter.trim().toUpperCase();
    final params = <String, dynamic>{
      'limit': 100,
      'offset': 1,
      if (statusFilter != null && statusFilter.isNotEmpty && statusFilter != 'ALL')
        'status': statusFilter,
    };

    dynamic raw;
    try {
      raw = await _apiClient.get(
        '${ApiEndpoints.orders}/return-requests/$shopId',
        queryParameters: params,
      );
    } on ApiException {
      raw = await _apiClient.get(
        '${ApiEndpoints.returns}/requests/$shopId',
        queryParameters: params,
      );
    }

    Iterable<CustomerReturnRequest> result = ApiResponseParser.extractList(raw)
        .map((e) => OnlineOrderDtoMapper.returnRequestFromBackendJson(e));

    if (filter != null) {
      if (statusFilter != null &&
          statusFilter.isNotEmpty &&
          statusFilter != 'ALL') {
        result = result.where((r) => r.status.apiValue == statusFilter);
      }
      if (filter.fromDate != null || filter.toDate != null) {
        result = result.where(
          (r) => _matchesDateRange(r.createdAt, filter.fromDate, filter.toDate),
        );
      }
      final q = filter.searchQuery.trim().toLowerCase();
      if (q.isNotEmpty) {
        result = result.where(
          (r) =>
              r.orderUiId.toLowerCase().contains(q) ||
              r.customerName.toLowerCase().contains(q) ||
              r.customerPhone.contains(q) ||
              r.description.toLowerCase().contains(q),
        );
      }
    }

    final list = result.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<CustomerReturnRequest?> getReturnRequestById(String requestId) async {
    try {
      final raw = await _apiClient.get(
        '${ApiEndpoints.returns}/requests/detail/$requestId',
      );
      final map = ApiResponseParser.extractMap(raw);
      if (map != null && map.isNotEmpty) {
        return OnlineOrderDtoMapper.returnRequestFromBackendJson(map);
      }
    } on ApiException catch (e) {
      if (e.statusCode != 404) {
        // Fallback to list lookup below, matching React order.ts.
      }
    }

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
      'order_id': order?.id ?? orderId,
      'shop_id': shopId,
      'description': cleanDesc,
      if (order != null) 'customer_name': order.customerName,
      if (order != null && order.customerPhone.isNotEmpty)
        'customer_phone': order.customerPhone,
      if (order?.customerId != null && order!.customerId!.isNotEmpty)
        'customer_id': order.customerId,
      'items': items
          .map(
            (i) => {
              'order_item_id': i.orderItemId,
              'product_id': i.productId,
              'quantity': i.quantity,
              'unit': i.unit,
              if (i.reason != null && i.reason!.trim().isNotEmpty)
                'reason': i.reason!.trim(),
            },
          )
          .toList(),
    };

    dynamic raw;
    try {
      raw = await _apiClient.post(
        '${ApiEndpoints.orders}/returns/request',
        data: payload,
      );
    } on ApiException {
      raw = await _apiClient.post(
        '${ApiEndpoints.returns}/request',
        data: payload,
      );
    }

    final map = ApiResponseParser.extractMap(raw);
    if (map != null && map['id'] != null) {
      return OnlineOrderDtoMapper.returnRequestFromBackendJson(map);
    }

    return CustomerReturnRequest(
      id: 'ret-${DateTime.now().microsecondsSinceEpoch}',
      orderId: order?.id ?? orderId,
      orderUiId: order?.uiId ?? orderId,
      shopId: shopId,
      customerId: order?.customerId,
      customerName: order?.customerName ?? 'Customer',
      customerPhone: order?.customerPhone ?? '',
      items: items,
      description: cleanDesc,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  @override
  Future<CustomerReturnRequest> updateReturnRequestStatus({
    required String requestId,
    required ReturnRequestStatus status,
    String? adminNotes,
  }) async {
    final trimmedNotes = (adminNotes ?? '').trim();
    if (status == ReturnRequestStatus.rejected && trimmedNotes.isEmpty) {
      throw ArgumentError(
        'Please provide an explanation for rejecting this return request.',
      );
    }
    final payload = <String, dynamic>{
      'status': status.apiValue,
      if (trimmedNotes.isNotEmpty) 'admin_notes': trimmedNotes,
    };

    dynamic raw;
    try {
      raw = await _apiClient.patch(
        '${ApiEndpoints.orders}/return-requests/$requestId/status',
        data: payload,
      );
    } on ApiException {
      raw = await _apiClient.patch(
        '${ApiEndpoints.returns}/requests/$requestId/status',
        data: payload,
      );
    }

    final map = ApiResponseParser.extractMap(raw);
    if (map != null && map['id'] != null) {
      return OnlineOrderDtoMapper.returnRequestFromBackendJson(map);
    }

    final refreshed = await getReturnRequestById(requestId);
    if (refreshed != null) return refreshed;
    throw StateError('Return request not found: $requestId');
  }
}
