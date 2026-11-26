import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_app/features/billing/presentation/screens/pos_screen.dart';

void main() {
  group('POS Terminal Screen Widget Tests', () {
    testWidgets('Renders POS screen with tabs and empty cart prompt', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: PosScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Header
      expect(find.text('POS Terminal'), findsOneWidget);
      expect(find.textContaining('Cart Items'), findsOneWidget);
      expect(find.textContaining('Payment'), findsOneWidget);

      // Verify Empty Cart Prompt
      expect(find.text('Cart is Empty'), findsOneWidget);
    });

    testWidgets('Switches tabs between Cart Items and Payment', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: PosScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Tap Payment Tab
      await tester.tap(find.textContaining('Payment'));
      await tester.pumpAndSettle();

      // Verify Payment Tab Content
      expect(find.text('CUSTOMER'), findsOneWidget);
      expect(find.text('BILLING SUMMARY'), findsOneWidget);
      expect(find.text('PAYMENT METHOD'), findsOneWidget);
    });
  });
}
