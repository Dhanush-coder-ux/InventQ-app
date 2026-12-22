import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/features/notifications/data/providers/notification_providers.dart';
import 'package:mobile_app/features/notifications/data/repositories/notification_repository.dart';

typedef _Handler = Future<ResponseBody> Function(RequestOptions options);

class _FakeAdapter implements HttpClientAdapter {
  final _Handler handler;

  _FakeAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);

  @override
  void close({bool force = false}) {}
}

class _FakeSocketSession implements NotificationSocketSession {
  final StreamController<dynamic> controller =
      StreamController<dynamic>.broadcast();
  final List<String> sentMessages = [];
  bool closed = false;

  @override
  Stream<dynamic> get stream => controller.stream;

  @override
  void sendText(String text) {
    sentMessages.add(text);
  }

  @override
  Future<void> close() async {
    closed = true;
    await controller.close();
  }
}

ResponseBody _json(dynamic body, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

ApiNotificationRepository _buildRepo(
  _Handler handler, {
  AppEnvironment env = AppEnvironment.local,
  NotificationSocketConnector? connector,
}) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:8000/api'))
    ..httpClientAdapter = _FakeAdapter(handler)
    ..interceptors.add(ErrorInterceptor());
  return ApiNotificationRepository(
    apiClient: ApiClient(dio),
    apiConfig: ApiConfig(
      environment: env,
      gatewayBaseUrl: 'http://127.0.0.1:8000/api',
      defaultDataMode: DataSourceMode.live,
    ),
    socketConnector: connector,
    shopIdGetter: () => 'shop_1',
  );
}

void main() {
  group('ApiNotificationRepository & NotificationsNotifier', () {
    test(
      'loads the shop inbox and retains system alerts in production',
      () async {
        RequestOptions? captured;
        final sampleItems = [
          {
            'id': 'n1',
            'title': 'New Online Order Received',
            'user_message': 'Order #9901',
            'type': 'info',
            'is_read': false,
            'created_at': '2026-02-18T10:00:00Z',
            'detailed_content': {
              'raw_payload': {'order_id': 'ord_9901', 'origin': 'ONLINE'},
            },
          },
          {
            'id': 'n2',
            'title': 'Product Updated',
            'message': 'SKU updated in ERP',
            'type': 'info',
            'is_read': true,
            'created_at': '2026-02-18T09:00:00Z',
            'additional_metadata': {
              'product_id': 'prod_1',
              'origin': 'OFFLINE',
            },
          },
        ];

        final devRepo = _buildRepo((req) async {
          captured = req;
          return _json({'notifications': sampleItems});
        });
        final devList = await devRepo.getNotifications(
          userId: 'usr_1',
          shopId: 'shop_1',
        );
        expect(captured?.path, '/notifications/shop/shop_1');
        expect(captured?.queryParameters['offset'], 0);
        expect(captured?.queryParameters['limit'], 200);
        expect(captured?.queryParameters['environment'], isNull);
        expect(devList, hasLength(2));
        expect(devList.first.orderId, 'ord_9901');
        expect(devList.first.message, 'Order #9901');
        expect(devList.first.origin, 'ONLINE');

        final prodRepo = _buildRepo(
          (req) async => _json(sampleItems),
          env: AppEnvironment.production,
        );
        final prodList = await prodRepo.getNotifications(
          userId: 'usr_1',
          shopId: 'shop_1',
        );
        expect(prodList, hasLength(2));
        expect(prodList.map((e) => e.id), containsAll(['n1', 'n2']));
      },
    );

    test(
      'marks unread notifications in shop and rejects unsupported deletion',
      () async {
        final calls = <String>[];
        final repo = _buildRepo((req) async {
          calls.add('${req.method} ${req.path}');
          if (req.method == 'GET') {
            expect(req.queryParameters['unread_only'], true);
            return _json({
              'notifications': [
                {'id': 'public'},
                {'id': 'mine', 'recipient_id': 'usr_1'},
                {'id': 'other', 'recipient_id': 'other'},
              ],
            });
          }
          expect(req.queryParameters['shop_id'], 'shop_1');
          return _json({});
        });
        await repo.markAsRead('n1');
        await repo.markAllAsRead(userId: 'usr_1', shopId: 'shop_1');
        await expectLater(
          repo.deleteNotification('n1'),
          throwsA(isA<ApiException>()),
        );
        await expectLater(
          repo.clearAll(userId: 'usr_1', shopId: 'shop_1'),
          throwsA(isA<ApiException>()),
        );
        expect(calls, [
          'PATCH /notifications/n1/read',
          'GET /notifications/shop/shop_1',
          'PATCH /notifications/public/read',
          'PATCH /notifications/mine/read',
        ]);
      },
    );
    test(
      'buildWebSocketUri and live NotificationsNotifier stream & sync callbacks',
      () async {
        final fakeSocket = _FakeSocketSession();
        Uri? connectedUri;
        var analyticsSyncTriggered = 0;

        final repo = _buildRepo(
          (req) async {
            if (req.method == 'GET' &&
                req.path == '/notifications/shop/shop_1') {
              return _json([
                {
                  'id': 'n_rest',
                  'title': 'Existing Alert',
                  'message': 'Loaded from Mongo',
                  'is_read': false,
                  'created_at': '2026-02-18T08:00:00Z',
                },
              ]);
            }
            return _json({'status': 'success'});
          },
          connector: (uri) async {
            connectedUri = uri;
            return fakeSocket;
          },
        );

        final notifier = NotificationsNotifier(
          repository: repo,
          userId: 'usr_1',
          shopId: 'shop_1',
          tokenGetter: () async => 'jwt_abc',
          onAnalyticsSync: () => analyticsSyncTriggered++,
        );
        addTearDown(notifier.dispose);

        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(
          connectedUri.toString(),
          'ws://127.0.0.1:8000/api/ws/notifications/shop_1',
        );
        expect(notifier.state.map((e) => e.id), contains('n_rest'));

        // Ignore heartbeat pong
        fakeSocket.controller.add('pong');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(notifier.state, hasLength(1));

        // Receive live WebSocket notification including analytics_sync metadata
        fakeSocket.controller.add(
          jsonEncode({
            'id': 'n_ws_1',
            'title': 'Analytics Sync Complete',
            'message': 'Dashboard updated',
            'type': 'success',
            'is_read': false,
            'additional_metadata': {
              'type': 'analytics_sync',
              'shop_id': 'shop_1',
            },
          }),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(notifier.state.first.id, 'n_ws_1');
        expect(notifier.state.first.type, AppNotificationType.success);
        expect(analyticsSyncTriggered, 1);

        await notifier.markAsRead('n_ws_1');
        expect(notifier.state.first.isRead, isTrue);

        await expectLater(notifier.clearAll(), throwsA(isA<ApiException>()));
        expect(notifier.state, isNotEmpty);
      },
    );

    test('notificationsProvider uses seeded fixtures in mock mode', () {
      final container = ProviderContainer(
        overrides: [
          appDataModeProvider.overrideWith((ref) => DataSourceMode.mock),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(notificationRepositoryProvider), isNull);
      expect(container.read(notificationsProvider), isNotEmpty);
      expect(container.read(unreadNotificationsCountProvider), greaterThan(0));
    });
  });
}
