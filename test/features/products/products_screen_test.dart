import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_app/features/products/data/models/product_model.dart';
import 'package:mobile_app/features/products/data/repositories/mock_product_repository.dart';
import 'package:mobile_app/features/products/data/repositories/product_repository.dart';
import 'package:mobile_app/features/products/presentation/screens/product_detail_screen.dart';
import 'package:mobile_app/features/products/presentation/screens/products_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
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

    expect(find.text('In Stock'), findsOneWidget);
    expect(find.text('Selling Price'), findsOneWidget);
    expect(find.text('Live Pricing & Margin'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(find.text('Inventory & Storage Location'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Variants & Batches'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Variants & Batches'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Variant Combinations'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -450));
    await tester.pumpAndSettle();
    expect(find.text('Inventory Batches (1)'), findsOneWidget);
    expect(find.text('BATCH-2026-A'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
