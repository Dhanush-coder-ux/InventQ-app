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
    test('loads stock items, KPI metrics, and stock movement ledger', () async {
      final repo = _buildRepo((options) async {
        if (options.path == '/catalog/product-categories') {
          return _json([
            {
              'id': 'c1',
              'code': 'groceries',
              'name': 'Groceries',
              'shop_category_code': 'grocery',
              'shop_id': null,
              'is_custom': false,
            },
          ]);
        }
        if (options.path == '/catalog/units') {
          return _json([
            {'code': 'kg', 'name': 'Kilogram', 'symbol': 'kg', 'sub_units': []},
          ]);
        }
        if (options.path == '/products/shop/shop_1') {
          return _json({
            'shop_id': 'shop_1',
            'count': 2,
            'items': [
              {
                'id': 'p1',
                'name': 'Sugar 1kg',
                'brand': 'A',
                'category': 'groceries',
                'unit': 'kg',
                'mrp': 60,
                'sell_price': 52,
                'gst_percent': 5,
                'have_tracking': true,
                'is_active': true,
                'product_type': 'SIMPLE',
                'created_at': '2026-01-01T00:00:00Z',
              },
              {
                'id': 'p2',
                'name': 'Oil 1L',
                'brand': 'B',
                'category': 'groceries',
                'unit': 'kg',
                'mrp': 170,
                'sell_price': 160,
                'gst_percent': 5,
                'have_tracking': true,
                'is_active': true,
                'product_type': 'SIMPLE',
                'created_at': '2026-01-01T00:00:00Z',
              },
            ],
          });
        }
        if (options.path == '/inventory/shop/shop_1') {
          return _json({
            'shop_id': 'shop_1',
            'count': 2,
            'items': [
              {
                'id': 'i1',
                'product_id': 'p1',
                'stock_qty': 3,
                'available_qty': 3,
                'offline_rop': 5,
                'offline_sell_price': 52,
                'buy_price': 44,
              },
              {
                'id': 'i2',
                'product_id': 'p2',
                'stock_qty': 0,
                'available_qty': 0,
                'offline_rop': 5,
                'offline_sell_price': 160,
                'buy_price': 130,
              },
            ],
          });
        }
        if (options.path == '/stock-movements/shop/shop_1') {
          return _json({
            'shop_id': 'shop_1',
            'count': 1,
            'items': [
              {
                'id': 'mov_1',
                'ui_id': 'STK-001',
                'product_id': 'p1',
                'source_type': 'ADJUSTMENT',
                'change_qty': -2,
                'before_qty': 5,
                'after_qty': 3,
                'reason': 'Damaged pack',
                'created_at': '2026-11-26T10:00:00Z',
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
      expect(movements.single.productName, 'Sugar 1kg');
    });

    test('submits stock adjustments through POST /stock-movements/adjust', () async {
      final payloads = <Map<String, dynamic>>[];
      final idemHeaders = <String?>[];

      final repo = _buildRepo((options) async {
        if (options.method == 'POST' &&
            options.path == '/stock-movements/adjust') {
          payloads.add(Map<String, dynamic>.from(options.data as Map));
          idemHeaders.add(options.headers['X-Idempotency-Key']?.toString());
          return _json({'id': 'mov_1', 'change_qty': -1});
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
              productId: 'p1',
              productName: 'Sugar',
              type: StockAdjustmentType.decrement,
              quantity: 1,
              reason: StockAdjustmentReason.damaged,
              notes: 'Broken pack',
              currentStock: 5,
            ),
            StockAdjustmentItem(
              productId: 'p2',
              productName: 'Oil',
              variantId: 'v2',
              type: StockAdjustmentType.increment,
              quantity: 5,
              reason: StockAdjustmentReason.stockCorrection,
              currentStock: 2,
            ),
          ],
        ),
      );

      expect(payloads, hasLength(2));
      expect(payloads[0]['product_id'], 'p1');
      expect(payloads[0]['delta_qty'], -1);
      expect(payloads[0]['reason'], contains('Broken pack'));
      expect(payloads[1]['product_id'], 'p2');
      expect(payloads[1]['variant_id'], 'v2');
      expect(payloads[1]['delta_qty'], 5);
      expect(idemHeaders.every((h) => h != null && h.isNotEmpty), isTrue);
    });

    test('propagates stock adjustment failure without legacy cart calls', () async {
      final calls = <String>[];

      final repo = _buildRepo((options) async {
        calls.add('${options.method} ${options.path}');
        if (options.path == '/stock-movements/adjust') {
          return _json(
            {'detail': 'Product is not active or not tracked'},
            status: 400,
          );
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

      expect(calls, ['POST /stock-movements/adjust']);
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
