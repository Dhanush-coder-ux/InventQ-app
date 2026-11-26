import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/inventory/data/repositories/api_inventory_repository.dart';
import 'package:mobile_app/features/orders/data/models/order_filter_model.dart';
import 'package:mobile_app/features/orders/data/models/order_model.dart';
import 'package:mobile_app/features/orders/data/models/order_serial_assignment.dart';
import 'package:mobile_app/features/orders/data/models/return_request_model.dart';
import 'package:mobile_app/features/orders/data/repositories/api_order_repository.dart';
import 'package:mobile_app/features/orders/data/repositories/mock_order_repository.dart';
import 'package:mobile_app/features/orders/data/repositories/order_repository.dart';
import 'package:mobile_app/features/products/data/repositories/api_product_repository.dart';

typedef _Handler = Future<ResponseBody> Function(RequestOptions options);

class _FakeAdapter implements HttpClientAdapter {
  final _Handler handler;

  _FakeAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(dynamic body, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

ApiOrderRepository _buildRepo(_Handler handler) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
    ..httpClientAdapter = _FakeAdapter(handler)
    ..interceptors.add(ErrorInterceptor());
  final client = ApiClient(dio);
  final productRepo = ApiProductRepository(
    apiClient: client,
    shopIdGetter: () => 'shop_1',
  );
  final invRepo = ApiInventoryRepository(
    apiClient: client,
    productRepository: productRepo,
    shopIdGetter: () => 'shop_1',
  );
  return ApiOrderRepository(
    apiClient: client,
    inventoryRepository: invRepo,
    shopIdGetter: () => 'shop_1',
  );
}

void main() {
  group('ApiOrderRepository & OnlineOrderDtoMapper', () {
    test('getOrders queries online orders, parses online_details, and computes status counts', () async {
      final repo = _buildRepo((options) async {
        if (options.path == '/orders/shop_1') {
          expect(options.queryParameters['origin'], 'ONLINE');
          expect(options.queryParameters['online_only'], true);
          return _json({
            'data': {
              'datas': [
                {
                  'id': 'o_1',
                  'ui_id': 'ORD-501',
                  'status': 'PENDING',
                  'origin': 'ONLINE',
                  'created_at': '2026-11-26T08:00:00Z',
                  'online_details': {
                    'customer_name': 'Pooja',
                    'phone': '9880112244',
                    'full_address': 'HSR Layout',
                    'city': 'Bengaluru',
                    'pincode': '560102',
                  },
                  'calculation_infos': {'total': 1240, 'gst_amount': 189.15, 'taxable_amount': 1050.85},
                  'payment_infos': {'UPI': 1240},
                  'items': [
                    {'id': 'oi_1', 'product_id': 'p_1', 'name': 'Tea', 'quantity': 2, 'inclusive_price': 620, 'total': 1240},
                  ],
                },
                {
                  'id': 'o_2',
                  'ui_id': 'ORD-502',
                  'status': 'DELIVERED',
                  'origin': 'ONLINE',
                  'created_at': '2026-11-25T08:00:00Z',
                  'customer_name': 'Arjun',
                  'phone': '9000011223',
                  'calculation_infos': {'total': 500},
                  'items': [],
                },
              ],
            },
          });
        }
        if (options.path == '/orders/return-requests/shop_1') {
          return _json({
            'data': [
              {
                'id': 'rr_1',
                'order_id': 'o_2',
                'order_ui_id': 'ORD-502',
                'customer_name': 'Arjun',
                'customer_phone': '9000011223',
                'description': 'Damaged box',
                'status': 'PENDING',
                'created_at': '2026-11-26T07:00:00Z',
              },
            ],
          });
        }
        return _json({}, status: 404);
      });

      final pending = await repo.getOrders(
        filter: const OrderFilterModel(tab: OrderPipelineTab.pending),
      );
      expect(pending.length, 1);
      expect(pending.single.onlineDetails!.city, 'Bengaluru');

      final counts = await repo.getOrderStatusCounts();
      expect(counts['ALL'], 2);
      expect(counts['PENDING'], 1);
      expect(counts['DELIVERED'], 1);
      expect(counts['RETURN_REQUESTS'], 1);
    });

    test('updateOrderStatus validates transitions and sends serial_assignments on accept', () async {
      Map<String, dynamic>? statusPayload;
      var currentStatus = 'PENDING';

      final repo = _buildRepo((options) async {
        if (options.method == 'GET' && options.path == '/orders/shop_1/o_1') {
          return _json({
            'data': {
              'id': 'o_1',
              'ui_id': 'ORD-501',
              'status': currentStatus,
              'origin': 'ONLINE',
              'customer_name': 'Rahul',
              'phone': '9876543210',
              'calculation_infos': {'total': 25000},
              'items': [
                {
                  'id': 'oi_1',
                  'product_id': 'p_ser',
                  'name': 'Phone',
                  'quantity': 1,
                  'inclusive_price': 25000,
                  'has_serialno': true,
                },
              ],
            },
          });
        }
        if (options.path == '/orders/return-requests/shop_1') {
          return _json({'data': []});
        }
        if (options.method == 'PUT' && options.path == '/orders/status') {
          statusPayload = Map<String, dynamic>.from(options.data as Map);
          currentStatus = statusPayload!['status'] as String;
          return _json({'success': true});
        }
        return _json({}, status: 404);
      });

      final updated = await repo.updateOrderStatus(
        orderId: 'o_1',
        newStatus: OrderStatus.accepted,
        serialAssignments: const [
          SerialAssignmentPayload(
            orderItemId: 'oi_1',
            productId: 'p_ser',
            serials: [SerialCandidate(id: 'ser_1', name: 'IMEI-001')],
          ),
        ],
        updatedBy: 'Admin',
      );

      expect(updated.status, OrderStatus.accepted);
      expect(statusPayload!['status'], 'ACCEPTED');
      expect((statusPayload!['serial_assignments'] as List).first['order_item_id'], 'oi_1');

      // Transitioning directly from ACCEPTED -> PENDING is disallowed.
      expect(
        () => repo.updateOrderStatus(orderId: 'o_1', newStatus: OrderStatus.pending),
        throwsStateError,
      );
    });

    test('verifyDeliveryOtp enforces 6 digits and posts to /orders/verify-delivery', () async {
      Map<String, dynamic>? otpPayload;

      final repo = _buildRepo((options) async {
        if (options.method == 'POST' && options.path == '/orders/verify-delivery') {
          otpPayload = Map<String, dynamic>.from(options.data as Map);
          return _json({'success': true});
        }
        if (options.method == 'GET' && options.path == '/orders/shop_1/o_1') {
          return _json({
            'data': {
              'id': 'o_1',
              'ui_id': 'ORD-501',
              'status': 'DELIVERED',
              'origin': 'ONLINE',
              'calculation_infos': {'total': 500},
            },
          });
        }
        if (options.path == '/orders/return-requests/shop_1') {
          return _json({'data': []});
        }
        return _json({}, status: 404);
      });

      expect(
        () => repo.verifyDeliveryOtp(orderId: 'o_1', code: '123'),
        throwsArgumentError,
      );

      final delivered = await repo.verifyDeliveryOtp(
        orderId: 'o_1',
        code: '482910',
      );
      expect(delivered.status, OrderStatus.delivered);
      expect(otpPayload!['code'], '482910');
      expect(otpPayload!['order_id'], 'o_1');
    });

    test('return requests require rejection reason and patch status cleanly', () async {
      Map<String, dynamic>? patchBody;
      final repo = _buildRepo((options) async {
        if (options.method == 'PATCH' && options.path == '/orders/return-requests/rr_1/status') {
          patchBody = Map<String, dynamic>.from(options.data as Map);
          return _json({
            'data': {
              'id': 'rr_1',
              'order_id': 'o_1',
              'order_ui_id': 'ORD-501',
              'customer_name': 'Rahul',
              'customer_phone': '9876543210',
              'description': 'Broken',
              'status': patchBody!['status'],
              'admin_notes': patchBody!['admin_notes'],
              'created_at': '2026-11-26T08:00:00Z',
            },
          });
        }
        return _json({}, status: 404);
      });

      expect(
        () => repo.updateReturnRequestStatus(
          requestId: 'rr_1',
          status: ReturnRequestStatus.rejected,
          adminNotes: '  ',
        ),
        throwsArgumentError,
      );

      final accepted = await repo.updateReturnRequestStatus(
        requestId: 'rr_1',
        status: ReturnRequestStatus.accepted,
        adminNotes: 'Approved for inspection',
      );
      expect(accepted.status, ReturnRequestStatus.accepted);
      expect(accepted.adminNotes, 'Approved for inspection');
    });

    test('orderRepositoryProvider switches cleanly between mock and live modes', () {
      final mockContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.mock),
        ],
      );
      addTearDown(mockContainer.dispose);
      expect(mockContainer.read(orderRepositoryProvider), isA<MockOrderRepository>());

      final liveContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.live),
        ],
      );
      addTearDown(liveContainer.dispose);
      expect(liveContainer.read(orderRepositoryProvider), isA<ApiOrderRepository>());
    });
  });
}
