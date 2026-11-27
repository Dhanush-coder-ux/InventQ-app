import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile_app/features/settings/presentation/screens/activity_log_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/gst_business_settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/prefixes_catalog_settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/receipt_printer_settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/settings_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/subscription_plans_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget wrap(Widget child) {
    return ProviderScope(
      child: MaterialApp(home: child),
    );
  }

  testWidgets('SettingsScreen renders groups and active shop summary without overflow on 360x820', (tester) async {
    tester.view.physicalSize = const Size(360, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(wrap(const SettingsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Settings & Configuration'), findsOneWidget);
    expect(find.text('Business Profile & GST'), findsOneWidget);
    expect(find.text('Printers & Receipt Templates'), findsOneWidget);
    expect(find.text('ID Prefixes & Custom Lists'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Sign Out'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Sign Out'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('GstBusinessSettingsScreen rejects malformed GSTIN cleanly', (tester) async {
    await tester.pumpWidget(wrap(const GstBusinessSettingsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('GST Registered Entity'), findsOneWidget);
    final gstField = find.widgetWithText(TextFormField, '29ABCDE1234F1Z5');
    await tester.enterText(gstField, 'INVALID');
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Save Tax Settings'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Save Tax Settings'));
    await tester.pumpAndSettle();

    expect(
      find.text('Enter valid 15-character GSTIN (e.g. 29ABCDE1234F1Z5)'),
      findsOneWidget,
    );
  });

  testWidgets('ReceiptPrinterSettingsScreen renders printers and live thermal receipt preview', (tester) async {
    await tester.pumpWidget(wrap(const ReceiptPrinterSettingsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Epson TM-T82 Thermal'), findsOneWidget);
    expect(find.text('Default'), findsOneWidget);

    await tester.tap(find.text('Receipt & Invoice'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.textContaining('Live Receipt Preview'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('SHARMA RETAIL & ELECTRONICS'), findsOneWidget);
    expect(find.text('GRAND TOTAL'), findsOneWidget);
  });

  testWidgets('PrefixesCatalogSettingsScreen renders ID prefixes and categories cleanly on 360x820', (tester) async {
    tester.view.physicalSize = const Size(360, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(wrap(const PrefixesCatalogSettingsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('PUR-0001'), findsOneWidget);

    await tester.tap(find.text('Categories & Units'));
    await tester.pumpAndSettle();
    expect(find.text('Product Categories'), findsOneWidget);
  });

  testWidgets('SubscriptionPlansScreen renders current plan and live usage on 360x820', (tester) async {
    tester.view.physicalSize = const Size(360, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(wrap(const SubscriptionPlansScreen()));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Pro Retail Plan'), findsAtLeastNWidgets(1));
    expect(find.text('4 / 5'), findsOneWidget);
  });

  testWidgets('ActivityLogScreen renders audit entries and expands diffs cleanly on 360x820', (tester) async {
    tester.view.physicalSize = const Size(360, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(wrap(const ActivityLogScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Updated GST Configuration'), findsOneWidget);

    await tester.tap(find.text('Updated GST Configuration'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Disabled → Enabled'), findsOneWidget);
  });
}
