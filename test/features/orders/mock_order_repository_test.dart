import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/orders/data/models/order_filter_model.dart';
import 'package:mobile_app/features/orders/data/models/order_model.dart';
import 'package:mobile_app/features/orders/data/models/order_serial_assignment.dart';
import 'package:mobile_app/features/orders/data/models/return_request_model.dart';
import 'package:mobile_app/features/orders/data/providers/order_providers.dart';
import 'package:mobile_app/features/orders/data/repositories/order_repository.dart';
import 'package:mobile_app/features/sales/data/repositories/mock_sales_repository.dart';

void main() {
  late ProviderContainer container;
  late IOrderRepository repo;

  setUp(() {
    container = ProviderContainer();
    repo = container.read(orderRepositoryProvider);
  });

  tearDown(() {
    container.dispose();
  });

  group('MockOrderRepository', () {
    test('returns seeded online orders and computes status counts', () async {
      final all = await repo.getOrders();
      expect(all.length, greaterThanOrEqualTo(9));
      expect(all.every((o) => o.isOnline), isTrue);

      final counts = await repo.getOrderStatusCounts();
      expect(counts['PENDING'], 3);
      expect(counts['ACCEPTED'], 1);
      expect(counts['OUT_FOR_DELIVERY'], 1);
      expect(counts['DELIVERED'], 2);
      expect(counts['CANCELED'], 2);
      expect(counts['RETURN_REQUESTS'], 1);
    });

    test('filters orders by pipeline tab and search query', () async {
      final pending = await repo.getOrders(
        filter: const OrderFilterModel(tab: OrderPipelineTab.pending),
      );
      expect(pending.length, 3);
      expect(pending.every((o) => o.status == OrderStatus.pending), isTrue);

      final searched = await repo.getOrders(
        filter: const OrderFilterModel(searchQuery: 'Pooja'),
      );
      expect(searched.length, 1);
      expect(searched.first.uiId, 'ORD-9821');
    });

    test('enforces serial assignment on accepting serial-tracked order ORD-9822', () async {
      final reqs = await repo.getRequiredSerialAssignments('ord-online-9822');
      expect(reqs.length, 1);
      expect(reqs.first.quantity, 1);
      expect(reqs.first.availableSerials, isNotEmpty);

      // Missing serials should throw
      await expectLater(
        () => repo.updateOrderStatus(
          orderId: 'ord-online-9822',
          newStatus: OrderStatus.accepted,
        ),
        throwsException,
      );

      // Duplicate serials across quantity 2 should throw
      await expectLater(
        () => repo.updateOrderStatus(
          orderId: 'ord-online-9823',
          newStatus: OrderStatus.accepted,
          serialAssignments: [
            SerialAssignmentPayload(
              orderItemId: 'item-9823-1',
              productId: 'prod-005',
              serials: [
                reqs.first.availableSerials.first,
                reqs.first.availableSerials.first,
              ],
            ),
          ],
        ),
        throwsException,
      );

      // Valid serial assignment succeeds
      final accepted = await repo.updateOrderStatus(
        orderId: 'ord-online-9822',
        newStatus: OrderStatus.accepted,
        serialAssignments: [
          SerialAssignmentPayload(
            orderItemId: 'item-9822-1',
            productId: 'prod-005',
            serials: [reqs.first.availableSerials.first],
          ),
        ],
      );
      expect(accepted.status, OrderStatus.accepted);
      expect(
        accepted.items.first.serialNumbers,
        [reqs.first.availableSerials.first.name],
      );
    });

    test('verifies 6-digit delivery OTP and syncs delivered order to Sales', () async {
      await expectLater(
        () => repo.verifyDeliveryOtp(orderId: 'ord-online-9819', code: '12345'),
        throwsException,
      );

      await expectLater(
        () => repo.verifyDeliveryOtp(orderId: 'ord-online-9819', code: '000000'),
        throwsException,
      );

      final delivered = await repo.verifyDeliveryOtp(
        orderId: 'ord-online-9819',
        code: '774411',
      );
      expect(delivered.status, OrderStatus.delivered);
      expect(delivered.statusUpdatedBy, 'Delivery OTP Verified');

      final salesRepo = container.read(mockSalesRepositoryProvider);
      final syncedSale = await salesRepo.getSaleById('ord-online-9819');
      expect(syncedSale, isNotNull);
      expect(syncedSale!.origin, 'ONLINE');
      expect(syncedSale.status, 'Completed');
    });

    test('cancelling order stamps InventQ attribution and blocks invalid transitions', () async {
      final canceled = await repo.updateOrderStatus(
        orderId: 'ord-online-9821',
        newStatus: OrderStatus.canceled,
      );
      expect(canceled.status, OrderStatus.canceled);
      expect(canceled.cancelledBy, 'InventQ (Manual)');
      expect(canceled.cancelledBySource, 'INVENTQ');

      // Cannot transition out of CANCELED
      await expectLater(
        () => repo.updateOrderStatus(
          orderId: 'ord-online-9821',
          newStatus: OrderStatus.accepted,
        ),
        throwsException,
      );
    });

    test('return requests block cancelled orders and enforce reject reason & non-auto-execution', () async {
      await expectLater(
        () => repo.createReturnRequest(
          orderId: 'ord-online-9816',
          items: const [
            CustomerReturnRequestItem(
              orderItemId: 'item-9816-1',
              productId: 'prod-002',
              productName: 'Oil',
              quantity: 1,
              price: 165,
              totalAmount: 165,
            ),
          ],
          description: 'Want return',
        ),
        throwsException,
      );

      final created = await repo.createReturnRequest(
        orderId: 'ord-uuid-1004',
        items: const [
          CustomerReturnRequestItem(
            orderItemId: 'item-1004-1',
            productId: 'prod-007',
            productName: 'Atta',
            quantity: 1,
            price: 460,
            totalAmount: 460,
          ),
        ],
        description: 'Damaged seal on delivery',
      );
      expect(created.status, ReturnRequestStatus.pending);

      // Reject without reason throws
      await expectLater(
        () => repo.updateReturnRequestStatus(
          requestId: created.id,
          status: ReturnRequestStatus.rejected,
          adminNotes: '   ',
        ),
        throwsException,
      );

      // Accept updates status cleanly without touching Sales return records
      final salesBefore =
          (await container.read(mockSalesRepositoryProvider).getSaleById('ord-uuid-1004'))!
              .returns
              .length;
      final accepted = await repo.updateReturnRequestStatus(
        requestId: created.id,
        status: ReturnRequestStatus.accepted,
      );
      expect(accepted.status, ReturnRequestStatus.accepted);
      final salesAfter =
          (await container.read(mockSalesRepositoryProvider).getSaleById('ord-uuid-1004'))!
              .returns
              .length;
      expect(salesAfter, salesBefore);
    });

    test('pendingOrdersCountProvider reflects live pending count updates', () async {
      await container.read(orderStatusCountsProvider.future);
      expect(container.read(pendingOrdersCountProvider), 3);

      await container
          .read(orderActionsControllerProvider.notifier)
          .updateStatus(
            orderId: 'ord-online-9821',
            newStatus: OrderStatus.accepted,
          );
      await container.read(orderStatusCountsProvider.future);
      expect(container.read(pendingOrdersCountProvider), 2);
    });
  });
}
