import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/api_response_parser.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/dashboard/data/models/dashboard_models.dart';
import 'package:mobile_app/features/dashboard/data/repositories/api_dashboard_repository.dart';
import 'package:mobile_app/features/notifications/data/repositories/notification_repository.dart';

void main() {
  test(
    'M7 dashboard and inbox use live Gateway data for a disposable shop',
    () async {
      const base = 'http://127.0.0.1:8080/api/v1';
      final dio = Dio(BaseOptions(baseUrl: base))
        ..interceptors.add(ErrorInterceptor());
      addTearDown(() => dio.close(force: true));
      final api = ApiClient(dio);
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final label = 'M7 Smoke $stamp';
      Future<Map<String, dynamic>> post(
        String path,
        Map<String, dynamic> body, {
        Map<String, dynamic>? query,
      }) async => ApiResponseParser.extractMap(
        await api.post(path, data: body, queryParameters: query),
      )!;
      final email = 'm7-$stamp@example.invalid';
      final config = ApiResponseParser.extractMap(
        await api.get('/auth/platforms/inventq/config'),
      );
      final otp = config?['require_signup_otp'] == true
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
        'password': 'M7-Smoke-$stamp',
        'full_name': label,
      });
      final userId = (auth['user'] as Map)['id'] as String;
      dio.options.headers['Authorization'] = 'Bearer ${auth['access_token']}';
      final shop = await post('/shops', {
        'name': label,
        'user_id': userId,
        'city': 'Bengaluru',
        'categories': ['grocery'],
      });
      final shopId = shop['id'] as String;
      final scope = {'shop_id': shopId};
      await post('/sequences/init-shop', scope);
      final product = await post('/products', {
        ...scope,
        'name': label,
        'category': 'general',
        'unit': 'pcs',
        'mrp': 100,
        'sell_price': 100,
        'gst_percent': 0,
        'product_type': 'SIMPLE',
        'have_tracking': true,
      });
      final productId = product['id'];
      await post('/inventory/stock-in', {
        ...scope,
        'product_id': productId,
        'sku': product['sku'],
        'qty': 5,
        'buy_price': 40,
        'offline_sell_price': 100,
        'source_type': 'M7_SMOKE_SETUP',
      });
      await post('/products/activate', {'product_id': productId});
      final cart = await post('/orders/carts', {
        ...scope,
        'channel': 'OFFLINE',
      });
      final cartId = cart['cart_id'];
      await api.put(
        '/orders/carts/$cartId/items',
        queryParameters: scope,
        data: {'product_id': productId, 'qty': 1},
      );
      final order = await post('/orders/carts/$cartId/checkout', {
        'payment_splits': [
          {'payment_method': 'CASH', 'amount': 100},
        ],
      }, query: scope);

      final dashboard = ApiDashboardRepository(apiClient: api);
      Future<DashboardData> load() => dashboard.getDashboardData(
        shopId: shopId,
        period: DashboardPeriod.all,
        isGstRegistered: false,
      );
      var data = await load();
      for (var retry = 0; data.kpis.totalOrders == 0 && retry < 12; retry++) {
        await Future<void>.delayed(const Duration(seconds: 1));
        data = await load();
      }
      expect(data.kpis.totalOrders, 1);
      expect(data.kpis.netRevenue, 100);
      expect(data.kpis.totalProfit, 60);
      expect(data.topProducts.single.id, productId);
      expect(data.recentSales.single.invoiceNo, order['ui_id']);
      expect(data.inventory.totalProducts, 1);
      expect(data.inventory.totalStockUnits, 4);
      expect(data.categorySales.single.amount, 100);
      final card = ApiResponseParser.extractMap(
        await api.get(
          '/analytics/services/order',
          queryParameters: {
            ...scope,
            'start_date': '1970-01-01',
            'include_gst': false,
          },
        ),
      );
      expect((card?['kpi'] as Map)['total_orders'], 1);
      final rawDashboard = ApiResponseParser.extractMap(
        await api.get(
          '/analytics/dashboard',
          queryParameters: {
            ...scope,
            'start_date': '1970-01-01',
            'include_gst': false,
          },
        ),
      )!;
      final salesTrend = ApiResponseParser.extractList(
        rawDashboard['sales_trend'],
      );
      expect(salesTrend, hasLength(1));
      expect(data.trendPoints.single.revenue, salesTrend.single['revenue']);
      expect(data.trendPoints.single.profit, salesTrend.single['profit']);
      final emptySupplier = await dashboard.getDashboardData(
        shopId: shopId,
        period: DashboardPeriod.all,
        supplierId: '00000000-0000-0000-0000-000000000000',
        isGstRegistered: false,
      );
      expect(emptySupplier.kpis.totalOrders, 0);
      expect(emptySupplier.kpis.displayedRevenue, 0);
      expect(emptySupplier.categorySales, isEmpty);
      await expectLater(
        dashboard.syncDashboard(shopId: shopId),
        throwsA(isA<ApiException>()),
      );

      final notifications = ApiNotificationRepository(
        apiClient: api,
        shopIdGetter: () => shopId,
        apiConfig: const ApiConfig(
          environment: AppEnvironment.local,
          gatewayBaseUrl: base,
          defaultDataMode: DataSourceMode.live,
        ),
      );
      await notifications.sendNotification(
        title: '$label broadcast',
        message: 'Disposable broadcast',
      );
      await notifications.sendNotification(
        title: '$label direct',
        message: 'Disposable direct message',
        userId: userId,
      );
      final unread = await notifications.getNotifications(
        userId: userId,
        unreadOnly: true,
      );
      final direct = unread.singleWhere(
        (item) => item.title == '$label direct',
      );
      expect(direct.message, 'Disposable direct message');
      expect(unread.any((item) => item.title == '$label broadcast'), isTrue);
      await notifications.markAsRead(direct.id);
      final afterRead = await notifications.getNotifications(
        userId: userId,
        unreadOnly: true,
      );
      expect(afterRead.any((item) => item.id == direct.id), isFalse);
      await notifications.markAllAsRead(userId: userId, shopId: shopId);
      expect(
        await notifications.getNotifications(userId: userId, unreadOnly: true),
        isEmpty,
      );
      final history = await notifications.getNotifications(userId: userId);
      expect(
        history.where((item) => item.title.startsWith(label)),
        hasLength(2),
      );
      expect(
        history.singleWhere((item) => item.id == direct.id).isRead,
        isTrue,
      );
      // ignore: avoid_print
      print(
        'M7 shop $shopId, sale ${order['ui_id']}; revenue 100, profit 60, both inbox messages persisted and read.',
      );
    },
    skip: !const bool.fromEnvironment('M7_LIVE_TEST'),
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
