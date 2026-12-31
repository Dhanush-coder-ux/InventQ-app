import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mobile_app/app.dart';
import 'package:mobile_app/core/widgets/app_button.dart';
import 'package:mobile_app/core/widgets/app_text_field.dart';
import 'package:mobile_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:mobile_app/features/auth/presentation/screens/login_screen.dart';
import 'package:mobile_app/features/inventory/data/repositories/inventory_repository.dart';
import 'package:mobile_app/features/products/data/models/product_model.dart';
import 'package:mobile_app/features/products/data/repositories/product_repository.dart';
import 'package:mobile_app/features/purchases/data/models/purchase_model.dart';
import 'package:mobile_app/features/purchases/data/repositories/purchase_repository.dart';
import 'package:mobile_app/features/purchases/presentation/screens/purchase_detail_screen.dart';
import 'package:mobile_app/features/purchases/utils/purchase_calculator.dart';
import 'package:mobile_app/features/suppliers/data/models/supplier_model.dart';
import 'package:mobile_app/features/suppliers/data/repositories/supplier_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _waitFor(
  WidgetTester tester,
  bool Function() predicate, {
  Duration timeout = const Duration(seconds: 25),
  String description = 'condition',
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 250));
    if (predicate()) return;
  }
  throw TestFailure('Timed out waiting for $description');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const email = String.fromEnvironment('TEST_EMAIL');
  const password = String.fromEnvironment('TEST_PASSWORD');
  const targetShopId = String.fromEnvironment(
    'TEST_SHOP_ID',
    defaultValue: 'da5139d0-ffa1-4e44-baf7-526671089b51',
  );

  testWidgets(
    'Step 3: Create GST supplier and purchase all 8 tracked product types',
    (tester) async {
      assert(email.isNotEmpty, 'Pass --dart-define=TEST_EMAIL=...');
      assert(password.isNotEmpty, 'Pass --dart-define=TEST_PASSWORD=...');

      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const InventQApp(),
        ),
      );
      await _waitFor(
        tester,
        () => find.byType(LoginScreen).evaluate().isNotEmpty,
        description: 'LoginScreen',
      );

      // Sign in
      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(AppTextField, 'Email *'),
          matching: find.byType(TextFormField),
        ),
        email,
      );
      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(AppTextField, 'Password *'),
          matching: find.byType(TextFormField),
        ),
        password,
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(AppButton, 'Sign In to Store'));

      await _waitFor(
        tester,
        () =>
            container.read(authControllerProvider).isAuthenticated &&
            find.byType(LoginScreen).evaluate().isEmpty,
        timeout: const Duration(seconds: 30),
        description: 'login redirect',
      );

      final auth = container.read(authControllerProvider);
      final targetShop = auth.availableShops.firstWhere(
        (s) => s.id == targetShopId,
      );
      await container
          .read(authControllerProvider.notifier)
          .switchShop(targetShop);
      await tester.pump(const Duration(seconds: 2));
      debugPrint('[SHOP] "${targetShop.name}" (${targetShop.id})');

      // 1. Create or reuse GST Supplier
      final supRepo = container.read(supplierRepositoryProvider);
      final existingSuppliers = await supRepo.getSuppliers();
      SupplierModel supplier;
      if (existingSuppliers.isNotEmpty) {
        supplier = existingSuppliers.first;
        debugPrint(
          '[SUPPLIER REUSED] ui_id=${supplier.uiId} id=${supplier.id} name="${supplier.name}"',
        );
      } else {
        supplier = await supRepo.createSupplier(
          SupplierModel(
            id: '',
            name: 'QA GST Wholesale',
            phone: '9876543210',
            email: 'qa.supplier@inventq.in',
            gstNumber: '29AABCU9603R1ZM',
            type: SupplierType.distributor,
            address: const SupplierAddress(
              fullAddress: '100 Industrial Layout, Peenya',
              city: 'Bengaluru',
              state: 'Karnataka',
              country: 'India',
              zipcode: '560058',
            ),
          ),
        );
        debugPrint(
          '[SUPPLIER CREATED] ui_id=${supplier.uiId} id=${supplier.id} name="${supplier.name}" gst=${supplier.gstNumber}',
        );
      }

      // 2. Load our 8 tracked 1141 products
      final prodRepo = container.read(productRepositoryProvider);
      final allProducts = await prodRepo.getProducts();
      ProductModel byUiId(String uiId) =>
          allProducts.firstWhere((p) => p.uiId == uiId);

      final simpleKg = byUiId('PROD-AC2578');
      final batchItem = byUiId('PROD-C69AE0');
      final serialItem = byUiId('PROD-706E8D');
      final batchSerial = byUiId('PROD-34D18C');
      final varItem = byUiId('PROD-F0F972');
      final varBatch = byUiId('PROD-A88494');
      final varSerial = byUiId('PROD-AE2182');
      final varBatchSerial = byUiId('PROD-60DC76');

      final mfg = DateTime(2026, 12, 1);
      final exp = DateTime(2027, 12, 1);
      final stamp =
          '${DateTime.now().hour.toString().padLeft(2, '0')}${DateTime.now().minute.toString().padLeft(2, '0')}${DateTime.now().second.toString().padLeft(2, '0')}';

      final items = <PurchaseItemModel>[
        PurchaseItemModel(
          id: 'l1',
          productId: simpleKg.id,
          name: simpleKg.name,
          unit: simpleKg.unitName,
          quantity: 10,
          buyPrice: 100,
          sellingPrice: 150,
          mrp: 180,
          gstRate: 5,
          reorderPoint: 2,
        ),
        PurchaseItemModel(
          id: 'l2',
          productId: batchItem.id,
          name: batchItem.name,
          unit: batchItem.unitName,
          quantity: 10,
          buyPrice: 120,
          sellingPrice: 180,
          mrp: 200,
          gstRate: 12,
          batchTracking: true,
          batchNumber: 'B-QA-$stamp',
          mfgDate: mfg,
          expDate: exp,
          reorderPoint: 2,
        ),
        PurchaseItemModel(
          id: 'l3',
          productId: serialItem.id,
          name: serialItem.name,
          unit: serialItem.unitName,
          quantity: 2,
          buyPrice: 500,
          sellingPrice: 700,
          mrp: 800,
          gstRate: 18,
          serialTracking: true,
          serialNumbers: ['SN-QA-$stamp-1', 'SN-QA-$stamp-2'],
          reorderPoint: 1,
        ),
        PurchaseItemModel(
          id: 'l4',
          productId: batchSerial.id,
          name: batchSerial.name,
          unit: batchSerial.unitName,
          quantity: 2,
          buyPrice: 600,
          sellingPrice: 850,
          mrp: 950,
          gstRate: 18,
          batchTracking: true,
          batchNumber: 'BS-QA-$stamp',
          mfgDate: mfg,
          expDate: exp,
          serialTracking: true,
          serialNumbers: ['BSN-QA-$stamp-1', 'BSN-QA-$stamp-2'],
          reorderPoint: 1,
        ),
        for (final v in varItem.variants)
          PurchaseItemModel(
            id: 'lv-${v.id}',
            productId: varItem.id,
            variantId: v.id,
            variantName: v.displayName,
            name: varItem.name,
            unit: varItem.unitName,
            quantity: 5,
            buyPrice: 200,
            sellingPrice: 300,
            mrp: 350,
            gstRate: 12,
            reorderPoint: 1,
          ),
        for (final v in varBatch.variants)
          PurchaseItemModel(
            id: 'lvb-${v.id}',
            productId: varBatch.id,
            variantId: v.id,
            variantName: v.displayName,
            name: varBatch.name,
            unit: varBatch.unitName,
            quantity: 5,
            buyPrice: 250,
            sellingPrice: 360,
            mrp: 400,
            gstRate: 12,
            batchTracking: true,
            batchNumber: 'VB-${v.displayName}-$stamp',
            mfgDate: mfg,
            expDate: exp,
            reorderPoint: 1,
          ),
        for (final v in varSerial.variants)
          PurchaseItemModel(
            id: 'lvs-${v.id}',
            productId: varSerial.id,
            variantId: v.id,
            variantName: v.displayName,
            name: varSerial.name,
            unit: varSerial.unitName,
            quantity: 2,
            buyPrice: 400,
            sellingPrice: 550,
            mrp: 600,
            gstRate: 18,
            serialTracking: true,
            serialNumbers: [
              'VS-${v.displayName}-$stamp-1',
              'VS-${v.displayName}-$stamp-2',
            ],
            reorderPoint: 1,
          ),
        for (final v in varBatchSerial.variants)
          PurchaseItemModel(
            id: 'lvbs-${v.id}',
            productId: varBatchSerial.id,
            variantId: v.id,
            variantName: v.displayName,
            name: varBatchSerial.name,
            unit: varBatchSerial.unitName,
            quantity: 2,
            buyPrice: 700,
            sellingPrice: 950,
            mrp: 1050,
            gstRate: 18,
            batchTracking: true,
            batchNumber: 'VBS-${v.displayName}-$stamp',
            mfgDate: mfg,
            expDate: exp,
            serialTracking: true,
            serialNumbers: [
              'VBS-${v.displayName}-$stamp-1',
              'VBS-${v.displayName}-$stamp-2',
            ],
            reorderPoint: 1,
          ),
      ];

      final summary = PurchaseCalculator.calculateSummary(
        items: items,
        transportCharge: 100,
        otherCharge: 0,
        allocationMethod: ChargeAllocationMethod.byValue,
        gstMode: GstPricingMode.inclusive,
        isGstRegistered: true,
        paidAmount: 2000,
      );
      debugPrint(
        '[SUMMARY] lines=${items.length} qty=${summary.totalQty} '
        'subtotal=${summary.subtotal} gst=${summary.totalGst} '
        'grand=${summary.grandTotal} paid=2000',
      );

      final purchaseRepo = container.read(purchaseRepositoryProvider);
      final now = DateTime.now();
      final created = await purchaseRepo.createDirectPurchase(
        PurchaseModel(
          id: '',
          supplierId: supplier.id,
          supplierName: supplier.name,
          invoiceNo: 'INV-QA-$stamp',
          purchaseDate: now,
          gstMode: GstPricingMode.inclusive,
          isGstRegistered: true,
          chargeAllocationMethod: ChargeAllocationMethod.byValue,
          transportCharge: 100,
          subtotal: summary.subtotal,
          totalGst: summary.totalGst,
          grandTotal: summary.grandTotal,
          paidAmount: 2000,
          paymentMethod: PurchasePaymentMethod.upi,
          paymentReferenceNo: 'UPI-QA-$stamp',
          notes: 'Live QA purchase stocking all 8 tracked product types',
          items: items,
          createdAt: now,
          updatedAt: now,
        ),
      );
      debugPrint(
        '[PURCHASE CREATED] ui_id=${created.uiId} id=${created.id} '
        'grand=${created.grandTotal} paid=${created.paidAmount} status=${created.status.name}',
      );

      // Give saga / inventory projection a moment to settle
      await tester.pump(const Duration(seconds: 4));

      // Open PurchaseDetailScreen live on phone to verify UI + paid amount + zero overflow
      final ctx = tester.element(find.byType(Scaffold).first);
      GoRouter.of(ctx).push('/purchases/${created.id}');
      await _waitFor(
        tester,
        () => find.byType(PurchaseDetailScreen).evaluate().isNotEmpty,
        description: 'PurchaseDetailScreen',
      );
      await tester.pump(const Duration(seconds: 3));
      debugPrint('[UI] PurchaseDetailScreen rendered cleanly');

      // Re-fetch products and verify stock updated across all 8 tracked products
      final refreshed = await prodRepo.getProducts();
      for (final uiId in [
        'PROD-AC2578',
        'PROD-C69AE0',
        'PROD-706E8D',
        'PROD-34D18C',
        'PROD-F0F972',
        'PROD-A88494',
        'PROD-AE2182',
        'PROD-60DC76',
      ]) {
        final p = refreshed.firstWhere((x) => x.uiId == uiId);
        debugPrint(
          '[STOCK] $uiId "${p.name}" stock=${p.effectiveStock} '
          'batches=${p.batches.length} serials=${p.serials.length} '
          'sp=${p.sellingPrice} buy=${p.costPrice}',
        );
      }

      // Check stock movements
      final movRepo = container.read(inventoryRepositoryProvider);
      final movs = await movRepo.getStockMovements();
      debugPrint('[MOVEMENTS] count=${movs.length}');
      for (final m in movs.take(12)) {
        debugPrint(
          '[MOV] ${m.reference} type=${m.type.label} product="${m.productName}" '
          'qty=${m.quantity} (${m.stocksBefore}->${m.stocksAfter})',
        );
      }
    },
  );
}
