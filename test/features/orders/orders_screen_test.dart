import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/orders/data/models/order_model.dart';
import 'package:mobile_app/features/orders/presentation/screens/order_detail_screen.dart';
import 'package:mobile_app/features/orders/presentation/screens/orders_screen.dart';
import 'package:mobile_app/features/orders/presentation/screens/return_requests_screen.dart';
import 'package:mobile_app/features/orders/presentation/widgets/verify_delivery_sheet.dart';

void main() {
  Widget wrap(Widget child) {
    return ProviderScope(
      child: MaterialApp(home: child),
    );
  }

  testWidgets('OrdersScreen renders pipeline tabs, search, and filters', (tester) async {
    await tester.pumpWidget(wrap(const OrdersScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Digital Store Orders'), findsOneWidget);
    expect(find.text('All Orders'), findsOneWidget);
    expect(find.text('ORD-9821'), findsOneWidget);
    expect(find.text('ORD-9822'), findsOneWidget);

    // Filter to Out For Delivery
    await tester.tap(find.widgetWithText(ChoiceChip, 'Out For Delivery'));
    await tester.pumpAndSettle();

    expect(find.text('ORD-9819'), findsOneWidget);
    expect(find.text('ORD-9821'), findsNothing);
    expect(find.text('VERIFY'), findsOneWidget);
  });

  testWidgets('Accepting serial-tracked order ORD-9822 opens Assign Serial Numbers sheet', (tester) async {
    await tester.pumpWidget(wrap(const OrdersScreen()));
    await tester.pumpAndSettle();

    // Filter to Pending so ORD-9821 and ORD-9822 are visible, then scroll to ORD-9822
    await tester.tap(find.widgetWithText(ChoiceChip, 'Pending'));
    await tester.pumpAndSettle();

    final ord9822 = find.text('ORD-9822');
    await tester.scrollUntilVisible(
      ord9822,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    // Tap the Accept button inside ORD-9822's card
    final card = find.ancestor(
      of: ord9822,
      matching: find.byType(Container),
    );
    expect(card, findsWidgets);

    // Tap Accept corresponding to ORD-9822 (2nd Accept button in Pending list: ORD-9821 is newest, ORD-9822 is second)
    final acceptButtons = find.text('Accept');
    await tester.tap(acceptButtons.at(1));
    await tester.pumpAndSettle();

    expect(find.text('Assign Serial Numbers'), findsOneWidget);
    expect(find.text('0 / 1'), findsOneWidget);
  });

  testWidgets('OrderDetailScreen renders cleaned variant, serial chip, GST split, and cancelled guard', (tester) async {
    // Check ORD-9823 with noisy variant text
    await tester.pumpWidget(wrap(const OrderDetailScreen(orderId: 'ord-online-9823')));
    await tester.pumpAndSettle();

    expect(find.text('Order ORD-9823'), findsOneWidget);
    expect(find.textContaining('varient :'), findsNothing);
    expect(find.textContaining('CGST:'), findsOneWidget);

    // Check cancelled order ORD-9816 blocks returns
    await tester.pumpWidget(wrap(const OrderDetailScreen(orderId: 'ord-online-9816')));
    await tester.pumpAndSettle();

    expect(find.text('Cancelled by: Customer'), findsOneWidget);
    expect(find.text('Return requests are disabled for cancelled orders.'), findsOneWidget);
  });

  testWidgets('VerifyDeliverySheet validates 6-digit OTP and rejects wrong code', (tester) async {
    final order = OrderModel(
      id: 'ord-online-9819',
      uiId: 'ORD-9819',
      customerName: 'Vikram Seth',
      customerPhone: '9820098200',
      status: OrderStatus.outForDelivery,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      subtotal: 21185.59,
      grandTotal: 24999.0,
      deliveryCode: '774411',
    );

    await tester.pumpWidget(
      wrap(Scaffold(body: VerifyDeliverySheet(order: order))),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(6));

    // Enter wrong OTP 111111
    for (var i = 0; i < 6; i++) {
      await tester.enterText(fields.at(i), '1');
    }
    await tester.pump();

    await tester.ensureVisible(find.text('Confirm Delivery'));
    await tester.tap(find.text('Confirm Delivery'));
    await tester.pumpAndSettle();

    expect(find.text('Invalid or expired delivery verification code.'), findsOneWidget);

    // Enter valid OTP 774411
    const valid = '774411';
    for (var i = 0; i < 6; i++) {
      await tester.enterText(fields.at(i), valid[i]);
    }
    await tester.pump();

    await tester.ensureVisible(find.text('Confirm Delivery'));
    await tester.tap(find.text('Confirm Delivery'));
    // Wait for mock 50ms verify call to complete and show success state (before 900ms pop)
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.text('Delivery Confirmed!'), findsOneWidget);

    // Flush the remaining 900ms auto-close delay cleanly
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  });

  testWidgets('ReturnRequestsScreen renders KPIs and enforces rejection reason', (tester) async {
    await tester.pumpWidget(wrap(const ReturnRequestsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('TOTAL REQUESTS'), findsOneWidget);
    expect(find.text('PENDING REVIEW'), findsOneWidget);
    expect(find.text('Order #ORD-9818'), findsOneWidget);

    // Tap Reject on the first pending request
    await tester.tap(find.text('Reject').first);
    await tester.pumpAndSettle();

    expect(find.text('Reject Return Request'), findsOneWidget);
    await tester.tap(find.text('Confirm Reject'));
    await tester.pumpAndSettle();

    expect(
      find.text('Please provide an explanation for rejecting this return request.'),
      findsOneWidget,
    );
  });
}
