import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';

void main() {
  group('ApiConfig', () {
    test('resolves local and deployed gateway URLs ending in /api/v1', () {
      expect(
        ApiConfig.defaultUrlFor(AppEnvironment.local, isAndroid: true),
        'http://10.0.2.2:8080/api/v1',
      );
      expect(
        ApiConfig.defaultUrlFor(AppEnvironment.local, isAndroid: false),
        'http://127.0.0.1:8080/api/v1',
      );
      expect(
        ApiConfig.defaultUrlFor(AppEnvironment.dev, isAndroid: true),
        'https://dev.gateway.inventq.in/api/v1',
      );
      expect(
        ApiConfig.defaultUrlFor(AppEnvironment.staging, isAndroid: false),
        'https://dev.gateway.inventq.in/api/v1',
      );
      expect(
        ApiConfig.defaultUrlFor(AppEnvironment.production, isAndroid: true),
        'https://gateway.inventq.in/api/v1',
      );
    });

    test('normalizes base URLs the same way React normalizeGatewayBaseUrl does', () {
      expect(
        ApiConfig.normalizeBaseUrl('http://10.0.2.2:8080/api/v1///'),
        'http://10.0.2.2:8080/api/v1',
      );
      expect(
        ApiConfig.normalizeBaseUrl('http://10.0.2.2:8080'),
        'http://10.0.2.2:8080/api/v1',
      );
      expect(
        ApiConfig.normalizeBaseUrl('https://dev.gateway.inventq.in/api'),
        'https://dev.gateway.inventq.in/api/v1',
      );
      expect(
        ApiConfig.normalizeBaseUrl('https://gateway.inventq.in/api/v1/'),
        'https://gateway.inventq.in/api/v1',
      );
    });

    test('normalizes endpoint paths by stripping accidental /api/v1 or /api prefixes', () {
      expect(ApiConfig.normalizeEndpoint('/api/v1/inventory/shop/s1'), '/inventory/shop/s1');
      expect(ApiConfig.normalizeEndpoint('/api/orders/shop/s1'), '/orders/shop/s1');
      expect(ApiConfig.normalizeEndpoint('orders/123'), '/orders/123');
      expect(ApiConfig.normalizeEndpoint('/api'), '/');
      expect(ApiConfig.normalizeEndpoint('/api/v1'), '/');
    });

    test('builds ws and wss URIs for the gateway notification proxy', () {
      const devConfig = ApiConfig(
        environment: AppEnvironment.dev,
        gatewayBaseUrl: 'https://dev.gateway.inventq.in/api/v1',
      );
      final wssUri = devConfig.webSocketUri('/ws/notifications/SHOP_1');
      expect(
        wssUri.toString(),
        'wss://dev.gateway.inventq.in/api/v1/ws/notifications/SHOP_1',
      );

      const localConfig = ApiConfig(
        environment: AppEnvironment.local,
        gatewayBaseUrl: 'http://10.0.2.2:8080/api/v1',
      );
      expect(
        localConfig.webSocketUri('/api/v1/ws/notifications/u1').toString(),
        'ws://10.0.2.2:8080/api/v1/ws/notifications/u1',
      );
    });

    test('defaults appDataModeProvider to mock safely', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(appDataModeProvider), DataSourceMode.mock);
    });
  });
}
