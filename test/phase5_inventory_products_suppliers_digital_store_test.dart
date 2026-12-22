import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/digital_store/data/models/digital_store_model.dart';
import 'package:mobile_app/features/digital_store/data/providers/digital_store_providers.dart';
import 'package:mobile_app/features/digital_store/data/repositories/api_digital_store_repository.dart';
import 'package:mobile_app/features/digital_store/presentation/screens/digital_store_screen.dart';
import 'package:mobile_app/features/digital_store/presentation/screens/setup_digital_store_screen.dart';
import 'package:mobile_app/features/inventory/data/models/inventory_filter_model.dart';
import 'package:mobile_app/features/inventory/data/models/stock_adjustment_model.dart';
import 'package:mobile_app/features/inventory/data/models/stock_movement_model.dart';
import 'package:mobile_app/features/inventory/data/repositories/api_inventory_repository.dart';
import 'package:mobile_app/features/notifications/data/repositories/notification_repository.dart';
import 'package:mobile_app/features/products/data/mappers/product_dto_mapper.dart';
import 'package:mobile_app/features/products/data/models/product_model.dart';
import 'package:mobile_app/features/products/data/repositories/api_product_repository.dart';
import 'package:mobile_app/features/purchases/data/models/purchase_model.dart';
import 'package:mobile_app/features/purchases/data/providers/purchase_providers.dart';
import 'package:mobile_app/features/purchases/data/repositories/api_purchase_repository.dart';
import 'package:mobile_app/features/purchases/data/repositories/purchase_repository.dart';
import 'package:mobile_app/features/suppliers/data/models/supplier_model.dart';
import 'package:mobile_app/features/suppliers/data/repositories/api_supplier_repository.dart';
import 'package:mobile_app/features/suppliers/data/repositories/supplier_repository.dart';
import 'package:mobile_app/features/suppliers/presentation/widgets/supplier_record_payment_sheet.dart';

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

ApiClient _makeClient(_Handler handler) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
    ..httpClientAdapter = _FakeAdapter(handler)
    ..interceptors.add(ErrorInterceptor());
  return ApiClient(dio);
}

void main() {
  group('Phase 5 Notifications parity', () {
    test('production delivers non-digital-store notifications via REST and WebSocket', () async {
      final client = _makeClient((req) async {
        if (req.path.startsWith('/notifications/shop/')) {
          return _json({
            'data': [
              {
                'id': 'notif-low-stock',
                'title': 'Low Stock Alert',
                'message': 'Basmati Rice is below reorder level.',
                'type': 'warning',
                'is_read': false,
              },
              {
                'id': 'notif-online-order',
                'title': 'New Online Order',
                'message': 'Order #1024 placed.',
                'type': 'info',
                'is_read': false,
              },
            ],
          });
        }
        return _json({'data': {}});
      });

      final repo = ApiNotificationRepository(
        apiClient: client,
        apiConfig: const ApiConfig(
          environment: AppEnvironment.production,
          gatewayBaseUrl: 'http://127.0.0.1:8000/api',
        ),
      );

      final items = await repo.getNotifications(userId: 'usr-1', shopId: 'shop-1');
      expect(items.length, 2);
      expect(items.map((e) => e.id), containsAll(['notif-low-stock', 'notif-online-order']));

      final wsItem = repo.parseIncomingSocketMessage(
        jsonEncode({
          'id': 'ws-1',
          'title': 'Payment Received',
          'message': '₹500 collected via UPI',
          'type': 'success',
        }),
      );
      expect(wsItem, isNotNull);
      expect(wsItem!.title, 'Payment Received');
    });
  });

  group('Phase 5 Inventory & Stock Adjustment parity', () {
    test('getStockItems keeps only tracked products and metrics exclude non-tracked items', () async {
      final capturedParams = <Map<String, dynamic>>[];
      final client = _makeClient((req) async {
        if (req.path == '/catalog/product-categories') return _json([]);
        if (req.path == '/catalog/units') return _json([]);
        if (req.path.startsWith('/products/shop/')) {
          capturedParams.add(Map<String, dynamic>.from(req.queryParameters));
          return _json({
            'shop_id': 'shop-1',
            'count': 2,
            'items': [
              {
                'id': 'prod-tracked',
                'name': 'Tracked Wheat',
                'category': 'grocery',
                'unit': 'kg',
                'mrp': 80,
                'sell_price': 60,
                'gst_percent': 5,
                'have_tracking': true,
                'is_active': true,
                'product_type': 'SIMPLE',
              },
              {
                'id': 'prod-service',
                'name': 'Delivery Service',
                'category': 'grocery',
                'unit': 'kg',
                'mrp': 40,
                'sell_price': 40,
                'gst_percent': 18,
                'have_tracking': false,
                'is_active': true,
                'product_type': 'SIMPLE',
              },
            ],
          });
        }
        if (req.path.startsWith('/inventory/shop/')) {
          return _json({
            'shop_id': 'shop-1',
            'count': 1,
            'items': [
              {
                'id': 'inv-1',
                'product_id': 'prod-tracked',
                'stock_qty': 25,
                'available_qty': 25,
                'offline_rop': 5,
                'offline_sell_price': 60,
                'buy_price': 45,
              },
            ],
          });
        }
        return _json({'data': []});
      });

      final prodRepo = ApiProductRepository(apiClient: client, shopIdGetter: () => 'shop-1');
      final invRepo = ApiInventoryRepository(
        apiClient: client,
        productRepository: prodRepo,
        shopIdGetter: () => 'shop-1',
      );

      final items = await invRepo.getStockItems();
      expect(items.length, 1);
      expect(items.first.id, 'prod-tracked');
      expect(capturedParams.first['limit'], 200);
      expect(capturedParams.first['offset'], 0);

      final metrics = await invRepo.getInventorySummaryMetrics();
      expect(metrics['totalSkus'], 1);
      expect(metrics['available'], 1);
      expect(metrics['inStock'], 1);
    });

    test('getStockMovements lists the shop ledger and filters client-side', () async {
      Map<String, dynamic>? capturedQuery;
      final client = _makeClient((req) async {
        if (req.path == '/catalog/product-categories') return _json([]);
        if (req.path == '/catalog/units') return _json([]);
        if (req.path == '/products/shop/shop-1') {
          return _json({'shop_id': 'shop-1', 'count': 0, 'items': []});
        }
        if (req.path == '/inventory/shop/shop-1') {
          return _json({'shop_id': 'shop-1', 'count': 0, 'items': []});
        }
        if (req.path == '/stock-movements/shop/shop-1') {
          capturedQuery = Map<String, dynamic>.from(req.queryParameters);
          return _json({
            'shop_id': 'shop-1',
            'count': 2,
            'items': [
              {
                'id': 'm1',
                'ui_id': 'STK-1',
                'product_id': 'p1',
                'source_type': 'ADJUSTMENT',
                'change_qty': -2,
                'before_qty': 5,
                'after_qty': 3,
                'reason': 'Damage',
                'created_at': '2026-10-10T10:00:00Z',
              },
              {
                'id': 'm2',
                'ui_id': 'STK-2',
                'product_id': 'p1',
                'source_type': 'PURCHASE',
                'change_qty': 10,
                'before_qty': 0,
                'after_qty': 10,
                'reason': 'GRN',
                'created_at': '2026-10-20T10:00:00Z',
              },
            ],
          });
        }
        return _json({'data': []});
      });

      final prodRepo = ApiProductRepository(apiClient: client, shopIdGetter: () => 'shop-1');
      final invRepo = ApiInventoryRepository(
        apiClient: client,
        productRepository: prodRepo,
        shopIdGetter: () => 'shop-1',
      );

      final list = await invRepo.getStockMovements(
        filter: MovementFilterModel(
          movementType: MovementType.stockAdjustment,
          fromDate: DateTime(2026, 10, 1),
          toDate: DateTime(2026, 10, 15),
        ),
      );

      expect(capturedQuery, isNotNull);
      expect(capturedQuery!['limit'], 200);
      expect(capturedQuery!['offset'], 0);
      expect(capturedQuery!.containsKey('type'), isFalse);
      expect(capturedQuery!.containsKey('from_date'), isFalse);
      expect(capturedQuery!.containsKey('to_date'), isFalse);
      expect(list.length, 1);
      expect(list.single.type, MovementType.stockAdjustment);
    });

    test('submitStockAdjustment posts signed delta and reason to /stock-movements/adjust', () async {
      final capturedBodies = <Map<String, dynamic>>[];
      final idemHeaders = <String?>[];
      final client = _makeClient((req) async {
        if (req.path == '/stock-movements/adjust') {
          capturedBodies.add(Map<String, dynamic>.from(req.data as Map));
          idemHeaders.add(req.headers['X-Idempotency-Key']?.toString());
          return _json({'id': 'mv-1', 'change_qty': 1});
        }
        return _json({'data': []});
      });

      final prodRepo = ApiProductRepository(apiClient: client, shopIdGetter: () => 'shop-1');
      final invRepo = ApiInventoryRepository(
        apiClient: client,
        productRepository: prodRepo,
        shopIdGetter: () => 'shop-1',
      );

      await invRepo.submitStockAdjustment(
        StockAdjustmentSubmission(
          id: 'adj-sub-1',
          date: DateTime(2026, 11, 20),
          notes: 'Audit add',
          items: const [
            StockAdjustmentItem(
              productId: 'prod-ser-1',
              productName: 'Router X1',
              type: StockAdjustmentType.increment,
              quantity: 1,
              reason: StockAdjustmentReason.stockCorrection,
              currentStock: 0,
              serialNumbers: ['SN-NEW-001'],
            ),
          ],
        ),
      );

      final body = capturedBodies.single;
      expect(body['product_id'], 'prod-ser-1');
      expect(body['delta_qty'], 1);
      expect(body['reason'], contains('Stock Correction'));
      expect(body.containsKey('serialno_infos'), isFalse);
      expect(body.containsKey('batch_id'), isFalse);
      expect(idemHeaders.single, isNotNull);
      expect(idemHeaders.single, isNotEmpty);
    });
  });

  group('Phase 5 Products parity', () {
    test('getProductById enriches product with stock movements and custom fields', () async {
      final client = _makeClient((req) async {
        if (req.path == '/catalog/product-categories') {
          return _json([
            {
              'id': 'cat-uuid-elec',
              'code': 'electronics',
              'name': 'Electronics',
              'shop_category_code': 'electronics',
              'shop_id': null,
              'is_custom': false,
            },
          ]);
        }
        if (req.path == '/catalog/units') {
          return _json([
            {'code': 'pcs', 'name': 'Pieces', 'symbol': 'pcs', 'sub_units': []},
          ]);
        }
        if (req.path == '/products/prod-1') {
          return _json({
            'id': 'prod-1',
            'name': 'Smart Watch',
            'brand': 'Acme',
            'category': 'electronics',
            'unit': 'pcs',
            'mrp': 5000,
            'have_tracking': true,
            'is_online': false,
            'gst_percent': 18,
            'discount_type': 'AMOUNT',
            'discount_value': 500,
            'product_type': 'SIMPLE',
          });
        }
        if (req.path == '/inventory/product/prod-1') {
          return _json({
            'shop_id': 'shop-1',
            'product_id': 'prod-1',
            'inventory': {
              'id': 'inv-1',
              'product_id': 'prod-1',
              'stock_qty': 4,
              'available_qty': 4,
              'offline_sell_price': 4499,
              'online_sell_price': 4499,
              'buy_price': 3200,
            },
          });
        }
        if (req.path == '/stock-movements/shop/shop-1') {
          return _json({
            'shop_id': 'shop-1',
            'count': 1,
            'items': [
              {
                'id': 'mov-1',
                'ui_id': 'STK-1',
                'product_id': 'prod-1',
                'source_type': 'PURCHASE',
                'change_qty': 4,
                'before_qty': 0,
                'after_qty': 4,
                'reason': 'Initial batch',
                'created_at': '2026-11-10T10:00:00Z',
              },
            ],
          });
        }
        if (req.path == '/custom-fields/values/product/prod-1') {
          return _json({
            'shop_id': 'shop-1',
            'entity_type': 'product',
            'entity_id': 'prod-1',
            'values': {'color': 'Midnight Black'},
          });
        }
        if (req.path == '/custom-fields/definitions/shop/shop-1') {
          return _json({
            'shop_id': 'shop-1',
            'count': 1,
            'items': [
              {
                'id': 'cf-color',
                'field_name': 'Color',
                'field_key': 'color',
                'data_type': 'TEXT',
                'is_required': false,
                'visible_online': false,
                'options': [],
                'is_active': true,
              },
            ],
          });
        }
        return _json({'data': []});
      });

      final repo = ApiProductRepository(apiClient: client, shopIdGetter: () => 'shop-1');
      final product = await repo.getProductById('prod-1');

      expect(product, isNotNull);
      expect(product!.stockMovements.length, 1);
      expect(product.purchaseHistory, isEmpty);
      expect(product.customFieldValues['cf-color'], 'Midnight Black');
      expect(product.discountType, 'price');
      expect(product.discountAmount, 500);
      expect(product.onlineSellingPrice, 4499);
    });

    test('ProductDtoMapper parses List image_url cleanly and imageMediaTypeForPath resolves MIME types', () {
      final parsed = ProductDtoMapper.fromBackendJson({
        'id': 'prod-img-1',
        'name': 'Olive Oil',
        'image_url': [
          'https://cdn.example.com/a.jpg',
          'https://cdn.example.com/b.png',
        ],
        'pricing_infos': {'sell_price': 250},
      });
      expect(parsed.imageUrls, [
        'https://cdn.example.com/a.jpg',
        'https://cdn.example.com/b.png',
      ]);

      final updatePayload = ProductDtoMapper.toUpdatePayload(
        parsed,
        shopId: 'shop-1',
        categoryId: 'cat-1',
        unitId: 'unit-1',
      );
      expect(updatePayload['sell_price'], 250.0);
      expect(updatePayload.containsKey('custom_fields'), isFalse);

      expect(ApiClient.imageMediaTypeForPath('/tmp/photo.jpg').mimeType, 'image/jpeg');
      expect(ApiClient.imageMediaTypeForPath('/tmp/photo.PNG').mimeType, 'image/png');
      expect(ApiClient.imageMediaTypeForPath('/tmp/photo.webp').mimeType, 'image/webp');
    });

    test('ProductDtoMapper emits is_active=false when tracked and createProduct rejects unknown category', () async {
      final now = DateTime(2026, 11, 1);
      final draftZeroStock = ProductModel(
        id: 'new',
        name: 'Draft Item',
        brand: 'Generic',
        barcode: '123456',
        sku: 'DRF-1',
        categoryId: '',
        categoryName: 'UnknownCat',
        unitId: '',
        unitName: 'Pieces',
        sellingPrice: 0,
        costPrice: 100,
        trackStock: true,
        openingStock: 0,
        createdAt: now,
        updatedAt: now,
      );
      final payload = ProductDtoMapper.toCreatePayload(
        draftZeroStock,
        shopId: 'shop-1',
        categoryId: 'cat-1',
        unitId: 'unit-1',
      );
      expect(payload['is_active'], isFalse);
      expect(payload['product_type'], 'SIMPLE');

      final client = _makeClient((req) async {
        if (req.path == '/catalog/product-categories') {
          return _json([
            {
              'id': 'cat-uuid-1',
              'code': 'cat-1',
              'name': 'Grocery',
              'shop_category_code': 'grocery',
              'shop_id': null,
              'is_custom': false,
            },
          ]);
        }
        if (req.path == '/catalog/units') {
          return _json([
            {'code': 'unit-1', 'name': 'Pieces', 'symbol': 'pcs', 'sub_units': []},
          ]);
        }
        return _json({'data': []});
      });
      final repo = ApiProductRepository(apiClient: client, shopIdGetter: () => 'shop-1');
      await expectLater(
        () => repo.createProduct(draftZeroStock),
        throwsA(isA<ValidationException>()),
      );
    });
  });

  group('Phase 5 Suppliers parity', () {
    test('ApiSupplierRepository lists shop suppliers and filters outstanding/cleared client-side', () async {
      final recordedPaths = <String>[];
      final client = _makeClient((req) async {
        recordedPaths.add('${req.method} ${req.path}');
        if (req.path == '/suppliers/shop/shop-1') {
          return _json({
            'shop_id': 'shop-1',
            'count': 2,
            'items': [
              {
                'id': 'sup-1',
                'name': 'Metro Traders',
                'city': 'Chennai',
                'category': 'Distributor',
                'phone': '9999999999',
              },
              {
                'id': 'sup-2',
                'name': 'Clear Co',
                'city': 'Chennai',
                'category': 'Vendor',
                'phone': '8888888888',
              },
            ],
          });
        }
        if (req.path == '/purchases/shop/shop-1') {
          return _json({
            'items': [
              {
                'id': 'p1',
                'supplier_id': 'sup-1',
                'status': 'COMPLETED',
                'grand_total': 1000,
                'paid_amount': 400,
                'remaining_amount': 600,
              },
            ],
          });
        }
        return _json({'data': []});
      });

      final repo = ApiSupplierRepository(apiClient: client, shopIdGetter: () => 'shop-1');
      final outstanding = await repo.getSuppliers(
        filter: const SupplierFilterModel(status: SupplierStatusFilter.outstanding),
      );
      expect(outstanding.map((e) => e.id).toList(), ['sup-1']);
      final cleared = await repo.getSuppliers(
        filter: const SupplierFilterModel(status: SupplierStatusFilter.cleared),
      );
      expect(cleared.map((e) => e.id).toList(), ['sup-2']);

      expect(recordedPaths, contains('GET /suppliers/shop/shop-1'));
      expect(recordedPaths, isNot(contains('GET /suppliers/by/shop/shop-1')));
    });

    testWidgets('SupplierRecordPaymentSheet clears the invoice outstanding via the Purchase Service', (tester) async {
      final calledPaths = <String>[];
      Map<String, dynamic>? clearPayload;
      final client = _makeClient((req) async {
        calledPaths.add('${req.method} ${req.path}');
        if (req.path == '/suppliers/shop-1') {
          return _json({
            'items': [
              {'id': 'sup-1', 'name': 'Metro Traders', 'city': 'Chennai'},
            ],
          });
        }
        if (req.path == '/products/shop-1') {
          return _json({'items': []});
        }
        if (req.path == '/purchases/pur-99') {
          return _json({
            'id': 'pur-99',
            'ui_id': 'PUR-0099',
            'shop_id': 'shop-1',
            'supplier_id': 'sup-1',
            'invoice_no': 'INV-881',
            'invoice_date': '2026-11-15',
            'grand_total': 1000,
            'paid_amount': 400,
            'remaining_amount': 600,
            'payment_status': 'PARTIAL',
            'status': 'COMPLETED',
            'items': [
              {
                'id': 'pi-1',
                'product_id': 'prod-1',
                'qty': 1,
                'buy_price': 900,
                'offline_sell_price': 1000,
                'gst_percent': 0,
              },
            ],
          });
        }
        if (req.method == 'POST' &&
            req.path == '/purchases/pur-99/clear-outstanding') {
          clearPayload = Map<String, dynamic>.from(req.data as Map);
          return _json({'id': 'ph-1'});
        }
        return _json({'data': {}});
      });

      final supplierRepo = ApiSupplierRepository(apiClient: client, shopIdGetter: () => 'shop-1');
      final purchaseRepo = ApiPurchaseRepository(apiClient: client, shopIdGetter: () => 'shop-1');

      final purDate = DateTime(2026, 11, 15);
      final pendingPurchase = PurchaseModel(
        id: 'pur-99',
        uiId: 'PUR-0099',
        invoiceNo: 'INV-881',
        supplierId: 'sup-1',
        supplierName: 'Metro Traders',
        purchaseDate: purDate,
        subtotal: 1000,
        totalGst: 0,
        grandTotal: 1000,
        paidAmount: 400,
        paymentStatus: PurchasePaymentStatus.partial,
        status: PurchaseStatus.completed,
        items: const [],
        createdAt: purDate,
        updatedAt: purDate,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supplierRepositoryProvider.overrideWithValue(supplierRepo),
            purchaseRepositoryProvider.overrideWithValue(purchaseRepo),
            purchasesBySupplierProvider('sup-1')
                .overrideWith((_) async => [pendingPurchase]),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SupplierRecordPaymentSheet(
                supplierId: 'sup-1',
                supplierName: 'Metro Traders',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '250');
      await tester.ensureVisible(find.text('Confirm Payment'));
      await tester.tap(find.text('Confirm Payment'));
      await tester.pumpAndSettle();

      expect(calledPaths, contains('POST /purchases/pur-99/clear-outstanding'));
      expect(calledPaths, isNot(contains('PUT /suppliers/outstanding')));
      expect(clearPayload?['amount'], 250.0);
    });
  });

  group('Phase 5 Digital Store parity', () {
    test('ApiDigitalStoreRepository isolates cache per shop, uses new announcement routes, and enforces image before publish', () async {
      var activeShop = 'shop_A';
      final methodCalls = <String>[];
      final postedBodies = <String, dynamic>{};

      final client = _makeClient((req) async {
        methodCalls.add('${req.method} ${req.path}');
        if (req.path == '/shops/shop_A/with-digital') {
          return _json({
            'id': 'shop_A',
            'name': 'Alpha Store',
            'has_digital_store': true,
            'digital_store': {
              'store_slug': 'alpha-store',
              'store_name': 'Alpha Store',
              'is_active': true,
            },
          });
        }
        if (req.path == '/shops/shop_B/with-digital') {
          return _json({'id': 'shop_B', 'name': 'Beta Mart'});
        }
        if (req.path == '/shops/shop_A/announcements' && req.method == 'POST') {
          postedBodies['ann_create'] = req.data;
          return _json({
            'id': 'ann-9',
            'title': 'Flash Offer',
            'message': 'Today only',
            'is_pinned': true,
            'is_active': true,
            'created_at': '2026-02-18T10:00:00Z',
          });
        }
        if (req.path == '/shops/shop_A/announcements' && req.method == 'GET') {
          return _json({
            'shop_id': 'shop_A',
            'count': 1,
            'announcements': [
              {
                'id': 'ann-9',
                'title': 'Flash Offer',
                'message': 'Today only',
                'is_pinned': false,
                'is_active': true,
                'created_at': '2026-02-18T10:00:00Z',
              },
            ],
          });
        }
        if (req.path == '/shops/shop_A/announcements/ann-9' &&
            req.method == 'PATCH') {
          postedBodies['ann_patch'] = req.data;
          return _json({
            'id': 'ann-9',
            'title': 'Flash Offer',
            'message': 'Today only',
            'is_pinned': true,
            'is_active': true,
            'created_at': '2026-02-18T10:00:00Z',
          });
        }
        if (req.path == '/inventories/by/id/shop_A/prod-no-img') {
          return _json({
            'data': {
              'id': 'prod-no-img',
              'name': 'No Image Product',
              'visible_online': false,
              'images': [],
              'pricing_infos': {'sell_price': 100},
            },
          });
        }
        if (req.path == '/products/prod-1' && req.method == 'PATCH') {
          postedBodies['prod_patch'] = req.data;
          return _json({});
        }
        return _json({'data': []});
      });

      final prodRepo = ApiProductRepository(apiClient: client, shopIdGetter: () => activeShop);
      final storeRepo = ApiDigitalStoreRepository(
        apiClient: client,
        productRepository: prodRepo,
        shopIdGetter: () => activeShop,
      );

      final shopA = await storeRepo.getStoreProfile();
      expect(shopA.name, 'Alpha Store');
      expect(shopA.needsSetup, isFalse);

      activeShop = 'shop_B';
      final shopB = await storeRepo.getStoreProfile();
      expect(shopB.name, 'Beta Mart');
      expect(shopB.needsSetup, isTrue);

      activeShop = 'shop_A';
      final created = await storeRepo.createAnnouncement(
        title: 'Flash Offer',
        message: 'Today only',
        type: StoreAnnouncementType.urgent,
        isPinned: true,
      );
      expect(created.id, 'ann-9');
      final createBody = postedBodies['ann_create'] as Map;
      expect(createBody['title'], 'Flash Offer');
      expect(createBody['message'], 'Today only');
      expect(createBody['is_pinned'], isTrue);
      expect(createBody.containsKey('type'), isFalse);

      await storeRepo.togglePinAnnouncement('ann-9');
      expect(
        methodCalls,
        contains('PATCH /shops/shop_A/announcements/ann-9'),
      );
      expect((postedBodies['ann_patch'] as Map)['is_pinned'], isTrue);

      await expectLater(
        storeRepo.toggleProductOnlineVisibility('prod-no-img'),
        throwsArgumentError,
      );

      await storeRepo.updateProductOverride(
        'prod-1',
        const ProductOnlineOverride(description: 'Fresh online pack'),
      );
      final prodPatch = Map<String, dynamic>.from(postedBodies['prod_patch'] as Map);
      expect(prodPatch['description'], 'Fresh online pack');
      expect(prodPatch.containsKey('online_sell_price'), isFalse);
      expect(storeRepo.getProductOverride('prod-1').description, 'Fresh online pack');

      activeShop = 'shop_B';
      expect(storeRepo.getProductOverride('prod-1').description, isNull);
      activeShop = 'shop_A';
      expect(storeRepo.getProductOverride('prod-1').description, 'Fresh online pack');
    });

    testWidgets('SetupDigitalStoreScreen walks 5 steps cleanly', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: SetupDigitalStoreScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Digital Store Setup'), findsOneWidget);
      expect(find.text('1. Basic Details & Media'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('2. Operating Hours'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('2. Operating Hours'));
      await tester.tap(find.text('2. Operating Hours'));
      await tester.pumpAndSettle();
      expect(find.text('Mon–Fri Only'), findsOneWidget);
    });

    testWidgets('DigitalStoreScreen shows needsSetup banner when profile needs setup', (tester) async {
      final defaultProfile = DigitalStoreProfile(
        shopId: 'shop-1',
        name: 'New Mart',
        tagline: 'Fresh',
        description: 'Desc',
        address: 'Main Rd',
        contactPhone: '9876543210',
        contactEmail: 'a@b.com',
        category: 'Grocery',
        storeUrl: 'https://inventq.store/new-mart',
        needsSetup: true,
        operatingHours: const [],
        deliveryConfig: const StoreDeliveryConfig(),
        returnPolicy: StoreReturnPolicy.fromPreset(ReturnPolicyPreset.noReturns),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            digitalStoreProfileProvider.overrideWith((_) async => defaultProfile),
          ],
          child: const MaterialApp(home: DigitalStoreScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Complete your Digital Store setup to go live.'), findsOneWidget);
    });

    testWidgets('DigitalStoreScreen renders background banner image when bannerUrl is set', (tester) async {
      final withBanner = DigitalStoreProfile(
        shopId: 'shop-1',
        name: 'Banner Store',
        tagline: 'Fresh',
        description: 'Desc',
        address: 'Main Rd',
        contactPhone: '9876543210',
        contactEmail: 'a@b.com',
        category: 'Grocery',
        storeUrl: 'https://inventq.store/banner-store',
        bannerUrl: '/nonexistent/local_banner.jpg',
        operatingHours: const [],
        deliveryConfig: const StoreDeliveryConfig(),
        returnPolicy: StoreReturnPolicy.fromPreset(ReturnPolicyPreset.noReturns),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            digitalStoreProfileProvider.overrideWith((_) async => withBanner),
          ],
          child: const MaterialApp(home: DigitalStoreScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsAtLeastNWidgets(1));
      expect(find.text('Banner Store'), findsOneWidget);
    });
  });
}
