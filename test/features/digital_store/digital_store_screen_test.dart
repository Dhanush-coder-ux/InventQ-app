import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/digital_store/presentation/screens/delivery_preferences_screen.dart';
import 'package:mobile_app/features/digital_store/presentation/screens/digital_store_screen.dart';
import 'package:mobile_app/features/digital_store/presentation/screens/operating_hours_screen.dart';

void main() {
  Widget wrap(Widget child) {
    return ProviderScope(
      child: MaterialApp(home: child),
    );
  }

  testWidgets('DigitalStoreScreen renders header, Posts, Products, and Settings tabs without overflow on 360x820', (tester) async {
    tester.view.physicalSize = const Size(360, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(wrap(const DigitalStoreScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Digital Storefront'), findsOneWidget);
    expect(find.text('Sharma Retail & Electronics'), findsOneWidget);
    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('Weekend Festive Offer'), findsOneWidget);

    // Open Store QR sheet
    await tester.tap(find.text('Store QR'));
    await tester.pumpAndSettle();
    expect(find.text('Store QR & Share Link'), findsOneWidget);
    expect(find.text('https://inventq.store/sharma-retail'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded).first);
    await tester.pumpAndSettle();

    // Switch to Products tab
    await tester.tap(find.text('Products'));
    await tester.pumpAndSettle();
    expect(find.text('Visible Online'), findsOneWidget);

    // Switch to Settings tab
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Operating Hours'), findsOneWidget);
    expect(find.text('Delivery & Pickup'), findsOneWidget);
    expect(find.text('Return & Refund Policy'), findsOneWidget);
    expect(find.text('Vacation Mode'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tapping LIVE badge prompts Turn Off Digital Store confirmation and transitions to OFFLINE', (tester) async {
    await tester.pumpWidget(wrap(const DigitalStoreScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('LIVE'));
    await tester.pumpAndSettle();
    expect(find.text('Turn Off Digital Store?'), findsOneWidget);

    await tester.tap(find.text('Turn Off Store'));
    await tester.pumpAndSettle();
    expect(find.text('OFFLINE'), findsOneWidget);
  });

  testWidgets('OperatingHoursScreen updates weekday preset and DeliveryPreferencesScreen shows live fee calculator', (tester) async {
    await tester.pumpWidget(wrap(const OperatingHoursScreen()));
    await tester.pumpAndSettle();

    expect(find.text('6 of 7 Days Open'), findsOneWidget);
    await tester.tap(find.text('Mon–Fri Only'));
    await tester.pumpAndSettle();
    expect(find.text('5 of 7 Days Open'), findsOneWidget);

    await tester.pumpWidget(wrap(const DeliveryPreferencesScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Delivery & Pickup'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Live Fee Calculator Preview'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Live Fee Calculator Preview'), findsOneWidget);
    // Initial 5.0 km preview distance with base ₹30 up to 3 km + 2*₹10 = ₹50
    expect(find.text('Fee: ₹50'), findsOneWidget);
  });
}
