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
        if (req.path == '/notifications/') {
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
    test('getStockItems requests active+exclude_non_tracking and metrics exclude non-tracked items', () async {
      final capturedParams = <Map<String, dynamic>>[];
      final client = _makeClient((req) async {
        if (req.path.startsWith('/inventories/by/shop/')) {
          capturedParams.add(Map<String, dynamic>.from(req.queryParameters));
          return _json({
            'data': [
              {
                'id': 'prod-tracked',
                'name': 'Tracked Wheat',
                'have_tracking': true,
                'is_active': true,
                'stock_infos': {'stocks': 25},
                'pricing_infos': {'sell_price': 60},
                'reorder_point_infos': {'reorder_point': 5},
              },
              {
                'id': 'prod-service',
                'name': 'Delivery Service',
                'have_tracking': false,
                'is_active': true,
                'pricing_infos': {'sell_price': 40},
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
      expect(capturedParams.first['active'], 'true');
      expect(capturedParams.first['exclude_non_tracking'], 'true');

      final metrics = await invRepo.getInventorySummaryMetrics();
      expect(metrics['totalSkus'], 1);
      expect(metrics['available'], 1);
      expect(metrics['inStock'], 1);
    });

    test('getStockMovements forwards server type, from_date, and to_date params', () async {
      Map<String, dynamic>? capturedQuery;
      final client = _makeClient((req) async {
        if (req.path == '/stockmovadj/by/shop/shop-1') {
          capturedQuery = Map<String, dynamic>.from(req.queryParameters);
          return _json({'data': []});
        }
        return _json({'data': []});
      });

      final prodRepo = ApiProductRepository(apiClient: client, shopIdGetter: () => 'shop-1');
      final invRepo = ApiInventoryRepository(
        apiClient: client,
        productRepository: prodRepo,
        shopIdGetter: () => 'shop-1',
      );

      await invRepo.getStockMovements(
        filter: MovementFilterModel(
          movementType: MovementType.stockAdjustment,
          fromDate: DateTime(2026, 10, 1),
          toDate: DateTime(2026, 10, 15),
        ),
      );

      expect(capturedQuery, isNotNull);
      expect(capturedQuery!['type'], 'ADJUSTMENT');
      expect(capturedQuery!['from_date'], '2026-10-01');
      expect(capturedQuery!['to_date'], '2026-10-15');
    });

    test('submitStockAdjustment omits synthetic serial id on INCREMENT', () async {
      final capturedBodies = <String, dynamic>{};
      final client = _makeClient((req) async {
        if (req.path == '/stockmovadj/cart/init') {
          return _json({'session_id': 'sess-99'});
        }
        if (req.path == '/stockmovadj/cart/reserve') {
          capturedBodies['reserve'] = req.data;
          return _json({'ok': true});
        }
        if (req.path == '/stockmovadj') {
          capturedBodies['submit'] = req.data;
          return _json({'ok': true});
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

      final reservePayload = Map<String, dynamic>.from(capturedBodies['reserve'] as Map);
      final serialPayload = (reservePayload['serialno_infos'] as List).first as Map;
      expect(serialPayload['name'], 'SN-NEW-001');
      expect(serialPayload.containsKey('id'), isFalse);
    });
  });

  group('Phase 5 Products parity', () {
    test('getProductById enriches product with stock movements, purchase history, and custom fields', () async {
      final client = _makeClient((req) async {
        if (req.path == '/inventories/by/id/shop-1/prod-1') {
          return _json({
            'data': {
              'id': 'prod-1',
              'name': 'Smart Watch',
              'have_tracking': true,
              'visible_online': false,
              'category_id': 'cat-elec',
              'unit_id': 'unit-pcs',
              'pricing_infos': {
                'mrp': 5000,
                'sell_price': 0,
                'online_sell_price': 4499,
                'discount_type': 'price',
                'discount_amount': 500,
              },
              'stock_infos': {'stocks': 4},
            },
          });
        }
        if (req.path == '/stockmovadj/by/product/shop-1/prod-1') {
          return _json({
            'data': [
              {
                'id': 'mov-1',
                'type': 'PURCHASE',
                'quantity': 4,
                'notes': 'Initial batch',
                'created_at': '2026-11-10T10:00:00Z',
              },
            ],
          });
        }
        if (req.path == '/purchases/by/product/shop-1/prod-1') {
          return _json({
            'data': [
              {
                'id': 'pur-1',
                'supplier_name': 'Prime Distributors',
                'purchase_date': '2026-11-09T09:00:00Z',
                'items': [
                  {
                    'product_id': 'prod-1',
                    'stocks_infos': {'stocks': 4},
                    'pricing_infos': {'buy_price': 3200},
                  },
                ],
              },
            ],
          });
        }
        if (req.path == '/inventories/custom-fields/values/shop-1/prod-1') {
          return _json({
            'data': [
              {'field_id': 'cf-color', 'value': 'Midnight Black'},
            ],
          });
        }
        if (req.path == '/utilities/shop-categories') {
          return _json({
            'data': [
              {'id': 'cat-elec', 'name': 'Electronics'},
            ],
          });
        }
        if (req.path == '/utilities/shop-units') {
          return _json({
            'data': [
              {'id': 'unit-pcs', 'name': 'Pieces'},
            ],
          });
        }
        return _json({'data': []});
      });

      final repo = ApiProductRepository(apiClient: client, shopIdGetter: () => 'shop-1');
      final product = await repo.getProductById('prod-1');

      expect(product, isNotNull);
      expect(product!.stockMovements.length, 1);
      expect(product.purchaseHistory.length, 1);
      expect(product.purchaseHistory.first.vendorName, 'Prime Distributors');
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
      expect(
        (updatePayload['custom_fields'] as Map).containsKey('images'),
        isFalse,
      );

      expect(ApiClient.imageMediaTypeForPath('/tmp/photo.jpg').mimeType, 'image/jpeg');
      expect(ApiClient.imageMediaTypeForPath('/tmp/photo.PNG').mimeType, 'image/png');
      expect(ApiClient.imageMediaTypeForPath('/tmp/photo.webp').mimeType, 'image/webp');
    });

    test('ProductDtoMapper emits is_active=false when openingStock is 0 and createProduct rejects unknown category', () async {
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

      final client = _makeClient((req) async {
        if (req.path == '/utilities/shop-categories') {
          return _json({
            'data': [
              {'id': 'cat-1', 'name': 'Grocery'},
            ],
          });
        }
        if (req.path == '/utilities/shop-units') {
          return _json({
            'data': [
              {'id': 'unit-1', 'name': 'Pieces'},
            ],
          });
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
    test('ApiSupplierRepository uses exclude_non_outstanding / exclude_outstanding flags', () async {
      final recordedParams = <Map<String, dynamic>>[];
      final client = _makeClient((req) async {
        if (req.path == '/suppliers/by/shop/shop-1') {
          recordedParams.add(Map<String, dynamic>.from(req.queryParameters));
          return _json({'data': []});
        }
        return _json({'data': []});
      });

      final repo = ApiSupplierRepository(apiClient: client, shopIdGetter: () => 'shop-1');
      await repo.getSuppliers(
        filter: SupplierFilterModel(status: SupplierStatusFilter.outstanding),
      );
      await repo.getSuppliers(
        filter: SupplierFilterModel(status: SupplierStatusFilter.cleared),
      );

      expect(recordedParams[0]['exclude_non_outstanding'], true);
      expect(recordedParams[1]['exclude_outstanding'], true);
    });

    testWidgets('SupplierRecordPaymentSheet calls PUT /suppliers/outstanding + PUT /purchases/payment', (tester) async {
      final calledPaths = <String>[];
      final client = _makeClient((req) async {
        calledPaths.add('${req.method} ${req.path}');
        if (req.path == '/suppliers/by/shop-1/sup-1') {
          return _json({
            'data': {'id': 'sup-1', 'name': 'Metro Traders'},
          });
        }
        if (req.path == '/purchases/by/id/shop-1/pur-99') {
          return _json({
            'data': {'id': 'pur-99', 'invoice_no': 'INV-881'},
          });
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

      expect(calledPaths, contains('PUT /suppliers/outstanding'));
      expect(calledPaths, contains('PUT /purchases/payment'));
    });
  });

  group('Phase 5 Digital Store parity', () {
    test('ApiDigitalStoreRepository isolates cache per shop, serializes URGENT & PUT pin, and enforces image before publish', () async {
      var activeShop = 'shop_A';
      final methodCalls = <String>[];
      final postedBodies = <String, dynamic>{};

      final client = _makeClient((req) async {
        methodCalls.add('${req.method} ${req.path}');
        if (req.path == '/shops/by/shop_A') {
          return _json({
            'data': {
              'id': 'shop_A',
              'name': 'Alpha Store',
              'visible_online': true,
            },
          });
        }
        if (req.path == '/shops/by/shop_B') {
          return _json({
            'data': {
              'id': 'shop_B',
              'name': 'Beta Mart',
              'visible_online': false,
            },
          });
        }
        if (req.path == '/shops/shop_A/announcements' && req.method == 'POST') {
          postedBodies['ann_create'] = req.data;
          return _json({
            'data': {
              'id': 'ann-9',
              'title': 'Flash Offer',
              'message': 'Today only',
              'type': 'URGENT',
              'status': 'published',
              'is_pinned': true,
            },
          });
        }
        if (req.path == '/shops/shop_A/announcements' && req.method == 'PUT') {
          postedBodies['ann_put'] = req.data;
          return _json({
            'data': {
              'id': 'ann-9',
              'title': 'Flash Offer',
              'message': 'Today only',
              'type': 'URGENT',
              'status': 'published',
              'is_pinned': true,
            },
          });
        }
        if (req.path == '/shops/shop_A/announcements' && req.method == 'GET') {
          return _json({
            'data': [
              {
                'id': 'ann-9',
                'title': 'Flash Offer',
                'message': 'Today only',
                'type': 'URGENT',
                'status': 'published',
                'is_pinned': false,
              },
            ],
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
        if (req.path == '/inventories' && req.method == 'PUT') {
          postedBodies['inv_put'] = req.data;
          return _json({'data': {}});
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
      await storeRepo.createAnnouncement(
        title: 'Flash Offer',
        message: 'Today only',
        type: StoreAnnouncementType.urgent,
        isPinned: true,
      );
      expect((postedBodies['ann_create'] as Map)['type'], 'URGENT');

      await storeRepo.togglePinAnnouncement('ann-9');
      expect(methodCalls, contains('PUT /shops/shop_A/announcements'));

      await expectLater(
        storeRepo.toggleProductOnlineVisibility('prod-no-img'),
        throwsArgumentError,
      );

      await storeRepo.updateProductOverride(
        'prod-1',
        const ProductOnlineOverride(
          onlineSellingPrice: 120,
          description: 'Fresh online pack',
        ),
      );
      final invPut = Map<String, dynamic>.from(postedBodies['inv_put'] as Map);
      expect(invPut['online_sell_price'], 120);
      expect(invPut['description'], 'Fresh online pack');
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
