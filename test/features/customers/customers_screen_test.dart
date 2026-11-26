import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/customers/data/models/customer_model.dart';
import 'package:mobile_app/features/customers/presentation/screens/customer_detail_screen.dart';
import 'package:mobile_app/features/customers/presentation/screens/customer_form_screen.dart';
import 'package:mobile_app/features/customers/presentation/screens/customers_screen.dart';
import 'package:mobile_app/features/customers/presentation/widgets/collect_payment_sheet.dart';

void main() {
  testWidgets('CustomersScreen renders KPI cards, search, filters, and seeded customers',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: CustomersScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Customers & Khata'), findsOneWidget);
    expect(find.text('Total Customers'), findsOneWidget);
    expect(find.text('Total Outstanding'), findsOneWidget);
    expect(find.text('Rahul Sharma'), findsOneWidget);
    expect(find.text('Priya Patel'), findsOneWidget);

    // Tap "Cleared" filter chip -> Rahul Sharma (has outstanding) disappears, Vikram Singh remains
    await tester.tap(find.widgetWithText(FilterChip, 'Cleared'));
    await tester.pumpAndSettle();
    expect(find.text('Rahul Sharma'), findsNothing);
    expect(find.text('Vikram Singh'), findsOneWidget);
  });

  testWidgets('CustomerDetailScreen renders Overview, Sales, and Payment Ledger tabs',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: CustomerDetailScreen(customerId: 'cust-101')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rahul Sharma'), findsWidgets);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Sales'), findsOneWidget);
    expect(find.text('Payment Ledger'), findsOneWidget);
    expect(find.text('27AABCS1429B1Z1'), findsOneWidget);

    // Switch to Payment Ledger tab
    await tester.tap(find.text('Payment Ledger'));
    await tester.pumpAndSettle();
    expect(find.text('ORD-2026-0988'), findsWidgets);
  });

  testWidgets('CustomerFormScreen validates required fields', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: CustomerFormScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Tap Register Customer with empty fields
    await tester.tap(find.text('Register Customer').last);
    await tester.pumpAndSettle();

    expect(find.text('Customer name is required'), findsOneWidget);
  });

  testWidgets('CollectPaymentSheet prevents overpayment and displays order due',
      (tester) async {
    final customer = CustomerModel(
      id: 'cust-101',
      uiId: 'CUST-101',
      name: 'Rahul Sharma',
      phone: '9876543210',
      outstanding: 4500.0,
      creditInfo: const CreditInfo(enabled: true, limit: 25000.0),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: CollectPaymentSheet(customer: customer),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Select Order to Clear'), findsOneWidget);
    expect(find.text('ORD-2026-0988'), findsOneWidget);

    // Select the order
    await tester.tap(find.text('ORD-2026-0988'));
    await tester.pumpAndSettle();

    expect(find.text('Record Payment'), findsOneWidget);
    expect(find.text('Confirm Payment'), findsOneWidget);

    // Enter overpayment amount
    await tester.enterText(find.byType(TextFormField).first, '9999');
    await tester.ensureVisible(find.text('Confirm Payment'));
    await tester.tap(find.text('Confirm Payment'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Cannot exceed'), findsOneWidget);
  });
}
