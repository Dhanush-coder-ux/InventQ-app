import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_app/app.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_response_parser.dart';
import 'package:mobile_app/core/router/app_router.dart';
import 'package:mobile_app/core/storage/token_storage.dart';
import 'package:mobile_app/core/widgets/app_button.dart';
import 'package:mobile_app/core/widgets/app_text_field.dart';
import 'package:mobile_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:mobile_app/features/billing/data/providers/pos_controller.dart';
import 'package:mobile_app/features/billing/presentation/widgets/attach_customer_sheet.dart';
import 'package:mobile_app/features/products/data/repositories/product_repository.dart';
import 'package:mobile_app/features/sales/data/repositories/sales_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SocketHttpOverrides extends HttpOverrides {}

IOHttpClientAdapter _socketAdapter() => IOHttpClientAdapter(
  createHttpClient: () => _SocketHttpOverrides().createHttpClient(null),
);

Finder _field(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is AppTextField && w.label == label),
  matching: find.byType(EditableText),
);

Future<void> _waitFor(WidgetTester tester, String text) async {
  for (var attempt = 0; attempt < 80; attempt++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 50));
    });
    if (find.text(text).evaluate().isNotEmpty) return;
  }
  expect(find.text(text), findsWidgets);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  final hittable = finder.hitTestable();
  if (finder.evaluate().isNotEmpty && hittable.evaluate().isEmpty) {
    await tester.ensureVisible(finder.first);
  }
  for (
    var attempt = 0;
    attempt < 30 && hittable.evaluate().isEmpty;
    attempt++
  ) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 100));
    });
  }
  expect(hittable, findsWidgets);
  await tester.runAsync(() async {
    await tester.tap(hittable.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  });
}

Future<void> main() async {
  testWidgets(
    'live app signs in, renders shop records, creates a customer, reads inbox and signs out',
    (tester) async {
      final config = ApiConfig.fromEnvironment();
      expect(config.environment, AppEnvironment.production);
      expect(config.defaultDataMode, DataSourceMode.live);
      final host = Uri.parse(config.gatewayBaseUrl).host;
      expect(host, anyOf('127.0.0.1', '10.0.2.2', 'localhost'));
      SharedPreferences.setMockInitialValues({});
      final fontFetching = GoogleFonts.config.allowRuntimeFetching;
      GoogleFonts.config.allowRuntimeFetching = false;
      addTearDown(() => GoogleFonts.config.allowRuntimeFetching = fontFetching);
      tester.view.physicalSize = const Size(480, 1120);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final seedDio = Dio(BaseOptions(baseUrl: config.gatewayBaseUrl))
        ..httpClientAdapter = _socketAdapter();
      addTearDown(() => seedDio.close(force: true));
      final seed = ApiClient(seedDio);
      final stamp = DateTime.now().microsecondsSinceEpoch.toString();
      final email = 'm9-ui-$stamp@example.invalid';
      final password = 'M9-Audit-$stamp';
      final shopName = 'M9 UI $stamp';
      final productName = 'M9 Seed Product $stamp';
      final untrackedName = 'M9 Seed Service $stamp';
      final customerName = 'M9 UI Customer $stamp';
      final notificationTitle = 'M9 UI Inbox $stamp';
      Map<String, dynamic> dto(dynamic raw) =>
          ApiResponseParser.extractMap(raw)!;
      late final String shopId;
      late final String onlineId;
      late final String otp;

      await tester.runAsync(() async {
        final rules = dto(await seed.get('/auth/platforms/inventq/config'));
        final signupOtp = rules['require_signup_otp'] == true
            ? dto(
                await seed.post(
                  '/auth/otp/send',
                  data: {
                    'platform': 'inventq',
                    'email': email,
                    'purpose': 'SIGNUP',
                  },
                ),
              )['dev_otp']
            : null;
        if (rules['require_signup_otp'] == true) expect(signupOtp, isNotNull);
        final auth = dto(
          await seed.post(
            '/auth/signup',
            data: {
              'platform': 'inventq',
              'email': email,
              'password': password,
              'otp': ?signupOtp,
              'full_name': 'M9 UI Audit',
            },
          ),
        );
        seedDio.options.headers['Authorization'] =
            'Bearer ${auth['access_token']}';
        final shop = dto(
          await seed.post(
            '/shops',
            data: {
              'name': shopName,
              'user_id': auth['user']['id'],
              'city': 'Bengaluru',
              'category': 'grocery',
              'categories': ['grocery'],
              'is_active': true,
              'has_digital_store': true,
              'digital_store': {
                'store_slug': 'm9-ui-$stamp',
                'store_name': shopName,
              },
            },
          ),
        );
        shopId = shop['id'] as String;
        await seed.post('/sequences/init-shop', data: {'shop_id': shopId});
        final product = dto(
          await seed.post(
            '/products',
            data: {
              'shop_id': shopId,
              'name': productName,
              'category': 'general',
              'unit': 'pcs',
              'product_type': 'SIMPLE',
              'sell_price': 100,
              'mrp': 100,
              'gst_percent': 0,
              'have_tracking': true,
            },
          ),
        );
        final scope = {'shop_id': shopId};
        await seed.post(
          '/products',
          data: {
            ...scope,
            'name': untrackedName,
            'category': 'general',
            'unit': 'pcs',
            'product_type': 'SIMPLE',
            'sell_price': 50,
            'buy_price': 25,
            'mrp': 50,
            'gst_percent': 0,
            'have_tracking': false,
          },
        );
        await seed.post(
          '/inventory/stock-in',
          data: {
            ...scope,
            'product_id': product['id'],
            'sku': product['sku'],
            'qty': 3,
            'buy_price': 40,
            'offline_sell_price': 100,
            'online_sell_price': 100,
            'source_type': 'M9_UI_FIXTURE',
          },
        );
        await seed.post(
          '/products/activate',
          data: {'product_id': product['id']},
        );
        final cart = dto(
          await seed.post(
            '/orders/carts',
            data: {...scope, 'channel': 'ONLINE'},
          ),
        );
        final cartPath = '/orders/carts/${cart['cart_id']}';
        await seed.put(
          '$cartPath/items',
          queryParameters: scope,
          data: {'product_id': product['id'], 'qty': 1},
        );
        final order = dto(
          await seed.post(
            '$cartPath/checkout',
            queryParameters: scope,
            data: {
              'payment_splits': [
                {'payment_method': 'UPI', 'amount': 100},
              ],
            },
          ),
        );
        onlineId = order['id'] as String;
        await seed.patch(
          '/orders/$onlineId/status',
          queryParameters: scope,
          data: {'status': 'ACCEPTED'},
        );
        final dispatched = dto(
          await seed.patch(
            '/orders/$onlineId/status',
            queryParameters: scope,
            data: {'status': 'OUT_FOR_DELIVERY'},
          ),
        );
        otp = dispatched['delivery_otp'] as String;
        await seed.post(
          '/notifications/send',
          data: {
            'shop_id': shopId,
            'title': notificationTitle,
            'event_type': 'info',
            'user_message': 'Disposable M9 notification',
            'channel': 'IN_APP',
            'recipient_id': auth['user']['id'],
          },
        );
      });

      final storage = MemoryTokenStorage();
      final app = ProviderContainer(
        overrides: [tokenStorageProvider.overrideWithValue(storage)],
      );
      addTearDown(app.dispose);
      app.read(dioProvider).httpClientAdapter = _socketAdapter();
      app.read(refreshDioProvider).httpClientAdapter = _socketAdapter();

      await tester.pumpWidget(
        UncontrolledProviderScope(container: app, child: const InventQApp()),
      );
      await _waitFor(tester, 'Merchant Sign In');
      expect(find.text('Session Expired'), findsNothing);

      await tester.enterText(_field('Email *'), email);
      await tester.enterText(_field('Password *'), 'incorrect-$password');
      await _tap(tester, find.text('Sign In to Store'));
      await _waitFor(tester, 'Invalid email or password.');
      await _tap(tester, find.byTooltip('Dismiss notification'));
      await tester.enterText(_field('Password *'), password);
      await _tap(tester, find.text('Sign In to Store'));
      await _waitFor(tester, shopName);
      expect(app.read(authControllerProvider).currentShop?.id, shopId);
      await _waitFor(tester, 'NET PURCHASE');
      debugPrint('M9 UI checked sign-in and dashboard for shop $shopId');
      await tester.runAsync(() async {
        final sale = await app
            .read(salesRepositoryProvider)
            .getSaleById(onlineId);
        expect(
          sale?.items.single.name,
          anyOf(productName, '$productName (current catalog)'),
        );
      });

      final billingCustomerName = 'M9 Billing Customer $stamp';
      final billingPhone = '9${stamp.substring(stamp.length - 9)}';
      await tester.runAsync(() async {
        unawaited(
          showModalBottomSheet<void>(
            context: tester.element(find.text(shopName).first),
            isScrollControlled: true,
            builder: (_) => const AttachCustomerSheet(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      });
      await _tap(tester, find.byTooltip('Create New Customer'));
      await tester.enterText(_field('Full Name *'), billingCustomerName);
      await tester.enterText(
        _field('Mobile Number * (10 digits)'),
        billingPhone,
      );
      await _tap(tester, find.text('Save & Attach'));
      expect(find.text('City is required'), findsOneWidget);
      expect(find.text('Email is required'), findsOneWidget);
      await tester.ensureVisible(_field('City *'));
      await tester.enterText(_field('City *'), 'Bengaluru');
      final billingEmail = 'm9-billing-$stamp@example.invalid';
      await tester.ensureVisible(_field('Email *'));
      await tester.enterText(_field('Email *'), billingEmail);
      await _tap(tester, find.text('Save & Attach'));
      for (var attempt = 0; attempt < 80; attempt++) {
        if (app.read(posControllerProvider).customer.name ==
            billingCustomerName) {
          break;
        }
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          await tester.pump(const Duration(milliseconds: 100));
        });
      }
      final attached = app.read(posControllerProvider).customer;
      expect(attached.name, billingCustomerName);
      await tester.runAsync(() async {
        final persisted = dto(
          await seed.get(
            '/customers/${attached.id}',
            queryParameters: {'shop_id': shopId},
          ),
        );
        expect(persisted['city'], 'Bengaluru');
        expect(persisted['phone'], billingPhone);
        expect(persisted['email'], billingEmail);
        await tester.pump(const Duration(milliseconds: 400));
      });
      expect(find.byType(AttachCustomerSheet), findsNothing);
      await _waitFor(tester, 'Customer created and attached.');
      await _tap(tester, find.byTooltip('Dismiss notification'));

      await _tap(tester, find.text('More'));
      await _tap(tester, find.text('Products'));
      await _waitFor(tester, productName);
      await _waitFor(tester, untrackedName);
      await _waitFor(tester, 'All Products');
      final untrackedCard = find.text('Stock Not Tracking');
      await tester.scrollUntilVisible(
        untrackedCard,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await _tap(tester, untrackedCard);
      await _waitFor(tester, untrackedName);
      expect(find.text(productName), findsNothing);
      debugPrint(
        'M9 Stock Not Tracking card showed only the untracked product.',
      );
      await _tap(tester, find.text('Reset'));
      await _waitFor(tester, productName);
      await _tap(tester, find.text(productName).first);
      await _waitFor(tester, 'General & Pricing');
      expect(find.byTooltip('Delete Product'), findsNothing);
      await _tap(tester, find.byTooltip('Edit Product'));
      await _waitFor(tester, 'Update Product');
      final updatedProductName = '$productName Updated';
      await tester.enterText(_field('Product Title *'), updatedProductName);
      await _tap(tester, find.text('Update Product'));
      await _waitFor(tester, 'Product updated');
      await _tap(tester, find.byTooltip('Dismiss notification'));
      await _waitFor(tester, updatedProductName);
      await _tap(tester, find.byTooltip('Back'));
      await _waitFor(tester, 'Product Catalog');

      final variantProductName = 'M9 Tracked Variants $stamp';
      await _tap(tester, find.text('Add Product'));
      await _waitFor(tester, 'Add New Product');
      await tester.enterText(_field('Product Title *'), variantProductName);
      final productForm = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        _field('Product SKU *'),
        240,
        scrollable: productForm,
      );
      await tester.enterText(_field('Product SKU *'), 'M9-$stamp');
      await _tap(tester, find.text('Has Variants (Size, Color, Storage)'));
      await tester.scrollUntilVisible(
        find.text('Footwear'),
        240,
        scrollable: productForm,
      );
      await _tap(tester, find.text('Footwear'));
      final variantPrice = find
          .widgetWithText(TextFormField, 'Sell Price (₹)')
          .first;
      await tester.scrollUntilVisible(
        variantPrice,
        240,
        scrollable: productForm,
      );
      await tester.enterText(variantPrice, '90.50');
      final variantMrp = find
          .widgetWithText(TextFormField, 'Variant MRP (₹)')
          .first;
      await tester.ensureVisible(variantMrp);
      await tester.enterText(variantMrp, '100');
      await _tap(tester, find.text('Save Product'));
      await _waitFor(tester, 'Product created');
      await _tap(tester, find.byTooltip('Dismiss notification'));
      await tester.runAsync(() async {
        final records = ApiResponseParser.extractList(
          await seed.get('/products/shop/$shopId'),
        );
        final created = records.singleWhere(
          (row) => row['name'] == variantProductName,
        );
        expect(created['have_tracking'], isTrue);
        expect(created['product_type'], 'VARIANT');
        final variants = ApiResponseParser.extractList(created['variants']);
        expect(variants.length, greaterThan(1));
        final priced = variants.singleWhere(
          (row) => row['sell_price'] == 90.50,
        );
        expect(priced['mrp'], 100);
        final products = app.read(productRepositoryProvider);
        final detail = (await products.getProductById(
          created['id'] as String,
        ))!;
        final editedId = priced['id'] as String;
        final saved = await products.updateProduct(
          detail.copyWith(
            variants: [
              for (final variant in detail.variants)
                variant.id == editedId
                    ? variant.copyWith(sellingPrice: 92.75, mrp: 110)
                    : variant,
            ],
          ),
        );
        final edited = saved.variants.singleWhere((row) => row.id == editedId);
        expect(edited.sellingPrice, 92.75);
        expect(edited.mrp, 110);
        expect(saved.variants.length, detail.variants.length);
        debugPrint(
          'M9 created tracked variants and edited variant selling price and MRP.',
        );
      });
      await _tap(tester, find.byTooltip('Back'));

      await _tap(tester, find.text('More'));
      await _tap(tester, find.text('Customers'));
      await _waitFor(tester, 'Customers & Khata');
      await _tap(tester, find.text('Add Customer').first);
      await _waitFor(tester, 'Register Customer');
      await tester.enterText(_field('Full Name *'), customerName);
      await tester.ensureVisible(_field('Email Address'));
      await tester.enterText(
        _field('Email Address'),
        'm9-buyer-$stamp@example.invalid',
      );
      await _tap(tester, find.widgetWithText(AppButton, 'Register Customer'));
      expect(find.text('City is required'), findsOneWidget);
      await tester.ensureVisible(_field('City *'));
      await tester.enterText(_field('City *'), 'Bengaluru');
      await _tap(tester, find.widgetWithText(AppButton, 'Register Customer'));
      await _waitFor(tester, 'Customers & Khata');
      await _waitFor(tester, customerName);
      await _waitFor(tester, 'Customer created');
      await _tap(tester, find.byTooltip('Dismiss notification'));
      await tester.runAsync(() async {
        final list = await seed.get('/customers/shop/$shopId');
        final matches = ApiResponseParser.extractList(
          list,
        ).where((row) => row['full_name'] == customerName);
        expect(matches, hasLength(1));
        expect(matches.single['email'], 'm9-buyer-$stamp@example.invalid');
        debugPrint('M9 UI created persisted customer ${matches.single['id']}');
      });
      await _tap(
        tester,
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byTooltip('Back'),
        ),
      );
      await _waitFor(tester, shopName);
      await _tap(tester, find.byTooltip('Notifications'));
      await _waitFor(tester, notificationTitle);
      await _tap(tester, find.text('Mark all read'));
      await _waitFor(tester, 'Unread (0)');
      await tester.runAsync(() async {
        final inbox = dto(await seed.get('/notifications/shop/$shopId'));
        final notification = ApiResponseParser.extractList(
          inbox['notifications'],
        ).singleWhere((row) => row['title'] == notificationTitle);
        expect(notification['is_read'], isTrue);
        debugPrint(
          'M9 UI marked persisted notification ${notification['id']} read',
        );
      });
      await _tap(tester, find.byTooltip('Back'));

      final router = app.read(appRouterProvider);
      for (final (route, title) in [
        ('/suppliers', 'Suppliers & Vendors'),
        ('/employees', 'Staff & Roles'),
        ('/purchases', 'Purchases'),
        ('/inventory', 'Live Stock & Inventory'),
        ('/sales', 'Sales & Billing'),
        ('/digital-store', 'Digital Storefront'),
        ('/settings/custom-fields', 'Custom Fields'),
        ('/settings/dropdowns', 'Dropdown Settings'),
        ('/settings/activity-log', 'Activity Log'),
        ('/settings/printers', 'Printers & Receipt Templates'),
      ]) {
        await tester.runAsync(() async {
          unawaited(router.push<void>(route));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
        });
        await _waitFor(tester, title);
        expect(tester.takeException(), isNull);
        debugPrint('M9 rendered live route $route');
        await tester.runAsync(() async {
          router.pop();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
        });
      }
      await _waitFor(tester, shopName);

      final deliveryLink = Uri(
        path: '/verify-delivery',
        queryParameters: {'shop_id': shopId, 'order_id': onlineId, 'code': otp},
      ).toString();
      await tester.runAsync(() async {
        unawaited(router.push<void>(deliveryLink));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      });
      await _waitFor(tester, 'Verify Delivery');
      await _tap(tester, find.text('Confirm Delivery'));
      await _waitFor(tester, 'Delivered!');
      await tester.runAsync(() async {
        final order = dto(
          await seed.get(
            '/orders/$onlineId',
            queryParameters: {'shop_id': shopId},
          ),
        );
        expect(order['status'], 'DELIVERED');
        expect(order['delivery_otp'], isNull);
        debugPrint(
          'M9 merchant delivery link confirmed persisted order $onlineId',
        );
      });
      await _tap(tester, find.byTooltip('Back'));
      await _waitFor(tester, shopName);

      await _tap(tester, find.text('More'));
      await _tap(tester, find.text('Settings'));
      await _waitFor(tester, 'Settings & Configuration');
      await tester.enterText(find.byType(TextField).first, 'sign out');
      await tester.pump();
      await _tap(tester, find.text('Sign Out'));
      await _tap(
        tester,
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.text('Sign Out'),
            )
            .last,
      );
      await _waitFor(tester, 'Merchant Sign In');
      expect(find.text('Session Expired'), findsNothing);
      expect((await storage.readSession()).hasTokens, isFalse);

      await tester.runAsync(() async {
        router.go(deliveryLink);
        await tester.pump();
      });
      await _waitFor(tester, 'Verify Delivery');
      await _tap(tester, find.text('Confirm Delivery'));
      await _waitFor(tester, 'Sign in to the shop to confirm delivery.');
      expect((await storage.readSession()).hasTokens, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
    skip: !const bool.fromEnvironment('M9_LIVE_UI_TEST'),
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
