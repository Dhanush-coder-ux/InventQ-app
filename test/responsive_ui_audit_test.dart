import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/theme/app_theme.dart';
import 'package:mobile_app/core/utils/pricing_calculator.dart';
import 'package:mobile_app/core/widgets/app_bottom_sheet.dart';
import 'package:mobile_app/core/widgets/app_empty_state.dart';
import 'package:mobile_app/features/billing/presentation/screens/pos_screen.dart';
import 'package:mobile_app/features/billing/presentation/widgets/bill_discount_dialog.dart';
import 'package:mobile_app/features/customers/presentation/screens/customer_detail_screen.dart';
import 'package:mobile_app/features/customers/presentation/screens/customers_screen.dart';
import 'package:mobile_app/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:mobile_app/features/digital_store/presentation/screens/digital_store_screen.dart';
import 'package:mobile_app/features/employees/presentation/screens/employees_screen.dart';
import 'package:mobile_app/features/inventory/data/repositories/inventory_repository.dart';
import 'package:mobile_app/features/inventory/data/repositories/mock_inventory_repository.dart';
import 'package:mobile_app/features/inventory/presentation/screens/inventory_screen.dart';
import 'package:mobile_app/features/navigation/presentation/widgets/more_navigation_sheet.dart';
import 'package:mobile_app/features/notifications/presentation/screens/notifications_screen.dart';
import 'package:mobile_app/features/orders/data/models/order_model.dart';
import 'package:mobile_app/features/orders/presentation/screens/orders_screen.dart';
import 'package:mobile_app/features/orders/presentation/screens/return_requests_screen.dart';
import 'package:mobile_app/features/orders/presentation/widgets/verify_delivery_sheet.dart';
import 'package:mobile_app/features/products/data/repositories/mock_product_repository.dart';
import 'package:mobile_app/features/products/data/repositories/product_repository.dart';
import 'package:mobile_app/features/products/presentation/screens/products_screen.dart';
import 'package:mobile_app/features/products/presentation/widgets/pricing_calculator_card.dart';
import 'package:mobile_app/features/purchases/presentation/screens/purchases_screen.dart';
import 'package:mobile_app/features/sales/presentation/screens/sales_screen.dart';
import 'package:mobile_app/features/settings/presentation/screens/settings_screen.dart';
import 'package:mobile_app/features/suppliers/presentation/screens/suppliers_screen.dart';

const List<Size> kTargetScreenSizes = <Size>[
  Size(320, 568),
  Size(360, 800),
  Size(393, 873),
  Size(412, 915),
  Size(720, 1600),
];

void main() {
  Future<void> pumpAtSize(
    WidgetTester tester,
    Widget child,
    Size size, {
    EdgeInsets viewInsets = EdgeInsets.zero,
  }) async {
    final errors = <FlutterErrorDetails>[];
    final prevHandler = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details);
    };

    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;

    try {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            productRepositoryProvider.overrideWithValue(MockProductRepository()),
            inventoryRepositoryProvider.overrideWithValue(MockInventoryRepository()),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                viewInsets: viewInsets,
                padding: const EdgeInsets.only(top: 24, bottom: 16),
              ),
              child: child,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 200));

      final dynamic ex = tester.takeException();
      expect(ex, isNull, reason: 'Unexpected widget exception at $size: $ex');
      expect(
        errors,
        isEmpty,
        reason: 'Layout/Flutter errors at $size: ${errors.map((e) => e.exceptionAsString()).join('\n')}',
      );
    } finally {
      FlutterError.onError = prevHandler;
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    }
  }

  group('Multi-Viewport Responsive UI Audit', () {
    for (final size in kTargetScreenSizes) {
      testWidgets('DashboardScreen & PosScreen render cleanly at ${size.width.toInt()}x${size.height.toInt()}',
          (tester) async {
        await pumpAtSize(tester, const DashboardScreen(), size);
        await pumpAtSize(tester, const PosScreen(), size);
      });

      testWidgets('Orders, ReturnRequests & Sales render cleanly at ${size.width.toInt()}x${size.height.toInt()}',
          (tester) async {
        await pumpAtSize(tester, const OrdersScreen(), size);
        await pumpAtSize(tester, const ReturnRequestsScreen(), size);
        await pumpAtSize(tester, const SalesScreen(), size);
      });

      testWidgets('Products, Inventory & PricingCalculatorCard render cleanly at ${size.width.toInt()}x${size.height.toInt()}',
          (tester) async {
        await pumpAtSize(tester, const ProductsScreen(), size);
        await pumpAtSize(tester, const InventoryScreen(), size);
        await pumpAtSize(
          tester,
          const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: PricingCalculatorCard(
                sellingPrice: 1299.0,
                mrp: 1599.0,
                costPrice: 850.0,
                gstRate: 18.0,
                discountPercent: 10.0,
              ),
            ),
          ),
          size,
        );
      });

      testWidgets('Customers, Suppliers & Purchases render cleanly at ${size.width.toInt()}x${size.height.toInt()}',
          (tester) async {
        await pumpAtSize(tester, const CustomersScreen(), size);
        await pumpAtSize(tester, const CustomerDetailScreen(customerId: 'cust-101'), size);
        await pumpAtSize(tester, const SuppliersScreen(), size);
        await pumpAtSize(tester, const PurchasesScreen(), size);
      });

      testWidgets('DigitalStore, Employees, Notifications & Settings render cleanly at ${size.width.toInt()}x${size.height.toInt()}',
          (tester) async {
        await pumpAtSize(tester, const DigitalStoreScreen(), size);
        await pumpAtSize(tester, const EmployeesScreen(), size);
        await pumpAtSize(tester, const NotificationsScreen(), size);
        await pumpAtSize(tester, const SettingsScreen(), size);
      });
    }

    testWidgets('Dialogs, sheets, and empty state handle 320x568 + soft keyboard cleanly',
        (tester) async {
      const compactSize = Size(320, 568);
      const keyboardInsets = EdgeInsets.only(bottom: 240);

      await pumpAtSize(
        tester,
        const Scaffold(
          body: AppEmptyState(
            icon: Icons.inbox_outlined,
            title: 'No Records Found',
            description: 'Very compact pane test for empty state vertical scrolling.',
            actionText: 'Reset Filters',
          ),
        ),
        const Size(320, 220),
      );

      await pumpAtSize(
        tester,
        const Scaffold(
          body: MoreNavigationSheet(),
        ),
        compactSize,
      );

      await pumpAtSize(
        tester,
        Scaffold(
          body: BillDiscountDialog(
            currentSubtotal: 2500.0,
            initialMode: DiscountMode.fixedAmount,
            initialValue: 100.0,
            onApply: (_, _) {},
          ),
        ),
        compactSize,
        viewInsets: keyboardInsets,
      );

      final sampleOrder = OrderModel(
        id: 'ord-test-1',
        uiId: 'ORD-TEST',
        shopId: 'shop_1',
        origin: 'ONLINE',
        customerName: 'Test Buyer With Long Name',
        customerPhone: '9876543210',
        subtotal: 1450.0,
        grandTotal: 1450.0,
        status: OrderStatus.outForDelivery,
        paymentMethod: 'UPI',
        items: const [],
        createdAt: DateTime(2026, 11, 26),
        updatedAt: DateTime(2026, 11, 26),
      );

      await pumpAtSize(
        tester,
        Scaffold(
          body: AppBottomSheet(
            title: 'Verify Delivery (${sampleOrder.uiId})',
            child: VerifyDeliverySheet(order: sampleOrder),
          ),
        ),
        compactSize,
        viewInsets: keyboardInsets,
      );
    });
  });
}
