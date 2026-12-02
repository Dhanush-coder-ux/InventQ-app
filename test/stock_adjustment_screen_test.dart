import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_app/features/inventory/presentation/screens/stock_adjustment_screen.dart';
import 'package:mobile_app/features/inventory/data/repositories/inventory_repository.dart';
import 'package:mobile_app/features/inventory/data/repositories/mock_inventory_repository.dart';

void main() {
  testWidgets('StockAdjustmentScreen renders direction, reasons, and impact banner', (WidgetTester tester) async {
    final repo = MockInventoryRepository();
    final items = await tester.runAsync(() => repo.getStockItems());
    final sampleProduct = items!.first;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          inventoryRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          home: StockAdjustmentScreen(initialProduct: sampleProduct),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify Header
    expect(find.text('New Stock Adjustment'), findsOneWidget);

    // Verify Step Sections
    expect(find.text('1. Select Product to Adjust'), findsOneWidget);
    expect(find.text('2. Adjustment Type & Reason'), findsOneWidget);
    expect(find.text('3. Quantity to Adjust'), findsOneWidget);

    // Verify Toggles
    expect(find.text('Increase (+)'), findsOneWidget);
    expect(find.text('Decrease (−)'), findsOneWidget);

    // Verify Reason Chips
    expect(find.text('Damaged'), findsOneWidget);
    expect(find.text('Expired'), findsOneWidget);
    expect(find.text('Lost / Stolen'), findsOneWidget);
    expect(find.text('Stock Correction'), findsOneWidget);

    // Verify Live Impact Banner (scroll down if pushed below initial fold by date picker)
    await tester.scrollUntilVisible(
      find.text('LIVE STOCK IMPACT PREVIEW'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('LIVE STOCK IMPACT PREVIEW'), findsOneWidget);
    expect(find.text('Opening Stock'), findsOneWidget);
    expect(find.text('Adjustment'), findsOneWidget);
    expect(find.text('Closing Stock'), findsOneWidget);

    // Verify Confirm Button (scroll down if needed)
    await tester.scrollUntilVisible(
      find.text('Confirm & Post Adjustment'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Confirm & Post Adjustment'), findsOneWidget);
  });
}
