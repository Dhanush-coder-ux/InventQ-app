import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_app/features/inventory/presentation/screens/inventory_screen.dart';
import 'package:mobile_app/features/inventory/data/repositories/inventory_repository.dart';
import 'package:mobile_app/features/inventory/data/repositories/mock_inventory_repository.dart';

void main() {
  testWidgets('InventoryScreen renders KPI cards, tabs, and live stock list', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          inventoryRepositoryProvider.overrideWithValue(
            MockInventoryRepository(),
          ),
        ],
        child: const MaterialApp(home: InventoryScreen()),
      ),
    );

    // Wait for async providers to resolve
    await tester.pumpAndSettle();

    // Verify Title and Tabs
    expect(find.text('Live Stock & Inventory'), findsOneWidget);
    expect(find.text('Live Stock'), findsOneWidget);
    expect(find.text('Stock Movements'), findsOneWidget);

    // Verify KPI Cards
    expect(find.text('Available Stock'), findsOneWidget);
    expect(find.text('Low Stock'), findsOneWidget);
    expect(find.text('Out of Stock'), findsOneWidget);

    // Verify React-parity Import & Export buttons on Live Stock tab
    expect(find.text('Import'), findsOneWidget);
    expect(find.text('Export'), findsOneWidget);

    // Verify Sample Products in catalog (sorted low-to-high stock by default)
    expect(find.text('Aashirvaad Superior MP Atta 5kg'), findsOneWidget);
    expect(
      find.text('Eco-Friendly Bio-Degradable Bag 50 Micron'),
      findsOneWidget,
    );

    // Switch to Stock Movements tab
    await tester.tap(find.text('Stock Movements'));
    await tester.pumpAndSettle();

    // Verify Stock Movements shows Export only (matching React StockMovement.tsx)
    expect(find.text('Import'), findsNothing);
    expect(find.text('Export'), findsOneWidget);

    // Verify Movement flows chips
    expect(find.text('All Flows'), findsOneWidget);
    expect(find.text('Inbound (+)'), findsOneWidget);
    expect(find.text('Outbound (−)'), findsOneWidget);

    // Verify sample movement (newest first)
    expect(find.text('Sale Return'), findsWidgets);
    expect(find.text('PO Purchase'), findsWidgets);
  });
}
