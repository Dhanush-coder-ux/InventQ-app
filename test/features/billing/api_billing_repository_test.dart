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
  ) => handler(options);
  @override
  void close({bool force = false}) {}
}

ResponseBody _json(dynamic body, {int status = 200}) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);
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
  group('ApiBillingRepository Order Service contract', () {
    test(
      'creates a shop cart and cart disposal makes no unsupported request',
      () async {
        final calls = <String>[];
        final repo = _buildRepo((o) async {
          calls.add('${o.method} ${o.path}');
          if (o.path == '/orders/carts') return _json({'cart_id': 'cart_1'});
          return _json({}, status: 404);
        });
        final cart = await repo.initCartSession();
        expect(cart, 'cart_1');
        await repo.cancelCartSession(cart);
        expect(calls, ['POST /orders/carts']);
      },
    );

    test(
      'checkout upserts cart lines and sends idempotency key and backend contract payload',
      () async {
        final calls = <RequestOptions>[];
        final repo = _buildRepo((o) async {
          calls.add(o);
          if (o.path.endsWith('/items')) {
            return _json({'cart_id': 'cart_1', 'items': []});
          }
          if (o.path.endsWith('/checkout')) {
            return _json({
              'id': 'ord_1',
              'ui_id': 'ORD-1',
              'status': 'CONFIRMED',
              'channel': 'OFFLINE',
              'grand_total': 100,
              'items': [],
            });
          }
          return _json({}, status: 404);
        });
        const item = CartItemModel(
          id: 'ci_1',
          inventoryId: 'prod_1',
          name: 'Tea',
          code: 'TEA',
          price: 100,
          qty: 1,
        );
        final totals = PricingCalculator.calculateBillTotals([
          item.toPricingInput(),
        ], const BillDiscount());
        final sale = await repo.confirmOrder(
          sessionId: 'cart_1',
          items: const [item],
          billTotals: totals,
          payments: const [
            PaymentSplitModel(mode: PaymentMode.cash, amount: 100),
          ],
        );
        expect(sale.id, 'ord_1');
        final upsert = calls.first;
        expect(upsert.method, 'PUT');
        expect(upsert.path, '/orders/carts/cart_1/items');
        expect((upsert.data as Map)['product_id'], 'prod_1');
        expect((upsert.data as Map)['qty'], 1);
        final checkout = calls.last;
        expect(checkout.method, 'POST');
        expect(checkout.path, '/orders/carts/cart_1/checkout');
        expect(checkout.queryParameters['shop_id'], 'shop_1');
        expect(checkout.headers['X-Idempotency-Key'], isNotEmpty);
        expect((checkout.data as Map)['payment_splits'], [
          {'payment_method': 'CASH', 'amount': 100.0},
        ]);
      },
    );

    test(
      'walk-in partial payments are sent once and server validation errors propagate',
      () async {
        var posts = 0;
        final repo = _buildRepo((o) async {
          if (o.path.endsWith('/items')) return _json({'items': []});
          if (o.path.endsWith('/checkout')) {
            posts++;
            return _json({
              'detail': 'Walk-in customer cannot take credit',
            }, status: 422);
          }
          return _json({}, status: 404);
        });
        const item = CartItemModel(
          id: 'ci_1',
          inventoryId: 'prod_1',
          name: 'Tea',
          code: 'TEA',
          price: 100,
          qty: 1,
        );
        final totals = PricingCalculator.calculateBillTotals([
          item.toPricingInput(),
        ], const BillDiscount());
        await expectLater(
          () => repo.confirmOrder(
            sessionId: 'cart_1',
            items: const [item],
            billTotals: totals,
            payments: const [
              PaymentSplitModel(mode: PaymentMode.cash, amount: 50),
            ],
          ),
          throwsA(isA<Exception>()),
        );
        expect(posts, 1);
      },
    );

    test('100 percent credit sends an explicit empty split list', () async {
      Map<String, dynamic>? checkoutBody;
      final repo = _buildRepo((o) async {
        if (o.path.endsWith('/items')) return _json({'items': []});
        if (o.path.endsWith('/checkout')) {
          checkoutBody = Map<String, dynamic>.from(o.data as Map);
          return _json({
            'id': 'ord_credit',
            'ui_id': 'ORD-C',
            'status': 'CONFIRMED',
            'items': [],
          });
        }
        return _json({}, status: 404);
      });
      const item = CartItemModel(
        id: 'ci',
        inventoryId: 'p',
        name: 'Tea',
        code: 'T',
        price: 100,
      );
      final totals = PricingCalculator.calculateBillTotals([
        item.toPricingInput(),
      ], const BillDiscount());
      await repo.confirmOrder(
        sessionId: 'cart_credit',
        items: const [item],
        billTotals: totals,
        payments: const [
          PaymentSplitModel(mode: PaymentMode.credit, amount: 100),
        ],
        customer: const CustomerModel(
          id: 'cust_1',
          name: 'Asha',
          phone: '9000000000',
          creditLimit: 500,
        ),
      );
      expect(checkoutBody!['customer_id'], 'cust_1');
      expect(checkoutBody!['payment_splits'], isEmpty);
    });

    test('billingRepositoryProvider selects mock and live implementations', () {
      final mock = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.mock),
        ],
      );
      addTearDown(mock.dispose);
      expect(
        mock.read(billingRepositoryProvider),
        isA<MockBillingRepository>(),
      );
      final live = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.live),
        ],
      );
      addTearDown(live.dispose);
      expect(live.read(billingRepositoryProvider), isA<ApiBillingRepository>());
    });
  });
}
