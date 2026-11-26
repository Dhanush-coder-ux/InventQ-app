import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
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
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
    ..httpClientAdapter = _FakeAdapter(handler)
    ..interceptors.add(ErrorInterceptor());

  return ApiProductRepository(
    apiClient: ApiClient(dio),
    shopIdGetter: () => shopId,
  );
}

void main() {
  group('ProductDtoMapper', () {
    test('maps nested Hyperlocal-Inventory-Service variants, batches, and serials accurately', () {
      final raw = {
        'id': 'prod_live_1',
        'name': 'iPhone 15',
        'brand': 'Apple',
        'category_id': 'cat_1',
        'unit_id': 'unit_1',
        'barcode': '890111222333',
        'gst': '18%',
        'have_tracking': true,
        'visible_online': true,
        'type_infos': {
          'has_variant': true,
          'has_batch': true,
          'has_serialno': true,
        },
        'pricing_infos': {
          'sell_price': 79900,
          'buy_price': 68000,
          'mrp': 79999,
          'discount_percent': 5,
        },
        'stock_infos': {'available_stocks': 4},
        'custom_fields': {'sku': 'APL-IP15', 'hsn': '8517'},
        'variant_infos': [
          {
            'id': 'var_1',
            'name': 'Color : Black / Storage : 128GB',
            'sku': 'APL-IP15-BLK',
            'barcode': '890111222334',
            'pricing_infos': {'sell_price': 79900, 'buy_price': 68000, 'mrp': 79999},
            'stock_infos': {'available_stocks': 4},
          },
        ],
        'batch_infos': [
          {
            'id': 'bat_1',
            'batch_name': 'LOT-2026',
            'mfg_date': '2026-01-01',
            'expiry_date': '2027-01-01',
            'stock_infos': {'physical_stocks': 4, 'available_stocks': 4},
            'pricing_infos': {'buy_price': 68000},
          },
        ],
        'serialno_infos': [
          {'id': 's1', 'name': 'IMEI-001', 'status': 'available'},
          {'id': 's2', 'name': 'IMEI-002', 'status': 'sold'},
        ],
      };

      final model = ProductDtoMapper.fromBackendJson(
        raw,
        categoryNamesById: {'cat_1': 'Smartphones'},
        unitNamesById: {'unit_1': 'Piece'},
      );

      expect(model.id, 'prod_live_1');
      expect(model.categoryName, 'Smartphones');
      expect(model.unitName, 'Piece');
      expect(model.gstRate, 18.0);
      expect(model.hsnCode, '8517');
      expect(model.sku, 'APL-IP15');
      expect(model.hasVariants, isTrue);
      expect(model.variants.single.attributes['Color'], 'Black');
      expect(model.variants.single.attributes['Storage'], '128GB');
      expect(model.batches.single.batchNumber, 'LOT-2026');
      expect(model.serials.length, 2);
      expect(model.serials[1].status, SerialStatus.sold);
      expect(model.effectiveStock, 4.0);
    });
  });

  group('ApiProductRepository', () {
    test('auto-inits empty categories/units, resolves synthetic IDs on create, filters, and deletes', () async {
      var catInited = false;
      var unitInited = false;
      Map<String, dynamic>? capturedCreate;
      Map<String, dynamic>? capturedUpdate;

      final repo = _buildRepo((options) async {
        if (options.method == 'POST' && options.path == '/utilities/shop-categories/shop_1') {
          catInited = true;
          return _json({'success': true});
        }
        if (options.method == 'GET' && options.path == '/utilities/shop-categories') {
          if (!catInited) return _json({'data': []});
          return _json({
            'data': [
              {'id': 'cat_uuid_groceries', 'name': 'Groceries'},
            ],
          });
        }
        if (options.method == 'POST' && options.path == '/utilities/shop-units/shop_1') {
          unitInited = true;
          return _json({'success': true});
        }
        if (options.method == 'GET' && options.path == '/utilities/shop-units') {
          if (!unitInited) return _json({'data': []});
          return _json({
            'data': [
              {'id': 'unit_uuid_kg', 'name': 'Kg'},
            ],
          });
        }
        if (options.method == 'POST' && options.path == '/inventories') {
          capturedCreate = Map<String, dynamic>.from(options.data as Map);
          return _json({
            'data': {
              'id': 'prod_created_1',
              ...capturedCreate!,
              'stock_infos': {'available_stocks': 25},
            },
          });
        }
        if (options.method == 'PUT' && options.path == '/inventories') {
          capturedUpdate = Map<String, dynamic>.from(options.data as Map);
          return _json({'data': capturedUpdate});
        }
        if (options.method == 'GET' && options.path == '/inventories/by/shop/shop_1') {
          return _json({
            'data': [
              {
                'id': 'prod_created_1',
                'name': 'Organic Basmati Rice',
                'brand': 'Daawat',
                'category_id': 'cat_uuid_groceries',
                'unit_id': 'unit_uuid_kg',
                'barcode': '890999888777',
                'gst': '5%',
                'pricing_infos': {'sell_price': 140, 'buy_price': 105, 'mrp': 160},
                'stock_infos': {'available_stocks': 25},
                'custom_fields': {'sku': 'RICE-1KG'},
              },
            ],
          });
        }
        if (options.method == 'POST' && options.path == '/inventories/check-name') {
          return _json({'data': {'available': false}});
        }
        if (options.method == 'DELETE' && options.path == '/inventories/shop_1/prod_created_1') {
          return _json({'success': true});
        }
        return _json({}, status: 404);
      });

      final cats = await repo.getCategories();
      final units = await repo.getUnits();
      expect(cats, ['Groceries']);
      expect(units, ['Kg']);

      final created = await repo.createProduct(
        ProductModel(
          id: '',
          name: 'Organic Basmati Rice',
          brand: 'Daawat',
          categoryId: 'cat-groceries',
          categoryName: 'Groceries',
          unitId: 'unit-kg',
          unitName: 'Kg',
          barcode: '890999888777',
          sku: 'RICE-1KG',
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
      expect(capturedCreate!['category_id'], 'cat_uuid_groceries');
      expect(capturedCreate!['unit_id'], 'unit_uuid_kg');
      expect(capturedCreate!['description'], 'Organic Basmati Rice');
      expect(capturedCreate!['stocks'], 25.0);

      final fetched = await repo.getProducts(
        filter: const ProductFilter(stockStatus: StockFilterStatus.inStock),
      );
      expect(fetched.single.name, 'Organic Basmati Rice');

      final barcodeMatch = await repo.getProductByBarcode('890999888777');
      expect(barcodeMatch?.id, 'prod_created_1');

      expect(await repo.checkSkuAvailable('RICE-1KG'), isFalse);
      expect(await repo.checkSkuAvailable('RICE-1KG', excludeProductId: 'prod_created_1'), isTrue);
      expect(await repo.checkProductNameAvailable('Organic Basmati Rice'), isFalse);

      await repo.updateProduct(created.copyWith(sellingPrice: 145));
      expect(capturedUpdate!['id'], 'prod_created_1');
      expect(capturedUpdate!['sell_price'], 145.0);

      expect(await repo.deleteProduct('prod_created_1'), isTrue);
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
