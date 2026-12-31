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
import 'package:mobile_app/features/products/data/models/product_model.dart';
import 'package:mobile_app/features/products/data/repositories/product_repository.dart';
import 'package:mobile_app/features/products/presentation/screens/product_form_screen.dart';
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

class _ProductSpec {
  final String name;
  final String sku;
  final bool trackStock;
  final bool hasVariants;
  final bool batchTracking;
  final bool serialTracking;
  final double gstRate;
  final bool preferKgUnit;
  final String? sellPrice;
  final String? costPrice;
  final String? mrp;
  final String? stockQty;

  const _ProductSpec({
    required this.name,
    required this.sku,
    this.trackStock = true,
    this.hasVariants = false,
    this.batchTracking = false,
    this.serialTracking = false,
    this.gstRate = 18.0,
    this.preferKgUnit = false,
    this.sellPrice,
    this.costPrice,
    this.mrp,
    this.stockQty,
  });
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const email = String.fromEnvironment('TEST_EMAIL');
  const password = String.fromEnvironment('TEST_PASSWORD');
  const targetShopId = String.fromEnvironment(
    'TEST_SHOP_ID',
    defaultValue: 'da5139d0-ffa1-4e44-baf7-526671089b51',
  );

  testWidgets('Step 2: Create all 10 product types in GST QA shop', (
    tester,
  ) async {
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

    // Switch to target GST QA shop
    final auth = container.read(authControllerProvider);
    final match = auth.availableShops
        .where((s) => s.id == targetShopId || s.name.contains('InventQ GST QA'))
        .toList();
    expect(match, isNotEmpty, reason: 'Target GST QA shop must exist');
    await container.read(authControllerProvider.notifier).switchShop(match.first);
    await tester.pump(const Duration(seconds: 2));
    final activeShop = container.read(authControllerProvider).currentShop!;
    debugPrint('[SHOP] Active="${activeShop.name}" id=${activeShop.id} gstin=${activeShop.gstin}');

    final stamp =
        '${DateTime.now().hour.toString().padLeft(2, '0')}${DateTime.now().minute.toString().padLeft(2, '0')}';

    final specs = <_ProductSpec>[
      _ProductSpec(
        name: 'QA Simple Kg $stamp',
        sku: 'QASIMP$stamp',
        gstRate: 5.0,
        preferKgUnit: true,
      ),
      _ProductSpec(
        name: 'QA Batch Item $stamp',
        sku: 'QABATCH$stamp',
        batchTracking: true,
        gstRate: 12.0,
      ),
      _ProductSpec(
        name: 'QA Serial Item $stamp',
        sku: 'QASER$stamp',
        serialTracking: true,
        gstRate: 18.0,
      ),
      _ProductSpec(
        name: 'QA Batch Serial $stamp',
        sku: 'QABS$stamp',
        batchTracking: true,
        serialTracking: true,
        gstRate: 18.0,
      ),
      _ProductSpec(
        name: 'QA Variant Item $stamp',
        sku: 'QAVAR$stamp',
        hasVariants: true,
        gstRate: 12.0,
      ),
      _ProductSpec(
        name: 'QA Variant Batch $stamp',
        sku: 'QAVB$stamp',
        hasVariants: true,
        batchTracking: true,
        gstRate: 12.0,
      ),
      _ProductSpec(
        name: 'QA Variant Serial $stamp',
        sku: 'QAVS$stamp',
        hasVariants: true,
        serialTracking: true,
        gstRate: 18.0,
      ),
      _ProductSpec(
        name: 'QA Variant Batch Serial $stamp',
        sku: 'QAVBS$stamp',
        hasVariants: true,
        batchTracking: true,
        serialTracking: true,
        gstRate: 18.0,
      ),
      _ProductSpec(
        name: 'QA Service Unlimited $stamp',
        sku: 'QASVCU$stamp',
        trackStock: false,
        sellPrice: '250',
        costPrice: '100',
        mrp: '300',
        gstRate: 18.0,
      ),
      _ProductSpec(
        name: 'QA Service Limited $stamp',
        sku: 'QASVCL$stamp',
        trackStock: false,
        stockQty: '25',
        sellPrice: '150',
        costPrice: '80',
        mrp: '200',
        gstRate: 5.0,
      ),
    ];

    Future<void> scrollAndFill(String label, String value) async {
      final formScroll = find
          .descendant(
            of: find.byType(ProductFormScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      final field = find.widgetWithText(AppTextField, label);
      await tester.scrollUntilVisible(field, 250, scrollable: formScroll);
      await tester.pump();
      await tester.enterText(
        find.descendant(of: field, matching: find.byType(TextFormField)),
        value,
      );
      await tester.pump();
    }

    Future<void> toggleSwitch(String title, bool desired) async {
      final formScroll = find
          .descendant(
            of: find.byType(ProductFormScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      final tile = find.widgetWithText(SwitchListTile, title);
      await tester.scrollUntilVisible(tile, 200, scrollable: formScroll);
      await tester.pump();
      final widget = tester.widget<SwitchListTile>(tile);
      if (widget.value != desired) {
        await tester.tap(tile);
        await tester.pump(const Duration(milliseconds: 250));
      }
    }

    final results = <String>[];

    for (var i = 0; i < specs.length; i++) {
      final spec = specs[i];
      debugPrint('[${i + 1}/${specs.length}] Creating "${spec.name}"...');

      final ctx = tester.element(find.byType(Scaffold).first);
      GoRouter.of(ctx).push('/products/add');
      await _waitFor(
        tester,
        () => find.byType(ProductFormScreen).evaluate().isNotEmpty,
        description: 'ProductFormScreen for ${spec.name}',
      );
      await tester.pump(const Duration(milliseconds: 700));

      // Fill title & SKU
      await scrollAndFill('Product Title *', spec.name);
      await scrollAndFill('Brand', 'InventQ QA');

      if (spec.preferKgUnit) {
        final unitDropdown = find.widgetWithText(
          DropdownButtonFormField<String>,
          'Selling Unit *',
        );
        if (unitDropdown.evaluate().isNotEmpty) {
          await tester.ensureVisible(unitDropdown);
          await tester.pump();
          await tester.tap(unitDropdown);
          await tester.pump(const Duration(milliseconds: 400));
          final kgOption = find.text('Kilogram');
          final kgShort = find.text('kg');
          if (kgOption.evaluate().isNotEmpty) {
            await tester.tap(kgOption.last);
            await tester.pump(const Duration(milliseconds: 300));
          } else if (kgShort.evaluate().isNotEmpty) {
            await tester.tap(kgShort.last);
            await tester.pump(const Duration(milliseconds: 300));
          } else {
            await tester.tapAt(const Offset(10, 10));
            await tester.pump(const Duration(milliseconds: 200));
          }
        }
      }

      await scrollAndFill('Product SKU *', spec.sku);

      // Set tracking toggles
      await toggleSwitch('Purchase Tracking', spec.trackStock);
      if (!spec.trackStock && spec.stockQty != null) {
        await scrollAndFill('Stock Quantity (Optional)', spec.stockQty!);
      }
      await toggleSwitch('Has Variants (Size, Color, Storage)', spec.hasVariants);
      await toggleSwitch('Batch Tracking & Expiry Dates', spec.batchTracking);
      await toggleSwitch('Serial Number / IMEI Tracking', spec.serialTracking);

      // Generate variants if needed
      if (spec.hasVariants) {
        final formScroll = find
            .descendant(
              of: find.byType(ProductFormScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        final attrField = find.widgetWithText(AppTextField, 'Attribute Name');
        await tester.scrollUntilVisible(
          attrField,
          250,
          scrollable: formScroll,
        );
        await tester.enterText(
          find.descendant(of: attrField, matching: find.byType(TextFormField)),
          'Size',
        );
        await tester.pump();
        await tester.tap(find.widgetWithText(AppButton, 'Add'));
        await tester.pump(const Duration(milliseconds: 250));

        for (final opt in ['S', 'M']) {
          final optField = find.widgetWithText(AppTextField, 'Option Value');
          await tester.ensureVisible(optField);
          await tester.enterText(
            find.descendant(of: optField, matching: find.byType(TextFormField)),
            opt,
          );
          await tester.pump();
          await tester.tap(find.widgetWithText(AppButton, 'Add Option'));
          await tester.pump(const Duration(milliseconds: 200));
        }

        final genBtn = find.widgetWithText(
          AppButton,
          'Generate Cartesian Combinations',
        );
        await tester.ensureVisible(genBtn);
        await tester.tap(genBtn);
        await tester.pump(const Duration(milliseconds: 300));
      }

      // Fill pricing for non-tracked simple items
      if (!spec.trackStock && !spec.hasVariants) {
        await scrollAndFill('Selling Price (₹) *', spec.sellPrice!);
        if (spec.mrp != null) {
          await scrollAndFill('MRP (₹)', spec.mrp!);
        }
        await scrollAndFill('Cost to Make (Buy Price) *', spec.costPrice!);
      }

      // Select GST Rate if different from current default
      final gstLabel = switch (spec.gstRate) {
        0.0 => '0% (Exempt)',
        5.0 => '5% (Groceries/Apparel)',
        12.0 => '12% (Standard Low)',
        28.0 => '28% (Luxury/Auto)',
        _ => '18% (Standard)',
      };
      final formScroll = find
          .descendant(
            of: find.byType(ProductFormScreen),
            matching: find.byType(Scrollable),
          )
          .first;
      final gstDropdown = find.widgetWithText(
        DropdownButtonFormField<double>,
        'GST Rate *',
      );
      await tester.scrollUntilVisible(
        gstDropdown,
        250,
        scrollable: formScroll,
      );
      await tester.pump();
      await tester.tap(gstDropdown);
      await tester.pump(const Duration(milliseconds: 600));
      final opt = find.text(gstLabel);
      if (opt.evaluate().isNotEmpty) {
        await tester.tap(opt.last);
        await tester.pump(const Duration(milliseconds: 300));
      } else {
        await tester.tapAt(const Offset(10, 10));
        await tester.pump(const Duration(milliseconds: 200));
      }

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump(const Duration(milliseconds: 200));

      // Save Product
      final saveBtn = find.widgetWithText(AppButton, 'Save Product');
      await tester.tap(saveBtn);

      await _waitFor(
        tester,
        () => find.byType(ProductFormScreen).evaluate().isEmpty,
        timeout: const Duration(seconds: 25),
        description: 'ProductFormScreen closed after saving ${spec.name}',
      );
      await tester.pump(const Duration(milliseconds: 400));
      results.add(spec.name);
      debugPrint('[OK ${i + 1}/${specs.length}] Saved "${spec.name}"');
    }

    // Verify all 10 products exist in backend
    final allProducts = await container
        .read(productRepositoryProvider)
        .getProducts();
    final createdMap = <String, ProductModel>{
      for (final p in allProducts)
        if (results.contains(p.name)) p.name: p,
    };
    debugPrint('=== VERIFICATION (${createdMap.length}/${specs.length}) ===');
    for (final spec in specs) {
      final p = createdMap[spec.name];
      expect(p, isNotNull, reason: 'Missing saved product: ${spec.name}');
      debugPrint(
        '[VERIFIED] name="${p!.name}" ui_id="${p.uiId}" id="${p.id}" '
        'unit="${p.unitName}" track=${p.trackStock} nt=${p.notTrackedType} '
        'variants=${p.variants.length} batch=${p.batchTracking} '
        'serial=${p.serialTracking} gst=${p.gstRate}% stock=${p.effectiveStock}',
      );
    }
    expect(createdMap.length, specs.length);
  });
}
