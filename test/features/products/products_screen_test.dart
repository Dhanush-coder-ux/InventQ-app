import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/notifications/app_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_app/features/products/data/models/product_model.dart';
import 'package:mobile_app/features/products/data/repositories/mock_product_repository.dart';
import 'package:mobile_app/features/products/data/repositories/product_repository.dart';
import 'package:mobile_app/features/products/presentation/screens/product_detail_screen.dart';
import 'package:mobile_app/features/products/presentation/screens/product_form_screen.dart';
import 'package:mobile_app/features/products/presentation/screens/products_screen.dart';
import 'package:mobile_app/features/products/presentation/widgets/variant_manager_view.dart';
import 'package:mobile_app/features/settings/data/models/settings_model.dart';
import 'package:mobile_app/features/settings/data/providers/settings_providers.dart';
import 'package:mobile_app/features/settings/data/repositories/settings_repository.dart';

class _ProductFields extends Fake implements ISettingsRepository {
  @override
  Future<List<CustomFieldDefinition>> getCustomFields(
    CustomFieldScope scope, {
    String? categoryId,
    String search = '',
    String? fieldType,
  }) async => const [
    CustomFieldDefinition(id: 'origin', fieldName: 'origin', labelName: 'Origin'),
  ];
}

class _FailingProductFields extends MockProductRepository {
  @override
  Future<void> upsertProductCustomFieldValues(
    String productId,
    Map<String, String> values,
  ) async {
    throw StateError('Field write failed');
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('variant mode keeps GST and removes product pricing and stock fields', (tester) async {
    tester.view.physicalSize = const Size(412, 1150);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: ProductFormScreen())));
    await tester.pumpAndSettle();

    final variants = find.widgetWithText(SwitchListTile, 'Has Variants (Size, Color, Storage)');
    final page = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(variants, 240, scrollable: page);
    await tester.ensureVisible(variants);
    await tester.pumpAndSettle();
    await tester.tap(variants);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Tax & GST'), 240, scrollable: page);
    expect(find.text('GST Rate *'), findsOneWidget);
    expect(find.text('MRP (₹)'), findsNothing);
    expect(find.text('Buy / Cost Price (₹)'), findsNothing);
    expect(find.text('Opening Stock (Optional)'), findsNothing);
    expect(find.text('Maximum Stock Capacity'), findsNothing);
    await tester.scrollUntilVisible(find.text('Visible in Digital Storefront'), 240, scrollable: page);
    expect(find.text('Opening Stock (Optional)'), findsNothing);

    final preset = find.text('Footwear');
    await tester.scrollUntilVisible(preset, -240, scrollable: page);
    await tester.tap(preset);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Variant MRP (₹)').first, 240, scrollable: page);
    expect(find.text('Variant Reorder Point'), findsWidgets);
    expect(find.text('Stock'), findsNothing);
    expect(find.text('Cost Price (₹)'), findsNothing);

    await tester.scrollUntilVisible(variants, -240, scrollable: page);
    await tester.ensureVisible(variants);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: variants, matching: find.byType(Switch)));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(variants).value, isFalse);
    tester.state<ScrollableState>(page).position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('MRP (₹)'), 240, scrollable: page);
    expect(find.text('MRP (₹)'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Opening Stock (Optional)'), 240, scrollable: page);
    expect(find.text('Opening Stock (Optional)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('new variant defaults appear as hints and typing replaces them', (
    tester,
  ) async {
    ProductVariantModel? updated;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: Scaffold(
          body: SingleChildScrollView(
            child: VariantManagerView(
              baseSku: 'SHIRT',
              defaultSellingPrice: 100,
              defaultCostPrice: 40,
              initialVariants: const [],
              onVariantsChanged: (variants) => updated = variants.first,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Footwear'));
    await tester.pumpAndSettle();
    expect(updated?.sellingPrice, 100);
    expect(updated?.costPrice, 40);

    for (final (label, initial, replacement) in [
      ('Sell Price (₹)', '100', '25'),
      ('Cost Price (₹)', '40', '15'),
      ('Stock', '0', '7'),
    ]) {
      final field = find.widgetWithText(TextFormField, label).first;
      await tester.ensureVisible(field);
      await tester.tap(field);
      await tester.pumpAndSettle();
      final input = tester.widget<EditableText>(
        find.descendant(of: field, matching: find.byType(EditableText)),
      );
      expect(input.controller.text, isEmpty);
      expect(find.descendant(of: field, matching: find.text(initial)), findsOneWidget);
      await tester.enterText(field, replacement);
      await tester.pumpAndSettle();
      expect(input.controller.text, replacement);
    }
    expect(updated?.sellingPrice, 25);
    expect(updated?.costPrice, 15);
    expect(updated?.stock, 7);
  });

  testWidgets('ProductsScreen displays search bar, category chips, and product cards',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productRepositoryProvider.overrideWithValue(MockProductRepository()),
        ],
        child: const MaterialApp(
          home: ProductsScreen(),
        ),
      ),
    );

    // Initial load and wait for mock repository delayed future
    await tester.pumpAndSettle();

    // Verify Title & Search Bar
    expect(find.text('Product Catalog'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);

    // Verify Category Filter Chips
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Groceries'), findsWidgets);

    // Verify FAB
    expect(find.text('Add Product'), findsOneWidget);

    // Verify presence of at least one product name from mock repository
    expect(find.text('Tata Sampann Organic Turmeric Powder'), findsOneWidget);
    expect(find.byTooltip('Bulk Select'), findsOneWidget);
    await tester.tap(find.byTooltip('More Actions'));
    await tester.pumpAndSettle();
    expect(find.text('Export Catalog (.xlsx / .csv)'), findsOneWidget);
  });

  testWidgets('live product screens expose backend export and delete actions',
      (tester) async {
    final preferences = [
      appDataModeProvider.overrideWith((_) => DataSourceMode.live),
      productRepositoryProvider.overrideWithValue(MockProductRepository()),
      settingsRepositoryProvider.overrideWithValue(_ProductFields()),
    ];
    await tester.pumpWidget(ProviderScope(
      overrides: preferences,
      child: const MaterialApp(home: ProductsScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Bulk Select'), findsNothing);
    await tester.tap(find.byTooltip('More Actions'));
    await tester.pumpAndSettle();
    expect(find.text('Export Catalog (.xlsx / .csv)'), findsOneWidget);
    expect(find.text('Bulk Import (.xlsx / .csv)'), findsOneWidget);
    Navigator.of(tester.element(find.text('Bulk Import (.xlsx / .csv)'))).pop();
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(ProviderScope(
      overrides: preferences,
      child: const MaterialApp(home: ProductDetailScreen(productId: 'prod-002')),
    ));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Edit Product'), findsOneWidget);
    expect(find.byTooltip('Delete Product'), findsOneWidget);
  });

  testWidgets('product detail reports a rejected custom field write',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        productRepositoryProvider.overrideWithValue(_FailingProductFields()),
        settingsRepositoryProvider.overrideWithValue(_ProductFields()),
      ],
      child: MaterialApp(
        builder: (_, child) => AppToastHost(child: child!),
        home: const ProductDetailScreen(productId: 'prod-002'),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byTooltip('Edit Origin'),
      200,
      scrollable: find.byWidgetPredicate(
        (widget) => widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ).first,
    );
    await tester.ensureVisible(find.byTooltip('Edit Origin'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit Origin'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, 'M9 test');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not update Origin'), findsOneWidget);
    expect(find.text('Updated Origin'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ProductDetailScreen renders clean General & Pricing and composable Variants & Batches tabs at 360x800',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final mockRepo = MockProductRepository();
    await tester.runAsync(() async {
      final seeded = await mockRepo.getProductById('prod-002');
      final combo = seeded!.copyWith(
        hasVariants: true,
        batchTracking: true,
        batches: [
          ProductBatchModel(
            id: 'b-1',
            batchNumber: 'BATCH-2026-A',
            mfgDate: DateTime(2026, 10, 1),
            expDate: DateTime(2027, 10, 1),
            initialQty: 20,
            currentQty: 15,
            costPrice: 120,
          ),
        ],
      );
      await mockRepo.updateProduct(combo);
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productRepositoryProvider.overrideWithValue(mockRepo),
        ],
        child: const MaterialApp(
          home: ProductDetailScreen(productId: 'prod-002'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Available'), findsOneWidget);
    expect(find.text('Sell Price'), findsWidgets);
    expect(find.text('Product Information'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -450));
    await tester.pumpAndSettle();
    expect(find.text('Pricing & Compliance'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -450));
    await tester.pumpAndSettle();
    expect(find.text('Classification'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Batch & Variants'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batch & Variants'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Combinations ('), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Batch Tracking (1)'),
      300,
      scrollable: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Batch Tracking (1)'), findsOneWidget);
    expect(find.text('BATCH-2026-A'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
