import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_app/core/notifications/app_toast.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/widgets/app_text_field.dart';
import 'package:mobile_app/features/customers/data/models/custom_field.dart';
import 'package:mobile_app/features/products/data/mappers/product_dto_mapper.dart';
import 'package:mobile_app/features/products/data/models/product_model.dart';
import 'package:mobile_app/features/products/data/repositories/mock_product_repository.dart';
import 'package:mobile_app/features/products/data/repositories/product_repository.dart';
import 'package:mobile_app/features/purchases/data/mappers/purchase_dto_mapper.dart';
import 'package:mobile_app/features/purchases/data/models/purchase_model.dart';
import 'package:mobile_app/features/purchases/data/providers/purchase_providers.dart';
import 'package:mobile_app/features/purchases/data/repositories/api_purchase_repository.dart';
import 'package:mobile_app/features/purchases/data/repositories/purchase_repository.dart';
import 'package:mobile_app/features/purchases/presentation/screens/purchase_form_screen.dart';
import 'package:mobile_app/features/purchases/presentation/widgets/purchase_item_picker_sheet.dart';
import 'package:mobile_app/features/purchases/presentation/widgets/purchase_return_sheet.dart';
import 'package:mobile_app/features/suppliers/data/models/supplier_model.dart';
import 'package:mobile_app/features/suppliers/data/repositories/supplier_repository.dart';

class _FakeAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _FakeAdapter(this.handler);

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

ResponseBody _jsonResponse(dynamic body, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

class _StubProductRepo extends MockProductRepository {
  final ProductModel product;
  _StubProductRepo(this.product);

  @override
  Future<ProductModel?> getProductById(String id) async {
    return id == product.id ? product : null;
  }
}

class _StubPurchaseRepo extends MockPurchaseRepository {
  final PurchaseModel? purchaseToLoad;
  List<PurchaseReturnItemModel>? submittedReturnItems;
  PurchaseModel? updatedPurchase;
  bool get updateCalled => updatedPurchase != null;

  _StubPurchaseRepo(super.ref, {this.purchaseToLoad});

  @override
  Future<PurchaseModel?> getPurchaseById(String id) async {
    return purchaseToLoad?.id == id ? purchaseToLoad : super.getPurchaseById(id);
  }

  @override
  Future<PurchaseReturnModel> createPurchaseReturn({
    required String purchaseId,
    required List<PurchaseReturnItemModel> items,
    required String reason,
    String? notes,
    PurchasePaymentMethod? refundMethod,
  }) async {
    submittedReturnItems = items;
    final base = items.fold<double>(0.0, (s, i) => s + i.baseAmount);
    final gst = items.fold<double>(0.0, (s, i) => s + i.gstAmount);
    final total = items.fold<double>(0.0, (s, i) => s + i.lineReturnTotal);
    return PurchaseReturnModel(
      id: 'pret-test-1',
      uiId: 'PRET-TEST-1',
      purchaseId: purchaseId,
      supplierId: purchaseToLoad?.supplierId ?? 'sup-1',
      status: 'COMPLETED',
      reason: reason,
      notes: notes,
      items: items,
      baseAmount: base,
      gstAmount: gst,
      returnValue: total,
      adjustedAgainstOutstanding: total,
      cashRefund: 0.0,
      refundMethod: refundMethod,
      createdAt: DateTime(2026, 11, 27),
    );
  }

  @override
  Future<PurchaseModel> updateDirectPurchase(PurchaseModel purchase) async {
    updatedPurchase = purchase;
    return purchase;
  }
}

class _StubSupplierRepo extends MockSupplierRepository {
  final SupplierModel supplier;
  _StubSupplierRepo(this.supplier);

  @override
  Future<SupplierModel?> getSupplierById(String id) async {
    return id == supplier.id ? supplier : super.getSupplierById(id);
  }
}

PurchaseModel _draftPurchaseWithItems(
  List<PurchaseItemModel> items, {
  PurchasePaymentMethod method = PurchasePaymentMethod.none,
  double paidAmount = 0.0,
}) {
  final now = DateTime(2026, 11, 27);
  return PurchaseModel(
    id: 'pur-draft-1',
    uiId: 'PUR-DRAFT-1',
    type: PurchaseRecordType.direct,
    status: PurchaseStatus.draft,
    supplierId: 'sup-1',
    supplierName: 'Metro Suppliers',
    invoiceNo: 'INV-001',
    purchaseDate: now,
    gstMode: GstPricingMode.inclusive,
    subtotal: 200.0,
    totalGst: 0.0,
    grandTotal: 200.0,
    paymentMethod: method,
    paidAmount: paidAmount,
    items: items,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  group('Purchase GST Extraction & Custom Fields Endpoint', () {
    test('PurchaseDtoMapper strips GST from inclusive buy_price on create and update payloads', () {
      final now = DateTime(2026, 11, 27);
      final inclPurchase = PurchaseModel(
        id: 'pur_incl_1',
        uiId: 'PUR-INCL-1',
        supplierId: 'sup_1',
        supplierName: 'Supplier A',
        invoiceNo: 'INV-118',
        purchaseDate: now,
        gstMode: GstPricingMode.inclusive,
        subtotal: 200.0,
        totalGst: 36.0,
        grandTotal: 236.0,
        items: const [
          PurchaseItemModel(
            id: 'pi_1',
            productId: 'p_1',
            name: 'Blender',
            quantity: 2,
            buyPrice: 118.0, // Inclusive GST cost entered in form
            sellingPrice: 150.0,
            gstRate: 18.0,
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );

      final createPayload = PurchaseDtoMapper.toCreatePayload(
        inclPurchase,
        shopId: 'shop_1',
        typeOverride: 'DIRECT',
      );
      // Backend stores buy_price verbatim in request gst_type (matching React PurchaseForm.tsx).
      final createItem = (createPayload['items'] as List).single as Map;
      expect((createItem['buy_price'] as num).toDouble(), closeTo(118.0, 0.001));
      expect(createPayload['gst_type'], 'INCLUSIVE');

      final updatePayload = PurchaseDtoMapper.toUpdatePayload(
        inclPurchase,
        shopId: 'shop_1',
        typeOverride: 'DIRECT',
      );
      final updateItem = (updatePayload['items'] as List).single as Map;
      expect((updateItem['buy_price'] as num).toDouble(), closeTo(118.0, 0.001));

      // Exclusive mode preserves entered buy_price directly
      final exclPurchase = inclPurchase.copyWith(gstMode: GstPricingMode.exclusive);
      final exclPayload = PurchaseDtoMapper.toCreatePayload(exclPurchase, shopId: 'shop_1');
      final exclItem = (exclPayload['items'] as List).single as Map;
      expect((exclItem['buy_price'] as num).toDouble(), closeTo(118.0, 0.001));
    });

    test('purchase custom fields are unsupported and make no HTTP call', () async {
      final requestedPaths = <String>[];
      final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8080/api/v1'));
      dio.httpClientAdapter = _FakeAdapter((options) async {
        requestedPaths.add('${options.method} ${options.path}');
        return _jsonResponse({}, status: 404);
      });

      final repo = ApiPurchaseRepository(
        apiClient: ApiClient(dio),
        shopIdGetter: () => 'shop_1',
      );
      final fields = await repo.getPurchaseCustomFields();
      expect(fields, isEmpty);
      expect(requestedPaths, isEmpty);

      await expectLater(
        repo.upsertPurchaseCustomField(
          const CustomFieldDefinition(
            id: '',
            fieldName: 'vehicle_no',
            labelName: 'Vehicle No',
          ),
        ),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        repo.deletePurchaseCustomField('cf_1'),
        throwsA(isA<ApiException>()),
      );
      expect(requestedPaths, isEmpty);
    });
  });

  group('PurchaseReturnSheet Batch Cap & Inclusive Valuation', () {
    testWidgets('caps return qty by batch stock and values pre-GST inclusive buyPrice accurately', (tester) async {
      final now = DateTime(2026, 11, 27);
      // Backend returns pre-GST base buy_price=100 for ₹118 inclusive @ 18%
      final purchase = PurchaseModel(
        id: 'pur-ret-1',
        uiId: 'PUR-2026-099',
        supplierId: 'sup-1',
        supplierName: 'Metro Wholesale',
        invoiceNo: 'INV-99',
        purchaseDate: now,
        gstMode: GstPricingMode.inclusive,
        subtotal: 500.0,
        totalGst: 90.0,
        grandTotal: 590.0,
        paidAmount: 0.0,
        items: const [
          PurchaseItemModel(
            id: 'pi-batch-1',
            productId: 'prod-b',
            name: 'Olive Oil 1L',
            quantity: 5,
            returnedQty: 0,
            buyPrice: 100.0, // pre-GST base returned from backend
            sellingPrice: 160.0,
            gstRate: 18.0,
            batchTracking: true,
            batchId: 'batch-1',
            batchNumber: 'B-01',
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );

      // Batch-1 only has 2 units left even though Batch-2 brings total product stock to 12
      final product = ProductModel(
        id: 'prod-b',
        name: 'Olive Oil 1L',
        brand: 'Figaro',
        categoryId: 'cat-1',
        categoryName: 'Grocery',
        unitId: 'u-1',
        unitName: 'Bottle',
        barcode: '12345',
        sku: 'OIL-1L',
        sellingPrice: 160.0,
        costPrice: 100.0,
        gstRate: 18.0,
        batchTracking: true,
        batches: [
          ProductBatchModel(
            id: 'batch-1',
            batchNumber: 'B-01',
            mfgDate: DateTime(2026, 1, 1),
            expDate: DateTime(2027, 1, 1),
            initialQty: 5,
            currentQty: 2,
            costPrice: 100.0,
          ),
          ProductBatchModel(
            id: 'batch-2',
            batchNumber: 'B-02',
            mfgDate: DateTime(2026, 2, 1),
            expDate: DateTime(2027, 2, 1),
            initialQty: 10,
            currentQty: 10,
            costPrice: 100.0,
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );

      late _StubPurchaseRepo stubPurchaseRepo;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            productRepositoryProvider.overrideWithValue(_StubProductRepo(product)),
            purchaseRepositoryProvider.overrideWith((ref) {
              stubPurchaseRepo = _StubPurchaseRepo(ref, purchaseToLoad: purchase);
              return stubPurchaseRepo;
            }),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: PurchaseReturnSheet(purchase: purchase),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Should show Max: 2 from batch-1 rather than Purchased: 5 / effectiveStock: 12
      expect(find.textContaining('Max: 2'), findsOneWidget);

      // Increment past max 2 -> should clamp at 2
      final addBtn = find.byIcon(Icons.add_circle_outline);
      await tester.tap(addBtn);
      await tester.pump();
      await tester.tap(addBtn);
      await tester.pump();
      // Third tap disabled/capped at 2
      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.text('Next: Reason'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next: Settlement'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm Return'));
      await tester.pumpAndSettle();

      final items = stubPurchaseRepo.submittedReturnItems!;
      expect(items.length, 1);
      final submitted = items.single;
      expect(submitted.returnedQty, 2.0);
      expect(submitted.unitBuyPrice, closeTo(100.0, 0.01));
      expect(submitted.baseAmount, closeTo(200.0, 0.01));
      expect(submitted.gstAmount, closeTo(36.0, 0.01));
      expect(submitted.lineReturnTotal, closeTo(236.0, 0.01));
    });
  });

  group('PurchaseFormScreen Validation Parity', () {
    final buyPriceField = find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is AppTextField && widget.label == 'Buy Price *',
      ),
      matching: find.byType(EditableText),
    );
    test('distinguishes a missing catalog cost from an explicit zero', () {
      final product = {'id': 'p-1', 'name': 'Tea'};
      expect(ProductDtoMapper.fromBackendJson(product).costPriceIsDefault, isTrue);
      expect(
        ProductDtoMapper.fromBackendJson({...product, 'buy_price': 0}).costPriceIsDefault,
        isFalse,
      );
    });

    testWidgets('Buy Price replaces the default and saves decimals without changing other inputs', (tester) async {
      PurchaseItemModel? saved;
      late BuildContext screenContext;
      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (context) {
          screenContext = context;
          return const Scaffold();
        }),
      ));
      const item = PurchaseItemModel(
        id: 'item-1', productId: 'p-1', name: 'Tea', quantity: 2,
      );
      editPurchaseLineSheet(screenContext, item: item, clearDefaultBuyPrice: true)
          .then((result) => saved = result);
      await tester.pumpAndSettle();
      final price = buyPriceField;
      expect(tester.widget<EditableText>(price).controller.text, isEmpty);
      await tester.tap(price);
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(price).controller.text, isEmpty);
      expect(tester.widget<EditableText>(find.byType(EditableText).first).controller.text, '2');
      await tester.enterText(price, '12.75');
      await tester.ensureVisible(find.text('Save Item'));
      await tester.tap(find.text('Save Item'));
      await tester.pumpAndSettle();
      expect(saved?.buyPrice, 12.75);

      editPurchaseLineSheet(screenContext, item: item);
      await tester.pumpAndSettle();
      await tester.tap(price);
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(price).controller.text, '0.00');
    });

    Future<void> pumpDraftForm(
      WidgetTester tester,
      PurchaseModel draft,
      void Function(_StubPurchaseRepo repo)? onRepo,
    ) async {
      final sup = SupplierModel(
        id: 'sup-1',
        name: 'Metro Suppliers',
        phone: '9876543210',
        createdAt: DateTime(2026, 11, 27),
      );
      final router = GoRouter(
        initialLocation: '/edit',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('Purchase list')),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (_, _) => const PurchaseFormScreen(purchaseId: 'pur-draft-1'),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDataModeProvider.overrideWith((ref) => DataSourceMode.mock),
            supplierRepositoryProvider.overrideWithValue(_StubSupplierRepo(sup)),
            purchaseCustomFieldsProvider.overrideWith((ref) async => const <CustomFieldDefinition>[]),
            purchaseRepositoryProvider.overrideWith((ref) {
              final r = _StubPurchaseRepo(ref, purchaseToLoad: draft);
              onRepo?.call(r);
              return r;
            }),
          ],
          child: MaterialApp.router(
            builder: (_, child) => AppToastHost(child: child!),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('editing a purchase preserves its stored price and submits the revised totals', (tester) async {
      late _StubPurchaseRepo repo;
      final draft = _draftPurchaseWithItems(const [
        PurchaseItemModel(
          id: 'line-1', productId: 'product-1', name: 'Tea',
          quantity: 2, buyPrice: 100, sellingPrice: 140,
        ),
      ]);
      await pumpDraftForm(tester, draft, (value) => repo = value);
      final edit = find.byIcon(Icons.edit_outlined);
      await tester.drag(find.byType(ListView).first, const Offset(0, -420));
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();

      final price = buyPriceField;
      await tester.tap(price);
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(price).controller.text, '100.00');
      await tester.enterText(price, '105.25');
      await tester.ensureVisible(find.text('Save Item'));
      await tester.tap(find.text('Save Item'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Update Purchase'));
      await tester.pumpAndSettle();
      expect(repo.updatedPurchase?.items.single.buyPrice, 105.25);
      expect(repo.updatedPurchase?.grandTotal, 210.50);
      expect(find.text('Purchase list'), findsOneWidget);
    });

    testWidgets('blocks non-NONE payment method with zero paid amount', (tester) async {
      late _StubPurchaseRepo repo;
      final draft = _draftPurchaseWithItems(
        const [
          PurchaseItemModel(
            id: 'pi-1',
            productId: 'p-1',
            name: 'Tea 500g',
            quantity: 2,
            buyPrice: 100,
            sellingPrice: 130,
          ),
        ],
        method: PurchasePaymentMethod.cash,
        paidAmount: 0.0,
      );

      await pumpDraftForm(tester, draft, (r) => repo = r);
      expect(
        tester.getTopLeft(find.text('Additional Charges & Allocation')).dy,
        lessThan(tester.getTopLeft(find.text('Inventory Items (1)')).dy),
      );
      await tester.tap(find.text('Update Purchase'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Paid amount is mandatory'), findsOneWidget);
      expect(repo.updateCalled, isFalse);
    });

    testWidgets('blocks batch item with missing batch number', (tester) async {
      late _StubPurchaseRepo repo1;
      final missingBatchDraft = _draftPurchaseWithItems(
        const [
          PurchaseItemModel(
            id: 'pi-b1',
            productId: 'p-b1',
            name: 'Dairy Milk',
            quantity: 5,
            buyPrice: 20,
            sellingPrice: 25,
            batchTracking: true,
            batchNumber: '',
          ),
        ],
      );

      await pumpDraftForm(tester, missingBatchDraft, (r) => repo1 = r);
      await tester.tap(find.text('Update Purchase'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Batch number is required'), findsOneWidget);
      expect(repo1.updateCalled, isFalse);
    });

    testWidgets('blocks batch item when expDate is before mfgDate', (tester) async {
      late _StubPurchaseRepo repo2;
      final badDatesDraft = _draftPurchaseWithItems(
        [
          PurchaseItemModel(
            id: 'pi-b2',
            productId: 'p-b2',
            name: 'Yogurt',
            quantity: 5,
            buyPrice: 30,
            sellingPrice: 40,
            batchTracking: true,
            batchNumber: 'BATCH-1',
            mfgDate: DateTime(2026, 10, 10),
            expDate: DateTime(2026, 10, 1),
          ),
        ],
      );

      await pumpDraftForm(tester, badDatesDraft, (r) => repo2 = r);
      await tester.tap(find.text('Update Purchase'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Expiry date cannot be earlier'), findsOneWidget);
      expect(repo2.updateCalled, isFalse);
    });

    testWidgets('blocks serial-tracked item with fewer serial numbers than quantity', (tester) async {
      late _StubPurchaseRepo repo;
      final serialDraft = _draftPurchaseWithItems(
        const [
          PurchaseItemModel(
            id: 'pi-s1',
            productId: 'p-s1',
            name: 'Router X1',
            quantity: 3,
            buyPrice: 1000,
            sellingPrice: 1400,
            serialTracking: true,
            serialNumbers: ['SN-01', 'SN-02'], // only 2 for qty 3
          ),
        ],
      );

      await pumpDraftForm(tester, serialDraft, (r) => repo = r);
      await tester.tap(find.text('Update Purchase'));
      await tester.pumpAndSettle();

      expect(find.textContaining('requires 3 serial numbers'), findsOneWidget);
      expect(repo.updateCalled, isFalse);
    });
  });
}
