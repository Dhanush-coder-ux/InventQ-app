import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/core/utils/pricing_calculator.dart';
import 'package:mobile_app/features/billing/data/models/cart_item_model.dart';
import 'package:mobile_app/features/billing/data/models/customer_model.dart';
import 'package:mobile_app/features/billing/data/models/payment_split_model.dart';
import 'package:mobile_app/features/billing/data/repositories/api_billing_repository.dart';
import 'package:mobile_app/features/billing/data/repositories/billing_repository.dart';
import 'package:mobile_app/features/billing/data/repositories/mock_billing_repository.dart';
import 'package:mobile_app/features/customers/data/repositories/api_customer_repository.dart';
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

ApiBillingRepository _buildRepo(_Handler handler) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
    ..httpClientAdapter = _FakeAdapter(handler)
    ..interceptors.add(ErrorInterceptor());
  final client = ApiClient(dio);
  return ApiBillingRepository(
    apiClient: client,
    productRepository: ApiProductRepository(
      apiClient: client,
      shopIdGetter: () => 'shop_1',
    ),
    customerRepository: ApiCustomerRepository(
      apiClient: client,
      shopIdGetter: () => 'shop_1',
    ),
    shopIdGetter: () => 'shop_1',
  );
}

void main() {
  group('ApiBillingRepository & Cart Session Lifecycle', () {
    test('initCartSession and cancelCartSession use POST /cart/init and POST /cart/cancel', () async {
      final calls = <String>[];
      final repo = _buildRepo((options) async {
        calls.add('${options.method} ${options.path}');
        if (options.method == 'POST' && options.path == '/cart/init') {
          return _json({
            'data': {'session_id': 'sess_123'},
          });
        }
        if (options.method == 'POST' && options.path == '/cart/cancel') {
          return _json({'success': true});
        }
        return _json({}, status: 404);
      });

      final sid = await repo.initCartSession();
      expect(sid, 'sess_123');
      await repo.cancelCartSession(sid);
      expect(calls, ['POST /cart/init', 'POST /cart/cancel']);
    });

    test('confirmOrder reserves items via POST /cart/add and submits POST /orders with split payments', () async {
      Map<String, dynamic>? orderPayload;
      Map<String, dynamic>? reservePayload;

      final repo = _buildRepo((options) async {
        if (options.method == 'POST' && options.path == '/cart/add') {
          reservePayload = Map<String, dynamic>.from(options.data as Map);
          return _json({'success': true});
        }
        if (options.method == 'POST' && options.path == '/orders') {
          orderPayload = Map<String, dynamic>.from(options.data as Map);
          return _json({
            'data': {
              'id': 'ord_created_1',
              'ui_id': 'INV-2026-001',
            },
          }, status: 201);
        }
        return _json({}, status: 404);
      });

      const cartItem = CartItemModel(
        id: 'ci_1',
        inventoryId: 'prod_1',
        name: 'Wireless Mouse',
        code: 'MOUSE-01',
        price: 500.0,
        qty: 2,
        gstRate: 18.0,
        hsnCode: '8471',
        serialNumbers: ['SN-M1', 'SN-M2'],
      );
      final totals = PricingCalculator.calculateBillTotals(
        [cartItem.toPricingInput()],
        const BillDiscount(),
      );

      final sale = await repo.confirmOrder(
        sessionId: 'sess_active',
        items: const [cartItem],
        billTotals: totals,
        payments: const [
          PaymentSplitModel(mode: PaymentMode.upi, amount: 600),
          PaymentSplitModel(mode: PaymentMode.credit, amount: 400),
        ],
        customer: const CustomerModel(
          id: 'cust_1',
          name: 'Vikram',
          phone: '9876543210',
          creditLimit: 5000,
        ),
        billingType: 'INVOICE',
      );

      expect(sale.id, 'ord_created_1');
      expect(sale.uiId, 'INV-2026-001');
      expect(sale.billingType, 'INVOICE');
      expect(reservePayload!['session_id'], 'sess_active');
      expect((reservePayload!['serialno_infos'] as List).length, 2);
      expect(orderPayload!['customer_id'], 'cust_1');
      expect(orderPayload!['origin'], 'OFFLINE');
      expect(orderPayload!['payment_infos'], {'UPI': 600.0, 'ON_CREDIT': 400.0});
    });

    test('confirmOrder auto-recovers when cart session expired on POST /orders', () async {
      final calls = <String>[];
      var orderAttempt = 0;

      final repo = _buildRepo((options) async {
        calls.add('${options.method} ${options.path}');
        if (options.path == '/cart/init') {
          return _json({
            'data': {'session_id': 'fresh_sess_2'},
          });
        }
        if (options.path == '/cart/add') {
          return _json({'success': true});
        }
        if (options.path == '/orders') {
          orderAttempt++;
          if (orderAttempt == 1) {
            return _json({
              'detail': {'msg': 'Cart session is invalid or expired'},
            }, status: 400);
          }
          return _json({
            'data': {'id': 'ord_recovered', 'ui_id': 'ORD-REC'},
          }, status: 201);
        }
        return _json({}, status: 404);
      });

      const cartItem = CartItemModel(
        id: 'ci_1',
        inventoryId: 'prod_1',
        name: 'Tea',
        code: 'TEA-1',
        price: 100.0,
        qty: 1,
      );
      final totals = PricingCalculator.calculateBillTotals(
        [cartItem.toPricingInput()],
        const BillDiscount(),
      );

      final sale = await repo.confirmOrder(
        sessionId: 'stale_sess_1',
        items: const [cartItem],
        billTotals: totals,
        payments: const [PaymentSplitModel(mode: PaymentMode.cash, amount: 100)],
      );

      expect(sale.id, 'ord_recovered');
      expect(
        calls,
        containsAllInOrder([
          'POST /cart/add',
          'POST /orders',
          'POST /cart/init',
          'POST /cart/add',
          'POST /orders',
        ]),
      );
    });

    test('billingRepositoryProvider switches cleanly between mock and live modes', () {
      final mockContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.mock),
        ],
      );
      addTearDown(mockContainer.dispose);
      expect(mockContainer.read(billingRepositoryProvider), isA<MockBillingRepository>());

      final liveContainer = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.live),
        ],
      );
      addTearDown(liveContainer.dispose);
      expect(liveContainer.read(billingRepositoryProvider), isA<ApiBillingRepository>());
    });
  });
}
