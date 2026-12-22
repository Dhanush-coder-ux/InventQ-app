import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../inventory/data/repositories/inventory_repository.dart';
import '../models/order_filter_model.dart';
import '../models/order_model.dart';
import '../models/order_serial_assignment.dart';
import '../models/return_request_model.dart';
import 'api_order_repository.dart';
import 'mock_order_repository.dart';

abstract class IOrderRepository {
  Future<List<OrderModel>> getOrders({OrderFilterModel? filter});

  Future<Map<String, int>> getOrderStatusCounts({
    DateTime? fromDate,
    DateTime? toDate,
  });

  Future<OrderModel?> getOrderById(String id);

  Future<List<SerialAssignmentItemInput>> getRequiredSerialAssignments(
    String orderId,
  );

  Future<OrderModel> updateOrderStatus({
    required String orderId,
    required OrderStatus newStatus,
    List<SerialAssignmentPayload>? serialAssignments,
    String? updatedBy,
  });

  Future<OrderModel> verifyDeliveryOtp({
    required String orderId,
    required String code,
  });

  Future<OrderModel> verifyDeliveryFromLink({
    required String shopId,
    required String orderId,
    required String code,
  });

  Future<List<CustomerReturnRequest>> getReturnRequests({
    ReturnRequestFilterModel? filter,
  });

  Future<CustomerReturnRequest?> getReturnRequestById(String requestId);

  Future<CustomerReturnRequest> createReturnRequest({
    required String orderId,
    required List<CustomerReturnRequestItem> items,
    required String description,
  });

  Future<CustomerReturnRequest> updateReturnRequestStatus({
    required String requestId,
    required ReturnRequestStatus status,
    String? adminNotes,
  });
}

final orderRepositoryProvider = Provider<IOrderRepository>((ref) {
  final mode = ref.watch(appDataModeProvider);
  if (mode == DataSourceMode.mock) {
    return ref.watch(mockOrderRepositoryProvider);
  }
  return ApiOrderRepository(
    apiClient: ref.watch(apiClientProvider),
    inventoryRepository: ref.watch(inventoryRepositoryProvider),
    shopIdGetter: () => ref.read(activeShopIdProvider),
  );
});
