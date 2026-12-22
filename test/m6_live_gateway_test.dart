import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/api_response_parser.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/core/notifications/app_toast.dart';
import 'package:mobile_app/core/utils/pricing_calculator.dart';
import 'package:mobile_app/features/billing/data/models/payment_split_model.dart';
import 'package:mobile_app/features/billing/data/providers/pos_controller.dart';
import 'package:mobile_app/features/billing/data/repositories/api_billing_repository.dart';
import 'package:mobile_app/features/billing/presentation/screens/invoice_preview_screen.dart';
import 'package:mobile_app/features/billing/presentation/widgets/pos_cart_item_card.dart';
import 'package:mobile_app/features/billing/presentation/widgets/thermal_receipt_view.dart';
import 'package:mobile_app/features/customers/data/models/customer_ledger_model.dart';
import 'package:mobile_app/features/customers/data/repositories/api_customer_repository.dart';
import 'package:mobile_app/features/inventory/data/repositories/api_inventory_repository.dart';
import 'package:mobile_app/features/orders/data/models/order_model.dart';
import 'package:mobile_app/features/orders/data/repositories/api_order_repository.dart';
import 'package:mobile_app/features/orders/data/repositories/order_repository.dart';
import 'package:mobile_app/features/orders/presentation/widgets/create_return_request_sheet.dart';
import 'package:mobile_app/features/products/data/repositories/api_product_repository.dart';
import 'package:mobile_app/features/sales/data/models/return_request_model.dart';
import 'package:mobile_app/features/sales/data/models/sales_filter_model.dart';
import 'package:mobile_app/features/sales/data/providers/sales_list_controller.dart';
import 'package:mobile_app/features/sales/data/providers/return_controller.dart';
import 'package:mobile_app/features/sales/data/repositories/api_sales_repository.dart';
import 'package:mobile_app/features/sales/presentation/screens/sale_detail_screen.dart';

class _LiveHttpOverrides extends HttpOverrides {}

void main() => registerM6LiveTest();

void registerM6LiveTest({bool onDevice = false}) {
  testWidgets(
    'M6 disposable sale, payment and return through live Flutter code',
    (tester) async {
      final liveSale = await tester.runAsync(() async {
        final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8080/api/v1'))
          ..interceptors.add(ErrorInterceptor())
          ..httpClientAdapter = IOHttpClientAdapter(
            createHttpClient: () => _LiveHttpOverrides().createHttpClient(null),
          );
        addTearDown(() => dio.close(force: true));
        final api = ApiClient(dio);
        final stamp = DateTime.now().microsecondsSinceEpoch.toString();
        final label = 'M6 Smoke $stamp';
        Future<Map<String, dynamic>> post(
          String path,
          Map<String, dynamic> data,
        ) async =>
            ApiResponseParser.extractMap(await api.post(path, data: data))!;
        final email = 'm6-$stamp@example.invalid';
        final authConfig = ApiResponseParser.extractMap(
          await api.get('/auth/platforms/inventq/config'),
        );
        final otp = authConfig?['require_signup_otp'] == true
            ? (await post('/auth/otp/send', {
                'platform': 'inventq',
                'email': email,
                'purpose': 'SIGNUP',
              }))['dev_otp']
            : null;
        final auth = await post('/auth/signup', {
          'platform': 'inventq',
          'email': email,
          'otp': ?otp,
          'password': 'M6-Smoke-$stamp',
          'full_name': label,
        });
        dio.options.headers['Authorization'] = 'Bearer ${auth['access_token']}';
        final shop = await post('/shops', {
          'name': label,
          'user_id': (auth['user'] as Map)['id'],
          'city': 'Bengaluru',
          'categories': ['grocery'],
          'has_digital_store': true,
          'digital_store': {'store_slug': 'm6-$stamp', 'store_name': label},
        });
        final shopId = shop['id'] as String;
        final scope = {'shop_id': shopId};
        debugPrint('M6 disposable shop: $shopId');
        await post('/sequences/init-shop', scope);
        final product = await post('/products', {
          ...scope,
          'name': label,
          'category': 'general',
          'unit': 'kg',
          'mrp': 100,
          'sell_price': 100,
          'gst_percent': 0,
          'product_type': 'SIMPLE',
          'have_tracking': true,
        });
        final productId = product['id'] as String;
        await post('/inventory/stock-in', {
          ...scope,
          'product_id': productId,
          'sku': product['sku'],
          'qty': 10,
          'buy_price': 40,
          'offline_sell_price': 100,
          'source_type': 'M6_SMOKE_SETUP',
        });
        await post('/products/activate', {'product_id': productId});
        final customer = await post('/customers', {
          ...scope,
          'full_name': label,
          'email': 'buyer-$stamp@example.invalid',
          'city': 'Bengaluru',
          'credit_enabled': true,
          'credit_limit': 500,
          'payment_terms': '7_DAYS',
        });
        final customerId = customer['id'] as String;
        Future<Map<String, dynamic>> get(
          String path, [
          Map<String, dynamic>? params,
        ]) async => ApiResponseParser.extractMap(
          await api.get(path, queryParameters: params ?? scope),
        )!;
        Future<Object?> stock() async =>
            (await get('/inventory/product/$productId'))['total_available_qty'];
        expect(await stock(), 10);
        final customers = ApiCustomerRepository(
          apiClient: api,
          shopIdGetter: () => shopId,
        );
        final products = ApiProductRepository(
          apiClient: api,
          shopIdGetter: () => shopId,
        );
        final billing = ApiBillingRepository(
          apiClient: api,
          shopIdGetter: () => shopId,
          customerRepository: customers,
          productRepository: products,
        );
        final sales = ApiSalesRepository(
          apiClient: api,
          shopIdGetter: () => shopId,
        );
        final checkoutRequests = <RequestOptions>[];
        var dropFirstCheckoutResponse = true;
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              if (request.path.endsWith('/checkout')) {
                checkoutRequests.add(request);
              }
              handler.next(request);
            },
            onResponse: (response, handler) {
              if (dropFirstCheckoutResponse &&
                  response.requestOptions.path.endsWith('/checkout')) {
                dropFirstCheckoutResponse = false;
                handler.reject(
                  DioException(
                    requestOptions: response.requestOptions,
                    type: DioExceptionType.receiveTimeout,
                  ),
                );
                return;
              }
              handler.next(response);
            },
          ),
        );
        final pos = PosController(billing, initialIncludeGst: false);
        addTearDown(pos.dispose);
        final item = (await billing.searchProducts(label)).single;
        expect(item.unit.toLowerCase(), anyOf('kg', 'kilogram'));
        final buyer = (await billing.searchCustomers(
          label,
        )).singleWhere((c) => c.id == customerId);
        pos.attachCustomer(buyer);
        pos.addItem(item.copyWith(qty: 2));
        pos.setSinglePaymentMode(PaymentMode.cash);
        pos.addSplitPayment(PaymentMode.credit);
        pos.updatePaymentAmount(0, 100);
        pos.updatePaymentAmount(1, 100);
        expect(await pos.checkoutBill(), isNull);
        expect(await stock(), 8);
        final sale = await pos.checkoutBill();
        expect(sale, isNotNull, reason: pos.state.errorMessage);
        expect(sale!.calculationInfos.payable, 200);
        expect(sale.items.single.unit, item.unit);
        final orderId = sale.id;
        debugPrint('M6 checkout: ${sale.uiId} ($orderId)');
        expect(await stock(), 8);
        expect(checkoutRequests, hasLength(2));
        final sent = checkoutRequests.last;
        expect(sent.headers['X-Idempotency-Key'], isNotEmpty);
        expect(
          sent.headers['X-Idempotency-Key'],
          checkoutRequests.first.headers['X-Idempotency-Key'],
        );
        final replay = ApiResponseParser.extractMap(
          await api.post(
            sent.path,
            data: sent.data,
            queryParameters: sent.queryParameters,
            options: Options(
              headers: {'X-Idempotency-Key': sent.headers['X-Idempotency-Key']},
            ),
          ),
        );
        expect(replay?['id'], orderId);
        expect(await stock(), 8);
        final order = await get('/orders/$orderId');
        expect(order['remaining_amount'], 100);
        await expectLater(
          get('/orders/$orderId', {'shop_id': 'unused-m6-shop-$stamp'}),
          throwsA(
            isA<ApiException>().having((e) => e.statusCode, 'status', 404),
          ),
        );
        expect(
          (await customers.getCustomerOrders(customerId)).single.id,
          orderId,
        );
        expect(await customers.getClearingHistory(customerId), hasLength(1));
        await customers.recordPayment(
          PaymentCollectionRequest(
            customerId: customerId,
            orderId: orderId,
            invoiceNo: sale.uiId,
            amount: 100,
            paymentMethod: 'BANK',
          ),
        );
        expect((await get('/orders/$orderId'))['remaining_amount'], 0);
        expect(await customers.getClearingHistory(customerId), hasLength(2));
        final detail = (await sales.getSaleById(orderId))!;
        expect(detail.customer?.id, customerId);
        expect(detail.customer?.name, label);
        expect(detail.customer?.isWalkIn, false);
        expect(detail.canRefund && detail.canExchange, isTrue);
        final listedSale = (await sales.getSales()).singleWhere(
          (row) => row.id == orderId,
        );
        expect(listedSale.customer?.name, label);
        expect(detail.items.single.unit.toLowerCase(), anyOf('kg', 'kilogram'));
        final returned = await sales.processReturn(
          ReturnRequestModel(
            orderId: orderId,
            items: [
              ReturnItemSelection(
                itemId: detail.items.single.id,
                productId: productId,
                returnQty: 1,
              ),
            ],
            settlementPayments: const [
              PaymentSplitModel(mode: PaymentMode.cash, amount: 100),
            ],
          ),
        );
        expect(returned.items.single.returnedQuantity, 1);
        expect(returned.statusKey, 'PARTIALLY_RETURNED');
        expect(returned.canRefund && returned.canExchange, isTrue);
        expect(await stock(), 9);
        final records = await get('/orders/$orderId/returns-exchanges');
        final record = (records['items'] as List).single as Map;
        final persisted = await get(
          '/orders/returns-exchanges/${record['id']}',
        );
        expect(persisted['non_credit_amount'], 100);
        expect(returned.calculationInfos.payable, 100);
        expect(returned.returns.single.id, record['id']);
        expect(await customers.getClearingHistory(customerId), hasLength(3));
        final movements = await get('/stock-movements/shop/$shopId', {
          'source_id': orderId,
        });
        expect(
          (movements['items'] as List).map((m) => m['change_qty']),
          unorderedEquals([-2, 1]),
        );
        debugPrint(
          'M6 stock: 10 -> 8 -> 8 on retry -> 9 after return. Ledger: 1 -> 2 -> 3 entries.',
        );
        final onlineCart = await post('/orders/carts', {
          ...scope,
          'channel': 'ONLINE',
        });
        final onlineCartId = onlineCart['cart_id'];
        await api.put(
          '/orders/carts/$onlineCartId/items',
          queryParameters: scope,
          data: {'product_id': productId, 'qty': 1},
        );
        final online = ApiResponseParser.extractMap(
          await api.post(
            '/orders/carts/$onlineCartId/checkout',
            queryParameters: scope,
            data: {
              'payment_splits': [
                {'payment_method': 'UPI', 'amount': 100},
              ],
            },
          ),
        )!;
        final onlineId = online['id'] as String;
        final orders = ApiOrderRepository(
          apiClient: api,
          shopIdGetter: () => shopId,
          inventoryRepository: ApiInventoryRepository(
            apiClient: api,
            productRepository: products,
            shopIdGetter: () => shopId,
          ),
        );
        expect((await orders.getOrders()).single.id, onlineId);
        final accepted = await orders.updateOrderStatus(
          orderId: onlineId,
          newStatus: OrderStatus.accepted,
        );
        expect(accepted.status, OrderStatus.accepted);
        final dispatched = await orders.updateOrderStatus(
          orderId: onlineId,
          newStatus: OrderStatus.outForDelivery,
        );
        expect(dispatched.deliveryCode, matches(RegExp(r'^\d{6}$')));
        final delivered = await orders.verifyDeliveryOtp(
          orderId: onlineId,
          code: dispatched.deliveryCode!,
        );
        expect(delivered.status, OrderStatus.delivered);
        debugPrint(
          'M6 online order: ${delivered.uiId}, accepted, dispatched and delivered with OTP.',
        );
        final exchange = ReturnWizardController(sales, returned);
        addTearDown(exchange.dispose);
        exchange.toggleItem(returned.items.single);
        exchange.setReturnMode(ReturnMode.exchange);
        exchange.addReplacementItem(item.copyWith(qty: 1));
        final exchanged = await exchange.submitReturn();
        expect(exchanged, isNotNull, reason: exchange.state.errorMessage);
        expect(
          exchanged!.returns.map((r) => r.mode),
          unorderedEquals(['refund', 'exchange']),
        );
        expect(await stock(), 8);
        final exchangeHistory = await get('/orders/$orderId/returns-exchanges');
        final entry = (exchangeHistory['items'] as List)
            .cast<Map>()
            .singleWhere((r) => r['record_type'] == 'EXCHANGE');
        expect(entry['settlement_amount'], 0);
        expect(entry['returned_items'], hasLength(1));
        expect(entry['exchanged_items'], hasLength(1));
        final affectedSales = await sales.getSales(
          filters: const SalesFilterModel(returnsOnly: true),
        );
        final affectedSale = affectedSales.single;
        expect(affectedSale.id, orderId);
        expect(affectedSale.hasReturn, true);
        expect(affectedSale.hasExchange, true);
        expect(affectedSale.hasDiscount, false);

        final discountPos = PosController(billing, initialIncludeGst: false);
        addTearDown(discountPos.dispose);
        discountPos.addItem(item.copyWith(qty: 1));
        discountPos.setBillDiscount(DiscountMode.fixedAmount, 10);
        discountPos.setSinglePaymentMode(PaymentMode.cash);
        final discounted = await discountPos.checkoutBill();
        expect(discounted, isNotNull, reason: discountPos.state.errorMessage);
        final discountRow = (await sales.getSales()).singleWhere(
          (row) => row.id == discounted!.id,
        );
        expect(discountRow.calculationInfos.totalDiscountGiven, 10);
        expect(discountRow.hasDiscount, true);
        debugPrint(
          'M6 exchange: ${entry['ui_id']}, zero settlement and unchanged stock.',
        );
        return (
          sale: exchanged,
          invoice: sale,
          cartItem: item.copyWith(qty: 2),
          order: delivered,
          orders: orders,
          stamp: stamp,
        );
      });
      expect(liveSale, isNotNull);
      GoogleFonts.config.allowRuntimeFetching = onDevice;
      final live = liveSale!;
      final sale = live.sale;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PosCartItemCard(
              item: live.cartItem,
              onQtyChanged: (_) {},
              onDiscountChanged: (_, _) {},
              onRemove: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Unit'), findsOneWidget);
      final unitPicker = tester.widget<DropdownButton<String>>(
        find.byType(DropdownButton<String>),
      );
      expect(unitPicker.value, live.cartItem.unit);
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('thermal-receipt'),
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ThermalReceiptView(sale: live.invoice),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('2 ${live.cartItem.unit}'), findsOneWidget);
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('sale-detail'),
          overrides: [
            saleDetailProvider(sale.id).overrideWith((ref) async => sale),
          ],
          child: MaterialApp(home: SaleDetailScreen(saleId: sale.id)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(sale.customer!.name), findsOneWidget);
      expect(find.text('Walk-in Customer'), findsNothing);
      expect(find.text('Process Return / Exchange'), findsOneWidget);
      await tester.tap(find.text('Returns (${sale.returns.length})'));
      await tester.pumpAndSettle();
      for (final item in sale.returns) {
        expect(find.text(item.returnUiId), findsOneWidget);
      }
      expect(find.text('Refund'), findsOneWidget);
      expect(find.text('Exchange'), findsOneWidget);
      if (!onDevice) return;
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('online-return'),
          overrides: [orderRepositoryProvider.overrideWithValue(live.orders)],
          child: MaterialApp(
            builder: (_, child) => AppToastHost(child: child!),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => CreateReturnRequestSheet.show(
                    context: context,
                    order: live.order,
                  ),
                  child: const Text('Open return request'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open return request'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).first);
      await tester.enterText(
        find.byType(EditableText).last,
        'Disposable online return request',
      );
      final submit = find.text('Submit Return Request').last;
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(
        find.text('Return request submitted successfully!'),
        findsOneWidget,
      );
      final pending = await live.orders.getReturnRequests();
      expect(
        pending.any((request) => request.orderId == live.order.id),
        isTrue,
      );
      debugPrint(
        'M6 online return request submitted from Flutter and found in the live request list.',
      );
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('invoice'),
          child: MaterialApp(home: InvoicePreviewScreen(sale: live.invoice)),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Invoice #: ${live.invoice.uiId}'),
        findsOneWidget,
      );
      final output = File(
        '${Directory.systemTemp.path}\\InventQ-M6-${live.stamp}.pdf',
      );
      debugPrint('M6 print PDF target: ${output.path}');
      await tester.tap(find.byIcon(Icons.print));
      await tester.pump();
      final printed = await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(minutes: 3));
        while (DateTime.now().isBefore(deadline)) {
          if (await output.exists() && await output.length() > 1000) {
            final bytes = await output
                .openRead(0, 5)
                .expand((chunk) => chunk)
                .toList();
            return String.fromCharCodes(bytes) == '%PDF-';
          }
          await Future<void>.delayed(const Duration(milliseconds: 400));
        }
        return false;
      });
      expect(
        printed,
        isTrue,
        reason: 'Expected native PDF print output at ${output.path}',
      );
      debugPrint('M6 native print PDF verified: ${output.path}');
    },
    skip: !onDevice && !const bool.fromEnvironment('M6_LIVE_TEST'),
    timeout: const Timeout(Duration(minutes: 6)),
  );
}
