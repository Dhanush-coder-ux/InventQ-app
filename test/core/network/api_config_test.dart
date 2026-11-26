import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';

void main() {
  group('ApiConfig', () {
    test('resolves local URLs differently for Android vs desktop/iOS', () {
      expect(
        ApiConfig.defaultUrlFor(AppEnvironment.local, isAndroid: true),
        'http://10.0.2.2:8000/api',
      );
      expect(
        ApiConfig.defaultUrlFor(AppEnvironment.local, isAndroid: false),
        'http://127.0.0.1:8000/api',
      );
      expect(
        ApiConfig.defaultUrlFor(AppEnvironment.staging, isAndroid: true),
        'https://dev.gateway.inventq.in/api',
      );
      expect(
        ApiConfig.defaultUrlFor(AppEnvironment.production, isAndroid: true),
        'https://gateway.inventq.in/api',
      );
    });

    test('normalizes base URLs and endpoint /api prefixes', () {
      expect(
        ApiConfig.normalizeBaseUrl('http://10.0.2.2:8000/api///'),
        'http://10.0.2.2:8000/api',
      );
      expect(ApiConfig.normalizeEndpoint('/api/inventories/by/shop/s1'), '/inventories/by/shop/s1');
      expect(ApiConfig.normalizeEndpoint('orders/123'), '/orders/123');
      expect(ApiConfig.normalizeEndpoint('/api'), '/');
    });

    test('builds ws and wss URIs for notifications', () {
      const devConfig = ApiConfig(
        environment: AppEnvironment.dev,
        gatewayBaseUrl: 'https://dev.gateway.inventq.in/api',
      );
      final wssUri = devConfig.webSocketUri('/notifications/ws/SHOP/u1');
      expect(
        wssUri.toString(),
        'wss://dev.gateway.inventq.in/api/notifications/ws/SHOP/u1',
      );

      const localConfig = ApiConfig(
        environment: AppEnvironment.local,
        gatewayBaseUrl: 'http://10.0.2.2:8000/api',
      );
      expect(
        localConfig.webSocketUri('/api/notifications/ws/u1').toString(),
        'ws://10.0.2.2:8000/api/notifications/ws/u1',
      );
    });

    test('defaults appDataModeProvider to mock safely', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(appDataModeProvider), DataSourceMode.mock);
    });
  });
}
