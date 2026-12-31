import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_app/app.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/core/router/app_router.dart';
import 'package:mobile_app/core/utils/device_file_ops.dart';
import 'package:mobile_app/core/utils/pricing_calculator.dart';
import 'package:mobile_app/core/utils/spreadsheet_codec.dart';
import 'package:mobile_app/core/widgets/excel_import_sheet.dart';
import 'package:mobile_app/features/billing/data/models/customer_model.dart'
    as billing;
import 'package:mobile_app/features/customers/data/models/customer_ledger_model.dart';
import 'package:mobile_app/features/customers/data/repositories/api_customer_repository.dart';
import 'package:mobile_app/features/customers/presentation/screens/customer_balance_summary_screen.dart';
import 'package:mobile_app/features/inventory/data/repositories/mock_inventory_repository.dart';
import 'package:mobile_app/features/notifications/data/providers/notification_providers.dart';
import 'package:mobile_app/features/notifications/data/repositories/notification_repository.dart';
import 'package:mobile_app/features/notifications/presentation/screens/notifications_screen.dart';
import 'package:mobile_app/features/orders/data/repositories/api_order_repository.dart';
import 'package:mobile_app/features/orders/presentation/screens/delivery_verify_screen.dart';
import 'package:mobile_app/features/products/data/models/product_filter.dart';
import 'package:mobile_app/features/products/data/repositories/api_product_repository.dart';
import 'package:mobile_app/features/products/presentation/widgets/product_export_sheet.dart';
import 'package:mobile_app/features/purchases/data/mappers/purchase_dto_mapper.dart';
import 'package:mobile_app/features/purchases/data/models/purchase_model.dart';
import 'package:mobile_app/features/purchases/data/repositories/api_purchase_repository.dart';
import 'package:mobile_app/features/purchases/presentation/screens/production_form_screen.dart';
import 'package:mobile_app/features/purchases/presentation/screens/purchase_order_form_screen.dart';
import 'package:mobile_app/features/purchases/presentation/screens/receive_goods_screen.dart';
import 'package:mobile_app/features/sales/data/models/sale_record_model.dart';
import 'package:mobile_app/features/sales/data/models/sales_filter_model.dart';
import 'package:mobile_app/features/sales/data/repositories/api_sales_repository.dart';
import 'package:mobile_app/features/sales/presentation/widgets/sales_export_sheet.dart';
import 'package:mobile_app/features/settings/presentation/screens/legal_document_screen.dart';
import 'package:mobile_app/features/suppliers/data/repositories/api_supplier_repository.dart';
import 'package:mobile_app/features/suppliers/presentation/screens/suppliers_screen.dart';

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

class _PollingNotificationRepo implements INotificationRepository {
  int getCount = 0;

  @override
  Future<List<AppNotificationItem>> getNotifications({
    required String userId,
    String? shopId,
    bool unreadOnly = false,
    int limit = 100,
  }) async {
    getCount++;
    return const [];
  }

  @override
  Uri buildWebSocketUri({
    required String userId,
    String? shopId,
    String? token,
  }) => Uri.parse('ws://127.0.0.1:8000/ws/notifications/$userId');

  @override
  Future<NotificationSocketSession> connectWebSocket({
    required String userId,
    String? shopId,
    String? token,
  }) async {
    throw Exception('Offline WS');
  }

  @override
  Future<void> sendNotification({
    required String title,
    required String message,
    String? userId,
    String type = 'info',
    String targetType = 'particular',
    Map<String, dynamic>? additionalMetadata,
  }) async {}

  @override
  Future<void> markAsRead(String id) async {}

  @override
  Future<void> markAllAsRead({required String userId, String? shopId}) async {}

  @override
  Future<void> deleteNotification(String id) async {}

  @override
  Future<void> clearAll({required String userId, String? shopId}) async {}
}

BillTotals _zeroTotals({double payable = 100}) => BillTotals(
  baseSubtotal: payable,
  subtotal: payable,
  productDiscountTotal: 0,
  lineDiscountTotal: 0,
  billDiscountTotal: 0,
  totalDiscountGiven: 0,
  totalTaxable: payable,
  totalGst: 0,
  gross: payable,
  roundOff: 0,
  payable: payable,
  totalMrp: payable,
  totalSavings: 0,
  totalQty: 1,
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    DeviceFileOps.testShareOverride = null;
    DeviceFileOps.testPickOverride = null;
  });

  group('Phase 6 API & Mapper Contracts', () {
    test(
      'ApiSalesRepository uses supported pagination and filters non-delivered online orders locally',
      () async {
        Map<String, dynamic>? capturedQuery;
        final repo = ApiSalesRepository(
          apiClient: _makeClient((options) async {
            capturedQuery = options.queryParameters;
            return _json({
              'data': [
                {
                  'id': 'o1',
                  'ui_id': 'ORD-1',
                  'origin': 'ONLINE',
                  'status': 'PENDING',
                  'calculation_infos': {'payable': 100},
                },
                {
                  'id': 'o2',
                  'ui_id': 'ORD-2',
                  'origin': 'ONLINE',
                  'status': 'DELIVERED',
                  'calculation_infos': {'payable': 200},
                },
                {
                  'id': 'o3',
                  'ui_id': 'ORD-3',
                  'origin': 'OFFLINE',
                  'status': 'COMPLETED',
                  'calculation_infos': {'payable': 300},
                },
              ],
            });
          }),
          shopIdGetter: () => 'shop_1',
        );

        final sales = await repo.getSales(limit: 1000);
        expect(capturedQuery?['channel'], isNull);
        expect(capturedQuery?['limit'], 200);
        expect(capturedQuery?['offset'], 0);
        expect(sales.map((s) => s.id).toList(), ['o2', 'o3']);
      },
    );

    test(
      'ApiPurchaseRepository returns no PO list and rejects PO/production writes',
      () async {
        final calls = <String>[];
        final repo = ApiPurchaseRepository(
          apiClient: _makeClient((options) async {
            calls.add('${options.method} ${options.path}');
            return _json({'data': []});
          }),
          shopIdGetter: () => 'shop_1',
        );

        expect(await repo.getPurchaseOrders(), isEmpty);

        final sample = PurchaseModel(
          id: '',
          type: PurchaseRecordType.production,
          status: PurchaseStatus.completed,
          supplierId: 'INTERNAL_PRODUCTION',
          supplierName: 'Internal Workshop',
          purchaseDate: DateTime(2026, 11, 28),
          chargeAllocationMethod: ChargeAllocationMethod.byValue,
          transportCharge: 50,
          otherCharge: 50,
          subtotal: 1000,
          totalGst: 0,
          grandTotal: 1100,
          items: const [
            PurchaseItemModel(
              id: '1',
              productId: 'p1',
              name: 'Fresh Cake',
              quantity: 10,
              buyPrice: 100,
              sellingPrice: 180,
            ),
          ],
          createdAt: DateTime(2026, 11, 28),
          updatedAt: DateTime(2026, 11, 28),
        );

        await expectLater(
          repo.createPurchaseOrder(sample),
          throwsA(isA<ApiException>()),
        );
        await expectLater(
          repo.createProductionEntry(
            sample,
            location: 'Bakery Floor',
            supervisor: 'Ramesh',
            referenceNo: 'PRD-100',
            batchNo: 'B-01',
            productionStatus: 'Completed',
            productionCosts: {'labor': 200},
          ),
          throwsA(isA<ApiException>()),
        );
        expect(calls, isEmpty);

        // The shared calculator payload remains available for local math.
        final directPayload = PurchaseDtoMapper.toProductionPayload(
          sample,
          shopId: 'shop_1',
          location: 'Bakery Floor',
          supervisor: 'Ramesh',
          referenceNo: 'PRD-100',
          batchNo: 'B-01',
          productionStatus: 'Completed',
          productionCosts: {'labor': 200, 'overhead': 0},
        );
        expect(directPayload['type'], 'PRODUCTION');
        expect(directPayload['supplier_id'], 'INTERNAL_PRODUCTION');
        expect(directPayload['calculation_infos']['divided_by'], 'VALUE');
        expect(directPayload['products'][0]['net_cost'], 130.0);
      },
    );

    test(
      'ApiCustomerRepository filters client-side, rejects bulk-delete, and imports via repeated POSTs',
      () async {
        final calls = <String>[];
        final createdBodies = <Map<String, dynamic>>[];

        final repo = ApiCustomerRepository(
          apiClient: _makeClient((options) async {
            calls.add('${options.method} ${options.path}');
            if (options.path == '/customers/shop/shop_1') {
              return _json({
                'shop_id': 'shop_1',
                'count': 1,
                'items': [
                  {
                    'id': 'c1',
                    'full_name': 'Asha',
                    'city': 'Chennai',
                    'created_at': '2026-11-10T00:00:00Z',
                  },
                ],
              });
            }
            if (options.path == '/orders/shop/shop_1') {
              return _json({
                'items': [
                  {
                    'id': 'o1',
                    'customer_id': 'c1',
                    'remaining_amount': 500,
                    'grand_total': 1000,
                  },
                ],
              });
            }
            if (options.method == 'POST' && options.path == '/customers') {
              createdBodies.add(Map<String, dynamic>.from(options.data as Map));
              return _json({
                'id': 'c_new',
                'full_name': 'Kiran Stores',
                'city': 'Chennai',
                'phone': '9876543210',
              });
            }
            return _json({}, status: 404);
          }),
          shopIdGetter: () => 'shop_1',
        );

        final filtered = await repo.getCustomers(
          filter: CustomerFilter.outstanding,
          fromDate: DateTime(2026, 11, 1),
          toDate: DateTime(2026, 11, 28),
        );
        expect(filtered.single.id, 'c1');
        expect(filtered.single.outstanding, 500.0);

        await expectLater(
          repo.bulkDeleteCustomers(['c1', 'c2']),
          throwsA(isA<ApiException>()),
        );

        final imported = await repo.bulkImportCustomers([
          {
            'name': 'Kiran Stores',
            'mobile_number': '9876543210',
            'city': 'Chennai',
          },
        ]);
        expect(imported, 1);
        expect(createdBodies.single['full_name'], 'Kiran Stores');
        expect(createdBodies.single['city'], 'Chennai');
        expect(calls, contains('POST /customers'));
        expect(calls, isNot(contains('POST /customers/bulk')));
      },
    );

    test(
      'ApiSupplierRepository calls DELETE; ApiProductRepository calls DELETE and queues import via automations',
      () async {
        final calls = <String>[];
        List<Map<String, dynamic>>? importItems;

        final supplierRepo = ApiSupplierRepository(
          apiClient: _makeClient((options) async {
            calls.add('${options.method} ${options.path}');
            return _json({'deleted': true});
          }),
          shopIdGetter: () => 'shop_1',
        );
        await supplierRepo.bulkDeleteSuppliers(['s1']);
        expect(calls, contains('DELETE /suppliers/s1'));

        final prodRepo = ApiProductRepository(
          apiClient: _makeClient((options) async {
            calls.add('${options.method} ${options.path}');
            if (options.path == '/catalog/product-categories' ||
                options.path == '/catalog/units') {
              return _json([]);
            }
            if (options.path == '/products/shop/shop_1') {
              return _json({
                'shop_id': 'shop_1',
                'count': 1,
                'items': [
                  {
                    'id': 'p1',
                    'name': 'Rice',
                    'category': 'general',
                    'unit': 'pcs',
                  },
                ],
              });
            }
            if (options.path == '/inventory/shop/shop_1') {
              return _json({'shop_id': 'shop_1', 'count': 0, 'items': []});
            }
            if (options.path == '/automations/jobs/import') {
              final body = options.data as Map;
              importItems = (body['items'] as List)
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList();
              return _json({'queued': true});
            }
            return _json({'data': []});
          }),
          shopIdGetter: () => 'shop_1',
        );

        await prodRepo.bulkDeleteProducts(['p1', 'p2']);
        expect(
          calls,
          containsAll(['DELETE /products/p1', 'DELETE /products/p2']),
        );

        final names = await prodRepo.getProductNames();
        expect(names.first['name'], 'Rice');
        expect(calls, contains('GET /products/shop/shop_1'));

        await expectLater(
          prodRepo.exportProducts(format: 'csv', scope: 'visible'),
          throwsA(isA<ApiException>()),
        );

        final rows = List.generate(
          105,
          (i) => {'name': 'Item $i', 'sell_price': '10', 'buy_price': '8'},
        );
        final count = await prodRepo.bulkImportProducts(rows);
        expect(count, 105);
        expect(importItems, hasLength(105));
        expect(importItems!.first['have_tracking'], isTrue);
        expect(calls, contains('POST /automations/jobs/import'));
        expect(calls, isNot(contains('DELETE /inventory/shop_1/prod_1')));
      },
    );

    test(
      'SpreadsheetCodec roundtrips CSV and XLSX files and SalesExportBuilder formats 15 columns',
      () async {
        const headers = ['Name', 'SKU', 'Price'];
        final rows = [
          ['Salt, 1kg', 'SLT-1', 28],
          ['Butter 500g', 'BTR-2', 275.5],
        ];

        final csvBytes = SpreadsheetCodec.encodeCsv(headers, rows);
        final csvParsed = SpreadsheetCodec.parseSpreadsheet(
          'test.csv',
          csvBytes,
        );
        expect(csvParsed.length, 2);
        expect(csvParsed[0]['Name'], 'Salt, 1kg');
        expect(csvParsed[1]['Price'], '275.5');

        final xlsxBytes = SpreadsheetCodec.encodeXlsx(
          headers,
          rows,
          sheetName: 'Items',
        );
        final xlsxParsed = SpreadsheetCodec.parseSpreadsheet(
          'test.xlsx',
          xlsxBytes,
        );
        expect(xlsxParsed.length, 2);
        expect(xlsxParsed[0]['Name'], 'Salt, 1kg');
        expect(xlsxParsed[0]['SKU'], 'SLT-1');
        expect(xlsxParsed[1]['Price'], '275.5');

        final sampleSale = SaleRecordModel(
          id: 's1',
          uiId: 'ORD-2026-01',
          date: DateTime(2026, 11, 28, 10, 30),
          origin: 'OFFLINE',
          status: 'Completed',
          customer: const billing.CustomerModel(
            id: 'c1',
            uiId: 'CUST-1',
            name: 'Priya',
            phone: '9999999999',
          ),
          items: const [
            SaleItemModel(
              id: 'i1',
              productId: 'p1',
              name: 'Salt',
              barcode: '111',
              quantity: 2,
              unitPrice: 28,
              finalInclusive: 56,
              taxableValue: 53.33,
              gstRate: 5,
              gstAmount: 2.67,
            ),
          ],
          calculationInfos: const BillTotals(
            baseSubtotal: 56,
            subtotal: 56,
            productDiscountTotal: 0,
            lineDiscountTotal: 0,
            billDiscountTotal: 0,
            totalDiscountGiven: 0,
            totalTaxable: 53.33,
            totalGst: 2.67,
            gross: 56,
            roundOff: 0,
            payable: 56,
            totalMrp: 56,
            totalSavings: 0,
            totalQty: 2,
          ),
          paymentInfos: const {'UPI': 56.0},
        );

        expect(SalesExportBuilder.headers.length, 15);
        final built = SalesExportBuilder.buildRows([sampleSale]);
        expect(built.first[2], 'ORD-2026-01');
        expect(built.first[4], 'Priya');
        expect(built.first[12], 56.0);
      },
    );

    test(
      'delivery link requires the active shop and uses the merchant status route',
      () async {
        Map<String, dynamic>? posted;
        RequestOptions? captured;
        final repo = ApiOrderRepository(
          apiClient: _makeClient((options) async {
            captured = options;
            posted = Map<String, dynamic>.from(options.data as Map);
            return _json({
              'data': {
                'id': 'ord-99',
                'ui_id': 'ORD-99',
                'status': 'DELIVERED',
                'items': [],
              },
            });
          }),
          inventoryRepository: MockInventoryRepository(),
          shopIdGetter: () => 'shop_active',
        );

        await expectLater(
          repo.verifyDeliveryFromLink(
            shopId: 'shop_other',
            orderId: 'ord-99',
            code: '123456',
          ),
          throwsStateError,
        );
        expect(captured, isNull);
        final verified = await repo.verifyDeliveryFromLink(
          shopId: 'shop_active',
          orderId: 'ord-99',
          code: '123456',
        );
        expect(captured?.method, 'PATCH');
        expect(captured?.path, '/orders/ord-99/status');
        expect(captured?.queryParameters['shop_id'], 'shop_active');
        expect(posted?['status'], 'DELIVERED');
        expect(posted?['delivery_otp'], '123456');
        expect(verified.uiId, 'ORD-99');
      },
    );
  });

  group('Phase 6 Router & Notifications Logic', () {
    test(
      'isRouteBlockedForExpiredSubscription allows public legal & verify routes',
      () {
        expect(
          isRouteBlockedForExpiredSubscription('/verify-delivery'),
          isFalse,
        );
        expect(isRouteBlockedForExpiredSubscription('/terms'), isFalse);
        expect(isRouteBlockedForExpiredSubscription('/privacy'), isFalse);
        expect(isRouteBlockedForExpiredSubscription('/security'), isFalse);
        expect(
          isRouteBlockedForExpiredSubscription('/deletion-policy'),
          isFalse,
        );
        expect(
          isRouteBlockedForExpiredSubscription('/account-deletion'),
          isFalse,
        );
        expect(isRouteBlockedForExpiredSubscription('/signup'), isFalse);
      },
    );

    test(
      'NotificationsNotifier starts 15s fallback poll and cancels it on dispose',
      () async {
        final repo = _PollingNotificationRepo();
        final notifier = NotificationsNotifier(
          repository: repo,
          userId: 'u1',
          shopId: 's1',
          pollInterval: const Duration(milliseconds: 40),
        );
        await Future<void>.delayed(const Duration(milliseconds: 110));
        final beforeDispose = repo.getCount;
        expect(beforeDispose, greaterThanOrEqualTo(2));
        notifier.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 90));
        expect(repo.getCount, beforeDispose);
      },
    );
  });

  group('Phase 6 UI & Widget Smoke Tests', () {
    testWidgets(
      'PurchaseOrderFormScreen, ReceiveGoodsScreen, and ProductionFormScreen render new Phase 6 controls cleanly',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: PurchaseOrderFormScreen()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Draft'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('GST Mode'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('GST Mode'), findsOneWidget);

        await tester.pumpWidget(
          const ProviderScope(
            key: ValueKey('grn'),
            child: MaterialApp(home: ReceiveGoodsScreen(poId: 'po-001')),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
        expect(find.text('Received By'), findsOneWidget);
        expect(find.text('Status Override'), findsOneWidget);

        await tester.pumpWidget(
          const ProviderScope(
            key: ValueKey('prod'),
            child: MaterialApp(home: ProductionFormScreen()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Production Entry'), findsOneWidget);
        expect(find.text('Workshop / Location'), findsOneWidget);
        expect(find.text('Draft'), findsOneWidget);
      },
    );

    testWidgets(
      'CustomerBalanceSummaryScreen renders all 4 KPIs and date filters',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: CustomerBalanceSummaryScreen()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Customer Balance Summary'), findsOneWidget);
        expect(find.text('Total Customers'), findsOneWidget);
        expect(find.text('Outstanding Balance'), findsOneWidget);
        expect(find.text('Active Customers'), findsOneWidget);
        expect(find.text('Outstanding Customers'), findsOneWidget);
        expect(find.text('From Date'), findsOneWidget);
        expect(find.text('To Date'), findsOneWidget);
      },
    );

    testWidgets('SuppliersScreen supports Bulk Select toggle cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: SuppliersScreen())),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Bulk Select'));
      await tester.pumpAndSettle();
      expect(find.textContaining('suppliers selected'), findsOneWidget);
    });

    testWidgets(
      'ProductExportSheet, SalesExportSheet, and ExcelImportSheet share/import cleanly',
      (tester) async {
        String? sharedFile;
        DeviceFileOps.testShareOverride = (name, bytes, mime, subject) async {
          sharedFile = name;
          return true;
        };

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: ProductExportSheet(
                  activeFilter: const ProductFilter(),
                  visibleProducts: const [],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('CSV (.csv)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Export & Share'));
        await tester.pumpAndSettle();
        expect(sharedFile, endsWith('.csv'));

        sharedFile = null;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: SalesExportSheet(
                  activeFilter: const SalesFilterModel(),
                  visibleSales: [
                    SaleRecordModel(
                      id: 's1',
                      uiId: 'ORD-1',
                      date: DateTime(2026, 11, 28),
                      items: const [],
                      calculationInfos: _zeroTotals(payable: 100),
                      paymentInfos: const {'CASH': 100.0},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('PDF Landscape'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Export & Share'));
        await tester.pumpAndSettle();
        expect(sharedFile, endsWith('.pdf'));

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: ExcelImportSheet(entityType: ImportEntityType.customers),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Or Paste CSV Data'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Or Paste CSV Data'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byType(TextField).last);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField).last,
          'name,mobile_number\nTest Trader,9988776655',
        );
        await tester.pumpAndSettle();
        expect(find.text('Import 1 Row(s)'), findsOneWidget);
      },
    );

    testWidgets(
      'DeliveryVerifyScreen handles invalid link and requires merchant sign-in; LegalDocumentScreen renders terms',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: DeliveryVerifyScreen(shopId: '', orderId: ''),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Invalid Link'), findsOneWidget);

        await tester.pumpWidget(
          const ProviderScope(
            key: ValueKey('verify-valid'),
            child: MaterialApp(
              home: DeliveryVerifyScreen(
                shopId: 'shop_001',
                orderId: 'ord-online-9819',
                initialCode: '774411',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Confirm Delivery'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm Delivery'));
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pumpAndSettle();
        expect(
          find.text('Sign in to the shop to confirm delivery.'),
          findsOneWidget,
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: LegalDocumentScreen(docType: LegalDocType.terms),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Terms of Service'), findsAtLeastNWidgets(1));
      },
    );

    testWidgets(
      'SessionExpiryModalHost & NotificationsScreen Live badge render accurately',
      (tester) async {
        var loggedOut = false;
        var restarted = false;
        await tester.pumpWidget(
          MaterialApp(
            home: SessionExpiryModalHost(
              visible: true,
              onRestartSession: () => restarted = true,
              onLogout: () => loggedOut = true,
              child: const Scaffold(body: Text('Workspace')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Session Expired'), findsOneWidget);
        await tester.tap(find.text('Restart Session'));
        expect(restarted, isTrue);
        await tester.tap(find.text('Log Out'));
        expect(loggedOut, isTrue);

        await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: NotificationsScreen())),
        );
        await tester.pumpAndSettle();
        expect(find.text('Notifications'), findsOneWidget);
        expect(find.text('Demo'), findsOneWidget);
      },
    );
  });
}
