import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/inventory/data/models/inventory_filter_model.dart';
import 'package:mobile_app/features/inventory/data/models/stock_adjustment_model.dart';
import 'package:mobile_app/features/inventory/data/models/stock_movement_model.dart';
import 'package:mobile_app/features/inventory/data/repositories/api_inventory_repository.dart';
import 'package:mobile_app/features/inventory/data/repositories/inventory_repository.dart';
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

ApiInventoryRepository _buildRepo(_Handler handler) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
    ..httpClientAdapter = _FakeAdapter(handler)
    ..interceptors.add(ErrorInterceptor());
  final apiClient = ApiClient(dio);
  final productRepo = ApiProductRepository(
    apiClient: apiClient,
    shopIdGetter: () => 'shop_1',
  );
  return ApiInventoryRepository(
    apiClient: apiClient,
    productRepository: productRepo,
    shopIdGetter: () => 'shop_1',
  );
}

void main() {
  group('ApiInventoryRepository', () {
    test('loads stock items, KPI metrics, and flattened StockAdjMov movements', () async {
      final repo = _buildRepo((options) async {
        if (options.path == '/utilities/shop-categories') {
          return _json({'data': [{'id': 'c1', 'name': 'Groceries'}]});
        }
        if (options.path == '/utilities/shop-units') {
          return _json({'data': [{'id': 'u1', 'name': 'Kg'}]});
        }
        if (options.path == '/inventories/by/shop/shop_1') {
          return _json({
            'data': [
              {
                'id': 'p1',
                'name': 'Sugar 1kg',
                'category_id': 'c1',
                'unit_id': 'u1',
                'pricing_infos': {'sell_price': 52, 'buy_price': 44},
                'stock_infos': {'available_stocks': 3},
                'reorder_point': 5,
              },
              {
                'id': 'p2',
                'name': 'Oil 1L',
                'category_id': 'c1',
                'unit_id': 'u1',
                'pricing_infos': {'sell_price': 160, 'buy_price': 130},
                'stock_infos': {'available_stocks': 0},
                'reorder_point': 5,
              },
            ],
          });
        }
        if (options.path == '/stockmovadj/by/shop/shop_1') {
          return _json({
            'data': [
              {
                'id': 'mov_1',
                'ui_id': 'SMV-001',
                'type': 'ADJUSTMENT',
                'description': 'Damaged pack',
                'added_by': 'Rajesh',
                'created_at': '2026-11-26T10:00:00Z',
                'items': [
                  {
                    'product_id': 'p1',
                    'name': 'Sugar 1kg',
                    'sku': 'SUG-1',
                    'type': 'DECREMENT',
                    'stock_infos': {
                      'stocks': 2,
                      'stocks_before': 5,
                      'stocks_after': 3,
                    },
                  },
                ],
              },
            ],
          });
        }
        return _json({}, status: 404);
      });

      final metrics = await repo.getInventorySummaryMetrics();
      expect(metrics['totalSkus'], 2);
      expect(metrics['lowStock'], 1);
      expect(metrics['outOfStock'], 1);

      final movements = await repo.getStockMovements(
        filter: const MovementFilterModel(direction: MovementDirection.outbound),
      );
      expect(movements.length, 1);
      expect(movements.single.type, MovementType.stockAdjustment);
      expect(movements.single.quantity, -2.0);
      expect(movements.single.stocksBefore, 5.0);
      expect(movements.single.stocksAfter, 3.0);
    });

    test('executes stock adjustment cart workflow: GET /cart/init -> POST /reserve -> POST /stockmovadj', () async {
      final calls = <String>[];
      Map<String, dynamic>? reservePayload;
      Map<String, dynamic>? commitPayload;

      final repo = _buildRepo((options) async {
        calls.add('${options.method} ${options.path}');
        if (options.path == '/stockmovadj/cart/init') {
          return _json({'session_id': 'adj_sess_1'});
        }
        if (options.path == '/inventories/by/id/shop_1/p_serial') {
          return _json({
            'data': {
              'id': 'p_serial',
              'name': 'Router',
              'pricing_infos': {'sell_price': 1500, 'buy_price': 1000},
              'stock_infos': {'available_stocks': 5},
              'serialno_infos': [
                {'id': 'ser_id_99', 'name': 'SN-99', 'status': 'available'},
              ],
            },
          });
        }
        if (options.path == '/stockmovadj/cart/reserve') {
          reservePayload = Map<String, dynamic>.from(options.data as Map);
          return _json({'success': true});
        }
        if (options.method == 'POST' && options.path == '/stockmovadj') {
          commitPayload = Map<String, dynamic>.from(options.data as Map);
          return _json({'data': {'id': 'mov_created'}});
        }
        return _json({}, status: 404);
      });

      await repo.submitStockAdjustment(
        StockAdjustmentSubmission(
          id: 'sub_1',
          date: DateTime(2026, 11, 26),
          notes: 'Audit recount',
          items: const [
            StockAdjustmentItem(
              productId: 'p_serial',
              productName: 'Router',
              type: StockAdjustmentType.decrement,
              quantity: 1,
              reason: StockAdjustmentReason.damaged,
              serialNumbers: ['SN-99'],
              currentStock: 5,
            ),
          ],
        ),
      );

      expect(
        calls,
        containsAllInOrder([
          'GET /stockmovadj/cart/init',
          'GET /inventories/by/id/shop_1/p_serial',
          'POST /stockmovadj/cart/reserve',
          'POST /stockmovadj',
        ]),
      );
      expect(reservePayload!['session_id'], 'adj_sess_1');
      expect(reservePayload!['type'], 'DECREMENT');
      expect((reservePayload!['serialno_infos'] as List).first['id'], 'ser_id_99');
      expect(commitPayload!['type'], 'ADJUSTMENT');
      expect(commitPayload!['session_id'], 'adj_sess_1');
    });

    test('cancels adjustment cart session via POST /stockmovadj/cart/cancel if reserve fails', () async {
      final calls = <String>[];

      final repo = _buildRepo((options) async {
        calls.add('${options.method} ${options.path}');
        if (options.path == '/stockmovadj/cart/init') {
          return _json({'session_id': 'adj_fail_1'});
        }
        if (options.path == '/stockmovadj/cart/reserve') {
          return _json({'detail': 'Insufficient stock'}, status: 400);
        }
        if (options.path == '/stockmovadj/cart/cancel') {
          expect((options.data as Map)['session_id'], 'adj_fail_1');
          return _json({'success': true});
        }
        return _json({}, status: 404);
      });

      await expectLater(
        () => repo.submitStockAdjustment(
          StockAdjustmentSubmission(
            id: 'sub_fail',
            date: DateTime(2026, 11, 26),
            items: const [
              StockAdjustmentItem(
                productId: 'p1',
                productName: 'Sugar',
                type: StockAdjustmentType.decrement,
                quantity: 99,
                reason: StockAdjustmentReason.lostStolen,
                currentStock: 5,
              ),
            ],
          ),
        ),
        throwsException,
      );

      expect(calls, [
        'GET /stockmovadj/cart/init',
        'POST /stockmovadj/cart/reserve',
        'POST /stockmovadj/cart/cancel',
      ]);
    });

    test('inventoryRepositoryProvider switches between mock and live implementations', () {
      final mockContainer = ProviderContainer();
      addTearDown(mockContainer.dispose);
      expect(
        mockContainer.read(inventoryRepositoryProvider),
        isNot(isA<ApiInventoryRepository>()),
      );

      final liveContainer = ProviderContainer(
        overrides: [appDataModeProvider.overrideWith((_) => DataSourceMode.live)],
      );
      addTearDown(liveContainer.dispose);
      expect(
        liveContainer.read(inventoryRepositoryProvider),
        isA<ApiInventoryRepository>(),
      );
    });
  });
}
