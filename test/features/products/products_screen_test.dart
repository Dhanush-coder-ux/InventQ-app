import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/products/data/repositories/mock_product_repository.dart';
import 'package:mobile_app/features/products/data/repositories/product_repository.dart';
import 'package:mobile_app/features/products/presentation/screens/products_screen.dart';

void main() {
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
}
