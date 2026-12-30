import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/sub_unit_converter.dart';
import '../../../sales/data/models/return_request_model.dart' as sales_ret;
import '../../../sales/data/providers/sales_list_controller.dart';
import '../../../sales/data/repositories/sales_repository.dart';
import '../models/order_filter_model.dart';
import '../models/order_model.dart';
import '../models/order_serial_assignment.dart';
import '../models/return_request_model.dart';
import '../repositories/order_repository.dart';

final orderFilterProvider = StateProvider<OrderFilterModel>(
  (ref) => const OrderFilterModel(),
);

final ordersListProvider = FutureProvider<List<OrderModel>>((ref) async {
  final repo = ref.watch(orderRepositoryProvider);
  final filter = ref.watch(orderFilterProvider);
  return repo.getOrders(filter: filter);
});

final orderStatusCountsProvider = FutureProvider<Map<String, int>>((ref) async {
  final repo = ref.watch(orderRepositoryProvider);
  final filter = ref.watch(orderFilterProvider);
  return repo.getOrderStatusCounts(
    fromDate: filter.fromDate,
    toDate: filter.toDate,
  );
});

/// Live pending online orders badge count for [MainShellScreen].
final pendingOrdersCountProvider = Provider<int>((ref) {
  final countsAsync = ref.watch(orderStatusCountsProvider);
  return countsAsync.maybeWhen(
    data: (counts) => counts['PENDING'] ?? 0,
    orElse: () => 0,
  );
});

final orderDetailProvider =
    FutureProvider.family<OrderModel?, String>((ref, id) async {
  final repo = ref.watch(orderRepositoryProvider);
  return repo.getOrderById(id);
});

final returnRequestsFilterProvider = StateProvider<ReturnRequestFilterModel>(
  (ref) => const ReturnRequestFilterModel(),
);

final returnRequestsListProvider =
    FutureProvider<List<CustomerReturnRequest>>((ref) async {
  final repo = ref.watch(orderRepositoryProvider);
  final filter = ref.watch(returnRequestsFilterProvider);
  return repo.getReturnRequests(filter: filter);
});

final allReturnRequestsProvider =
    FutureProvider<List<CustomerReturnRequest>>((ref) async {
  final repo = ref.watch(orderRepositoryProvider);
  return repo.getReturnRequests();
});

final returnRequestDetailProvider =
    FutureProvider.family<CustomerReturnRequest?, String>((ref, id) async {
  final repo = ref.watch(orderRepositoryProvider);
  return repo.getReturnRequestById(id);
});

final returnRequestsKpisProvider = Provider<ReturnRequestsKpiSummary>((ref) {
  final listAsync = ref.watch(allReturnRequestsProvider);
  return listAsync.maybeWhen(
    data: (list) {
      final pending =
          list.where((r) => r.status == ReturnRequestStatus.pending).length;
      final accepted =
          list.where((r) => r.status == ReturnRequestStatus.accepted).length;
      final rejected =
          list.where((r) => r.status == ReturnRequestStatus.rejected).length;
      final refundSum =
          list.fold<double>(0.0, (sum, r) => sum + r.totalRefundAmount);
      return ReturnRequestsKpiSummary(
        total: list.length,
        pending: pending,
        accepted: accepted,
        rejected: rejected,
        totalRefundSum: refundSum,
      );
    },
    orElse: () => const ReturnRequestsKpiSummary(
      total: 0,
      pending: 0,
      accepted: 0,
      rejected: 0,
      totalRefundSum: 0.0,
    ),
  );
});

class OrderActionState {
  final bool isLoading;
  final String? errorMessage;

  const OrderActionState({
    this.isLoading = false,
    this.errorMessage,
  });
}

class OrderActionsController extends StateNotifier<OrderActionState> {
  final Ref _ref;

  OrderActionsController(this._ref) : super(const OrderActionState());

  IOrderRepository get _repo => _ref.read(orderRepositoryProvider);

  void clearError() {
    state = const OrderActionState();
  }

  void _invalidateOrderProviders(String? orderId) {
    _ref.invalidate(ordersListProvider);
    _ref.invalidate(orderStatusCountsProvider);
    _ref.invalidate(returnRequestsListProvider);
    _ref.invalidate(allReturnRequestsProvider);
    if (orderId != null) {
      _ref.invalidate(orderDetailProvider(orderId));
    }
    // Delivered orders sync into Sales
    _ref.invalidate(salesListProvider);
    _ref.invalidate(salesKpisProvider);
  }

  Future<List<SerialAssignmentItemInput>> checkRequiredSerials(
    String orderId,
  ) {
    return _repo.getRequiredSerialAssignments(orderId);
  }

  Future<OrderModel?> updateStatus({
    required String orderId,
    required OrderStatus newStatus,
    List<SerialAssignmentPayload>? serialAssignments,
  }) async {
    state = const OrderActionState(isLoading: true);
    try {
      final updated = await _repo.updateOrderStatus(
        orderId: orderId,
        newStatus: newStatus,
        serialAssignments: serialAssignments,
      );
      state = const OrderActionState(isLoading: false);
      _invalidateOrderProviders(updated.id);
      return updated;
    } catch (e) {
      state = OrderActionState(
        isLoading: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      );
      return null;
    }
  }

  Future<OrderModel?> verifyDeliveryOtp({
    required String orderId,
    required String code,
  }) async {
    state = const OrderActionState(isLoading: true);
    try {
      final updated = await _repo.verifyDeliveryOtp(
        orderId: orderId,
        code: code,
      );
      state = const OrderActionState(isLoading: false);
      _invalidateOrderProviders(updated.id);
      return updated;
    } catch (e) {
      state = OrderActionState(
        isLoading: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      );
      rethrow;
    }
  }

  Future<CustomerReturnRequest?> createReturnRequest({
    required String orderId,
    required List<CustomerReturnRequestItem> items,
    required String description,
  }) async {
    state = const OrderActionState(isLoading: true);
    try {
      final created = await _repo.createReturnRequest(
        orderId: orderId,
        items: items,
        description: description,
      );
      state = const OrderActionState(isLoading: false);
      _invalidateOrderProviders(orderId);
      return created;
    } catch (e) {
      state = OrderActionState(
        isLoading: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      );
      rethrow;
    }
  }

  /// Executes return acceptance matching React `ReturnRequestsPage.tsx`:
  /// - For `EXCHANGE` requests, returns `false` without calling backend so UI
  ///   navigates to `/sales/{orderId}/return` for replacement selection.
  /// - For `RETURN` requests, executes `POST /orders/{orderId}/return` directly
  ///   (restoring inventory atomically via `salesRepository.processReturn`).
  ///
  /// Guards against duplicate submission and non-pending requests.
  Future<bool> acceptReturnRequest({
    required CustomerReturnRequest request,
    String? adminNotes,
  }) async {
    if (state.isLoading) {
      throw StateError('A request is already being processed. Please wait.');
    }
    if (request.status != ReturnRequestStatus.pending) {
      throw StateError('Only pending return requests can be accepted.');
    }
    if (request.isExchangeRequest) {
      return false;
    }
    if (request.items.isEmpty) {
      throw ArgumentError('Return request has no items to process.');
    }
    for (final it in request.items) {
      if (it.orderItemId.trim().isEmpty) {
        throw ArgumentError('Missing order item identifier for "${it.productName}".');
      }
      if (!it.quantity.isFinite || it.quantity <= 0) {
        throw ArgumentError('Invalid return quantity for "${it.productName}".');
      }
    }

    state = const OrderActionState(isLoading: true);
    try {
      final salesRepo = _ref.read(salesRepositoryProvider);
      final retItems = request.items
          .map(
            (it) => sales_ret.ReturnItemSelection(
              itemId: it.orderItemId,
              productId: it.productId,
              returnQty: SubUnitConverter.roundQty4(it.quantity),
              unit: it.unit,
              reason: sales_ret.ReturnReason.customerRequest,
            ),
          )
          .toList();
      final note = (adminNotes ?? '').trim().isNotEmpty
          ? adminNotes!.trim()
          : 'Return request accepted';

      await salesRepo.processReturn(
        sales_ret.ReturnRequestModel(
          orderId: request.orderId,
          mode: sales_ret.ReturnMode.refund,
          items: retItems,
          notes: note,
        ),
      );
      state = const OrderActionState(isLoading: false);
      _ref.invalidate(returnRequestDetailProvider(request.id));
      _invalidateOrderProviders(request.orderId);
      _ref.invalidate(salesListProvider);
      _ref.invalidate(saleDetailProvider(request.orderId));
      return true;
    } catch (e) {
      state = OrderActionState(
        isLoading: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      );
      rethrow;
    }
  }

  Future<CustomerReturnRequest?> updateReturnRequestStatus({
    required String requestId,
    required ReturnRequestStatus status,
    String? adminNotes,
  }) async {
    state = const OrderActionState(isLoading: true);
    try {
      final updated = await _repo.updateReturnRequestStatus(
        requestId: requestId,
        status: status,
        adminNotes: adminNotes,
      );
      state = const OrderActionState(isLoading: false);
      _ref.invalidate(returnRequestDetailProvider(requestId));
      _invalidateOrderProviders(updated.orderId);
      return updated;
    } catch (e) {
      state = OrderActionState(
        isLoading: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      );
      rethrow;
    }
  }
}

final orderActionsControllerProvider =
    StateNotifierProvider<OrderActionsController, OrderActionState>(
  (ref) => OrderActionsController(ref),
);
