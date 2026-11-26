import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/employees/data/models/role_permission_model.dart';
import 'package:mobile_app/features/employees/data/providers/employee_providers.dart';
import 'package:mobile_app/features/employees/data/repositories/employee_repository.dart';
import 'package:mobile_app/features/employees/presentation/screens/employee_detail_screen.dart';
import 'package:mobile_app/features/employees/presentation/screens/employee_form_screen.dart';
import 'package:mobile_app/features/employees/presentation/screens/employees_screen.dart';
import 'package:mobile_app/features/navigation/presentation/widgets/app_drawer.dart';
import 'package:mobile_app/features/navigation/presentation/widgets/more_navigation_sheet.dart';

void main() {
  Widget wrap(Widget child, {List<Override> overrides = const []}) {
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp(home: child),
    );
  }

  testWidgets('EmployeesScreen renders KPIs, search, Pending filter, and Roles & Access tab without overflow on 360x820', (tester) async {
    tester.view.physicalSize = const Size(360, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(wrap(const EmployeesScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Staff & Roles'), findsOneWidget);
    expect(find.text('Team Members'), findsOneWidget);
    expect(find.text('4 / 5'), findsOneWidget);
    expect(find.text('Rajesh Sharma'), findsOneWidget);
    expect(find.text('Sneha Kulkarni'), findsOneWidget);

    // Filter to Pending
    await tester.tap(find.widgetWithText(ChoiceChip, 'Pending'));
    await tester.pumpAndSettle();
    expect(find.text('Sneha Kulkarni'), findsOneWidget);
    expect(find.text('Rajesh Sharma'), findsNothing);

    // Switch to Roles & Access tab
    await tester.tap(find.text('Roles & Access'));
    await tester.pumpAndSettle();
    expect(find.text('Allowed Store Modules'), findsOneWidget);
    expect(find.text('Preview Biller'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('EmployeeFormScreen enforces locked email in Edit mode', (tester) async {
    await tester.pumpWidget(wrap(const EmployeeFormScreen(employeeId: 'emp_3')));
    await tester.pumpAndSettle();

    expect(find.text('Edit Staff Member'), findsOneWidget);
    expect(find.text('Locked'), findsOneWidget);
    expect(find.text('Email address cannot be modified after invite creation.'), findsOneWidget);
  });

  testWidgets('EmployeeFormScreen shows seat limit banner when quota is full', (tester) async {
    final fullRepo = MockEmployeeRepository();
    await fullRepo.updateSeatQuotaForTest(maxUsers: 4);

    await tester.pumpWidget(
      wrap(
        const EmployeeFormScreen(),
        overrides: [
          employeeRepositoryProvider.overrideWithValue(fullRepo),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Staff / User Limit Reached (4/4 users)'), findsOneWidget);
  });

  testWidgets('EmployeeDetailScreen supports verifying Pending invite and inspecting profile fields', (tester) async {
    await tester.pumpWidget(wrap(const EmployeeDetailScreen(employeeId: 'emp_4')));
    await tester.pumpAndSettle();

    expect(find.text('Sneha Kulkarni'), findsAtLeastNWidgets(2));
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Verify Invite'), findsOneWidget);

    await tester.tap(find.text('Verify Invite'));
    await tester.pumpAndSettle();

    expect(find.text('Accepted'), findsOneWidget);
    expect(find.text('Verify Invite'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('System Context'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('System Context'), findsOneWidget);
    expect(find.text('Sharma Retail & Mart'), findsOneWidget);
  });

  testWidgets('AppDrawer and MoreNavigationSheet respect role permissions when previewing Biller', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activePreviewRoleProvider.overrideWith((ref) => EmployeeRole.biller),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: MoreNavigationSheet(),
            drawer: AppDrawer(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Products'), findsOneWidget);
    expect(find.text('Customers'), findsOneWidget);
    expect(find.text('Purchases'), findsNothing);
    expect(find.text('Suppliers'), findsNothing);
    expect(find.text('Staff & Roles'), findsNothing);
    expect(find.text('Filtered for Biller permissions'), findsOneWidget);
  });

  testWidgets('MoreNavigationSheet shows all 8 modules for default Store Owner user', (tester) async {
    expect(EmployeeRole.fromApiValue('Store Owner'), EmployeeRole.owner);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: MoreNavigationSheet(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Products'), findsOneWidget);
    expect(find.text('Live Stock'), findsOneWidget);
    expect(find.text('Purchases'), findsOneWidget);
    expect(find.text('Customers'), findsOneWidget);
    expect(find.text('Suppliers'), findsOneWidget);
    expect(find.text('Staff & Roles'), findsOneWidget);
    expect(find.text('Storefront'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });
}
