import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/products/data/mappers/product_dto_mapper.dart';
import 'package:mobile_app/features/products/data/models/product_filter.dart';
import 'package:mobile_app/features/products/data/models/product_model.dart';
import 'package:mobile_app/features/products/data/repositories/api_product_repository.dart';
import 'package:mobile_app/features/products/data/repositories/product_repository.dart';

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

ApiProductRepository _buildRepo(_Handler handler, {String? shopId = 'shop_1'}) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8080/api/v1'))
    ..httpClientAdapter = _FakeAdapter(handler)
    ..interceptors.add(ErrorInterceptor());

  return ApiProductRepository(
    apiClient: ApiClient(dio),
    shopIdGetter: () => shopId,
  );
}

const _productRecord = <String, dynamic>{
  'id': 'prod_created_1',
  'shop_id': 'shop_1',
  'name': 'Organic Basmati Rice',
  'brand': 'Daawat',
  'category': 'groceries',
  'unit': 'kg',
  'sku': 'RICE-1KG',
  'barcode': '890999888777',
  'mrp': 160.0,
  'sell_price': 140.0,
  'gst_percent': 5.0,
  'product_type': 'SIMPLE',
  'have_tracking': true,
  'is_online': false,
  'is_active': true,
  'created_at': '2026-01-01T00:00:00Z',
  'updated_at': '2026-01-01T00:00:00Z',
};

void main() {
  test('tracked-only catalog filters locally and keeps zero stock', () async {
    final repo = _buildRepo((request) async {
      if (request.path == '/products/shop/shop_1') {
        expect(request.queryParameters, {'limit': 200, 'offset': 0});
        return _json({
          'items': [
            {..._productRecord, 'is_active': false},
            {..._productRecord, 'id': 'service', 'have_tracking': false},
          ],
        });
      }
      return _json({'items': []});
    });

    final products = await repo.getProducts(
      filter: const ProductFilter(excludeNonTracking: true),
    );
    expect(products.single.id, _productRecord['id']);
    expect(products.single.effectiveStock, 0);
  });

  test('does not write custom fields when reading existing values fails', () async {
    final writes = <String>[];
    final repo = _buildRepo((request) async {
      if (request.method == 'POST') writes.add(request.path);
      if (request.path == '/custom-fields/values/product/prod_1') {
        return _json({'detail': 'Unavailable'}, status: 503);
      }
      return _json({'items': []});
    });

    await expectLater(
      repo.upsertProductCustomFieldValues('prod_1', {'note': 'new value'}),
      throwsA(isA<ApiException>().having((error) => error.statusCode, 'status', 503)),
    );
    expect(writes, isEmpty);
  });

  group('ProductDtoMapper', () {
    test('maps the flat inventq product record + inventory stock', () {
      final raw = <String, dynamic>{
        'id': 'prod_live_1',
        'name': 'iPhone 15',
        'brand': 'Apple',
        'category': 'smartphones',
        'unit': 'pcs',
        'barcode': '8901112223333',
        'sku': 'IPH-APL-ABC',
        'gst_percent': 18,
        'have_tracking': true,
        'is_online': true,
        'product_type': 'VARIANT',
        'is_batch_tracked': true,
        'is_serial_tracked': true,
        'legacy_hsn_code': '8517',
        'variants': [
          {
            'id': 'var_1',
            'name': 'Black / 128GB',
            'attributes': {'Color': 'Black', 'Storage': '128GB'},
            'variant_sku': 'IPH-APL-BLK-1',
            'variant_barcode': '8901112223344',
            'mrp': 79999,
            'sell_price': 79900,
            'buy_price': 68000,
            'rop': 2,
            'is_active': true,
          },
        ],
        'created_at': '2026-01-01T00:00:00Z',
        'updated_at': '2026-01-02T00:00:00Z',
        '_inventory_items': [
          {
            'id': 'inv_1',
            'product_id': 'prod_live_1',
            'variant_id': 'var_1',
            'stock_qty': 4,
            'available_qty': 4,
            'buy_price': 68000,
            'offline_sell_price': 79900,
            'online_sell_price': 81000,
            'offline_rop': 2,
            'storage_location': 'Rack A',
            'batches': [
              {
                'id': 'bat_1',
                'batch_name': 'LOT-2026',
                'mfg_date': '2026-01-01',
                'expiry_date': '2027-01-01',
                'qty': 4,
                'buy_price': 68000,
              },
            ],
            'serials': [
              {'id': 's1', 'serial_no': 'IMEI-001', 'status': 'available'},
              {'id': 's2', 'serial_no': 'IMEI-002', 'status': 'sold'},
            ],
          },
        ],
      };

      final model = ProductDtoMapper.fromBackendJson(
        raw,
        categoryNamesById: const {'smartphones': 'Smartphones'},
        unitNamesById: const {'pcs': 'Piece'},
      );

      expect(model.id, 'prod_live_1');
      expect(model.categoryId, 'smartphones');
      expect(model.categoryName, 'Smartphones');
      expect(model.unitName, 'Piece');
      expect(model.gstRate, 18.0);
      expect(model.hsnCode, '8517');
      expect(model.sku, 'IPH-APL-ABC');
      expect(model.onlineSellingPrice, 81000);
      expect(model.hasVariants, isTrue);
      expect(model.variants.single.attributes['Color'], 'Black');
      expect(model.variants.single.attributes['Storage'], '128GB');
      expect(model.variants.single.stock, 4);
      expect(model.batches.single.batchNumber, 'LOT-2026');
      expect(model.serials.length, 2);
      expect(model.serials[1].status, SerialStatus.sold);
      expect(model.effectiveStock, 4.0);
      expect(model.location, 'Rack A');
    });
  });

  group('ApiProductRepository', () {
    test('uses product/inventory/catalog endpoints, creates opening stock, updates and rejects delete',
        () async {
      final calls = <String>[];
      Map<String, dynamic>? capturedCreate;
      final stockInPayloads = <Map<String, dynamic>>[];
      Map<String, dynamic>? activatePayload;
      Map<String, dynamic>? capturedUpdate;

      final repo = _buildRepo((options) async {
        calls.add('${options.method} ${options.path}');
        if (options.method == 'GET' &&
            options.path == '/catalog/product-categories') {
          return _json([
            {
              'id': 'uuid-1',
              'code': 'groceries',
              'name': 'Groceries',
              'shop_category_code': 'grocery',
              'shop_id': null,
              'is_custom': false,
            },
          ]);
        }
        if (options.method == 'GET' && options.path == '/catalog/units') {
          return _json([
            {
              'code': 'kg',
              'name': 'Kilogram',
              'symbol': 'kg',
              'sub_units': [],
            },
          ]);
        }
        if (options.method == 'POST' && options.path == '/products') {
          capturedCreate = Map<String, dynamic>.from(options.data as Map);
          return _json(<String, dynamic>{..._productRecord, 'is_active': false});
        }
        if (options.method == 'POST' && options.path == '/inventory/stock-in') {
          stockInPayloads.add(Map<String, dynamic>.from(options.data as Map));
          return _json(<String, dynamic>{'id': 'inv_1', 'after_qty': 25});
        }
        if (options.method == 'POST' && options.path == '/products/activate') {
          activatePayload = Map<String, dynamic>.from(options.data as Map);
          return _json(<String, dynamic>{'activated': true});
        }
        if (options.method == 'GET' && options.path == '/products/shop/shop_1') {
          return _json(<String, dynamic>{
            'shop_id': 'shop_1',
            'count': 1,
            'items': [_productRecord],
          });
        }
        if (options.method == 'GET' && options.path == '/inventory/shop/shop_1') {
          return _json(<String, dynamic>{
            'shop_id': 'shop_1',
            'count': 1,
            'items': [
              {
                'id': 'inv_1',
                'product_id': 'prod_created_1',
                'stock_qty': 25,
                'available_qty': 25,
                'buy_price': 105,
                'offline_sell_price': 140,
                'online_sell_price': 140,
                'offline_rop': 5,
                'storage_location': 'Main Rack',
              },
            ],
          });
        }
        if (options.method == 'GET' &&
            options.path == '/products/prod_created_1') {
          return _json(_productRecord);
        }
        if (options.method == 'DELETE' &&
            options.path == '/products/prod_created_1') {
          return _json(<String, dynamic>{'deleted': true});
        }
        if (options.method == 'GET' &&
            options.path == '/inventory/product/prod_created_1') {
          return _json(<String, dynamic>{
            'shop_id': 'shop_1',
            'product_id': 'prod_created_1',
            'inventory': {
              'id': 'inv_1',
              'product_id': 'prod_created_1',
              'stock_qty': 25,
              'available_qty': 25,
              'offline_sell_price': 140,
            },
          });
        }
        if (options.method == 'GET' &&
            options.path == '/stock-movements/shop/shop_1') {
          return _json(<String, dynamic>{
            'shop_id': 'shop_1',
            'count': 1,
            'items': [
              {
                'id': 'mov_1',
                'ui_id': 'STK-001',
                'product_id': 'prod_created_1',
                'source_type': 'OPENING_STOCK',
                'change_qty': 25,
                'before_qty': 0,
                'after_qty': 25,
                'reason': 'Opening stock',
                'created_at': '2026-01-01T00:00:00Z',
              },
            ],
          });
        }
        if (options.method == 'GET' &&
            options.path == '/custom-fields/values/product/prod_created_1') {
          return _json(<String, dynamic>{'values': <String, dynamic>{}});
        }
        if (options.method == 'GET' &&
            options.path == '/custom-fields/definitions/shop/shop_1') {
          return _json(<String, dynamic>{
            'shop_id': 'shop_1',
            'count': 0,
            'items': [],
          });
        }
        if (options.method == 'GET' && options.path == '/products/search') {
          return _json(<String, dynamic>{
            'shop_id': 'shop_1',
            'count': 1,
            'items': [_productRecord],
          });
        }
        if (options.method == 'PATCH' &&
            options.path == '/products/prod_created_1') {
          capturedUpdate = Map<String, dynamic>.from(options.data as Map);
          return _json(<String, dynamic>{
            ..._productRecord,
            'sell_price': capturedUpdate!['sell_price'],
          });
        }
        return _json({}, status: 404);
      });

      final cats = await repo.getCategories();
      final units = await repo.getUnits();
      expect(cats, ['Groceries']);
      expect(units, ['Kilogram']);

      final created = await repo.createProduct(
        ProductModel(
          id: '',
          name: 'Organic Basmati Rice',
          brand: 'Daawat',
          categoryId: 'groceries',
          categoryName: 'Groceries',
          unitId: 'kg',
          unitName: 'Kilogram',
          barcode: '',
          sku: '',
          sellingPrice: 140,
          costPrice: 105,
          mrp: 160,
          gstRate: 5,
          openingStock: 25,
          currentStock: 25,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
        ),
      );

      expect(created.id, 'prod_created_1');
      expect(capturedCreate!['category'], 'groceries');
      expect(capturedCreate!['unit'], 'kg');
      expect(capturedCreate!['product_type'], 'SIMPLE');
      expect(capturedCreate!['mrp'], 160.0);
      expect(capturedCreate!['gst_percent'], 5.0);
      expect(capturedCreate!.containsKey('stocks'), isFalse);
      expect(capturedCreate!.containsKey('buy_price'), isFalse);

      expect(stockInPayloads.single['product_id'], 'prod_created_1');
      expect(stockInPayloads.single['qty'], 25);
      expect(stockInPayloads.single['source_type'], 'OPENING_STOCK');
      expect(activatePayload?['product_id'], 'prod_created_1');

      final fetched = await repo.getProducts(
        filter: const ProductFilter(stockStatus: StockFilterStatus.inStock),
      );
      expect(fetched.single.name, 'Organic Basmati Rice');
      expect(fetched.single.currentStock, 25);

      final barcodeMatch = await repo.getProductByBarcode('890999888777');
      expect(barcodeMatch?.id, 'prod_created_1');

      expect(await repo.checkSkuAvailable('RICE-1KG'), isFalse);
      expect(
        await repo.checkSkuAvailable('RICE-1KG', excludeProductId: 'prod_created_1'),
        isTrue,
      );
      expect(await repo.checkProductNameAvailable('Organic Basmati Rice'), isFalse);

      await repo.updateProduct(created.copyWith(sellingPrice: 145));
      expect(capturedUpdate!['sell_price'], 145.0);

      expect(await repo.deleteProduct('prod_created_1'), isTrue);
      expect(calls, contains('PATCH /products/prod_created_1'));
      expect(calls, contains('DELETE /products/prod_created_1'));
      expect(calls, isNot(contains('DELETE /inventory/shop_1/prod_created_1')));
    });

    test('productRepositoryProvider switches cleanly between mock and live mode', () {
      final mockContainer = ProviderContainer();
      addTearDown(mockContainer.dispose);
      expect(mockContainer.read(productRepositoryProvider), isNot(isA<ApiProductRepository>()));

      final liveContainer = ProviderContainer(
        overrides: [appDataModeProvider.overrideWith((_) => DataSourceMode.live)],
      );
      addTearDown(liveContainer.dispose);
      expect(liveContainer.read(productRepositoryProvider), isA<ApiProductRepository>());
    });
  });
}
