import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/interceptors/auth_context_interceptor.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/core/storage/token_storage.dart';

String _jwtWithExp(int expSeconds, {String userId = 'usr_1', String role = 'OWNER'}) {
  final header = base64Url.encode(utf8.encode(jsonEncode({'alg': 'RS256'})));
  final payload = base64Url.encode(utf8.encode(jsonEncode({
    'sub': userId,
    'user_id': userId,
    'email': 'owner@inventq.in',
    'entity_name': 'Owner',
    'role': role,
    'version': '1',
    'exp': expSeconds,
  })));
  return '$header.$payload.sig';
}

typedef MockHandler = Future<ResponseBody> Function(RequestOptions options);

class _FakeAdapter implements HttpClientAdapter {
  final MockHandler handler;

  _FakeAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonBody(dynamic payload, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

({
  ApiClient client,
  MemoryTokenStorage storage,
}) _buildTestClient({
  required AuthSessionTokens initialSession,
  required MockHandler mainHandler,
  required MockHandler refreshHandler,
  SessionExpiredCallback? onSessionExpired,
}) {
  const config = ApiConfig(
    environment: AppEnvironment.local,
    gatewayBaseUrl: 'http://127.0.0.1:8000/api',
    enableHttpLogging: false,
  );
  final storage = MemoryTokenStorage(initialSession);

  final refreshDio = Dio(BaseOptions(baseUrl: config.gatewayBaseUrl))
    ..httpClientAdapter = _FakeAdapter(refreshHandler);

  final dio = Dio(BaseOptions(baseUrl: config.gatewayBaseUrl))
    ..httpClientAdapter = _FakeAdapter(mainHandler);

  dio.interceptors.addAll([
    AuthContextInterceptor(
      storage: storage,
      refreshDio: refreshDio,
      config: config,
      retryClientProvider: () => dio,
      onSessionExpired: onSessionExpired,
    ),
    ErrorInterceptor(),
  ]);

  return (client: ApiClient(dio), storage: storage);
}

void main() {
  final futureExp = (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) + 3600;
  final pastExp = (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) - 60;

  test('injects Gateway context headers and omits Bearer on public auth login', () async {
    final validJwt = _jwtWithExp(futureExp);
    final capturedHeaders = <String, Map<String, dynamic>>{};

    final env = _buildTestClient(
      initialSession: AuthSessionTokens(
        accessToken: validJwt,
        refreshToken: 'ref_1',
        userId: 'usr_1',
        shopId: 'shop_abc',
        sessionId: 'sess_xyz',
      ),
      mainHandler: (options) async {
        capturedHeaders[options.path] = Map<String, dynamic>.from(options.headers);
        return _jsonBody({'data': []});
      },
      refreshHandler: (_) async => _jsonBody({}),
    );

    await env.client.get('/api/inventories/by/shop/shop_abc');
    await env.client.post('/auth/login', data: {'email': 'a@b.com', 'password': 'x'});

    final invHeaders = capturedHeaders['/inventories/by/shop/shop_abc']!;
    expect(invHeaders['Authorization'], 'Bearer $validJwt');
    expect(invHeaders['x-shop-id'], 'shop_abc');
    expect(invHeaders['x-user-id'], 'usr_1');
    expect(invHeaders['x-session-id'], 'sess_xyz');
    expect(invHeaders['x-user-infos'], contains('"role":"OWNER"'));

    final loginHeaders = capturedHeaders['/auth/login']!;
    expect(loginHeaders['Authorization'], isNull);
  });

  test('proactively refreshes expired JWT once across concurrent calls (single-flight)', () async {
    final expiredJwt = _jwtWithExp(pastExp);
    final freshJwt = _jwtWithExp(futureExp);
    int refreshCalls = 0;

    final env = _buildTestClient(
      initialSession: AuthSessionTokens(
        accessToken: expiredJwt,
        refreshToken: 'ref_old',
        shopId: 'shop_1',
      ),
      refreshHandler: (options) async {
        refreshCalls++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(options.path, '/auth/refresh');
        return _jsonBody({
          'access_token': freshJwt,
          'refresh_token': 'ref_new',
        });
      },
      mainHandler: (options) async {
        expect(options.headers['Authorization'], 'Bearer $freshJwt');
        return _jsonBody({'ok': true});
      },
    );

    await Future.wait([
      env.client.get('/orders/shop_1'),
      env.client.get('/customers/by/shop/shop_1'),
      env.client.get('/suppliers/by/shop/shop_1'),
    ]);

    expect(refreshCalls, 1);
    final saved = await env.storage.readSession();
    expect(saved.accessToken, freshJwt);
    expect(saved.refreshToken, 'ref_new');
  });

  test('retries once on reactive 401 and succeeds after refresh', () async {
    final validLookJwt = _jwtWithExp(futureExp);
    final freshJwt = _jwtWithExp(futureExp + 1000);
    int orderHits = 0;

    final env = _buildTestClient(
      initialSession: AuthSessionTokens(
        accessToken: validLookJwt,
        refreshToken: 'ref_1',
        shopId: 'shop_1',
      ),
      refreshHandler: (_) async => _jsonBody({
        'access_token': freshJwt,
        'refresh_token': 'ref_2',
      }),
      mainHandler: (options) async {
        orderHits++;
        if (orderHits == 1) {
          return _jsonBody({'detail': 'Token revoked'}, statusCode: 401);
        }
        expect(options.headers['Authorization'], 'Bearer $freshJwt');
        return _jsonBody({'data': {'id': 'ord_1'}});
      },
    );

    final res = await env.client.get('/orders/shop_1/ord_1');
    expect(orderHits, 2);
    expect((res as Map)['data']['id'], 'ord_1');
  });

  test('clears storage and invokes onSessionExpired when refresh fails on 401', () async {
    final validLookJwt = _jwtWithExp(futureExp);
    int expiredCallbacks = 0;

    final env = _buildTestClient(
      initialSession: AuthSessionTokens(
        accessToken: validLookJwt,
        refreshToken: 'bad_refresh',
        shopId: 'shop_1',
      ),
      refreshHandler: (_) async => _jsonBody({'detail': 'Invalid refresh'}, statusCode: 401),
      mainHandler: (_) async => _jsonBody({'detail': 'Token expired'}, statusCode: 401),
      onSessionExpired: () async {
        expiredCallbacks++;
      },
    );

    await expectLater(
      () => env.client.get('/orders/shop_1'),
      throwsA(isA<UnauthorizedException>()),
    );

    expect(expiredCallbacks, 1);
    final cleared = await env.storage.readSession();
    expect(cleared.hasTokens, isFalse);
    expect(cleared.shopId, isNull);
  });
}
