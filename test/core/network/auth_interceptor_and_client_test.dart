import 'dart:async';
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
    'name': 'Owner',
    'role': role,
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
  List<RequestOptions> refreshRequests,
}) _buildTestClient({
  required AuthSessionTokens initialSession,
  required MockHandler mainHandler,
  required MockHandler refreshHandler,
  SessionExpiredCallback? onSessionExpired,
}) {
  const config = ApiConfig(
    environment: AppEnvironment.local,
    gatewayBaseUrl: 'http://127.0.0.1:8080/api/v1',
    enableHttpLogging: false,
  );
  final storage = MemoryTokenStorage(initialSession);
  final refreshRequests = <RequestOptions>[];

  final refreshDio = Dio(BaseOptions(baseUrl: config.gatewayBaseUrl))
    ..httpClientAdapter = _FakeAdapter((options) {
      refreshRequests.add(options);
      return refreshHandler(options);
    });

  final dio = Dio(BaseOptions(baseUrl: config.gatewayBaseUrl))
    ..httpClientAdapter = _FakeAdapter(mainHandler);

  dio.interceptors.addAll([
    AuthContextInterceptor(
      storage: storage,
      refreshDio: refreshDio,
      retryClientProvider: () => dio,
      onSessionExpired: onSessionExpired,
    ),
    ErrorInterceptor(),
  ]);

  return (
    client: ApiClient(dio),
    storage: storage,
    refreshRequests: refreshRequests,
  );
}

void main() {
  final futureExp = (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) + 3600;
  final pastExp = (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) - 60;

  test('injects only Authorization on protected routes and omits it on public auth routes', () async {
    final validJwt = _jwtWithExp(futureExp);
    final capturedHeaders = <String, Map<String, dynamic>>{};

    final env = _buildTestClient(
      initialSession: AuthSessionTokens(
        accessToken: validJwt,
        refreshToken: 'ref_1',
        userId: 'usr_1',
        shopId: 'shop_1',
      ),
      mainHandler: (options) async {
        capturedHeaders[options.path] = Map<String, dynamic>.from(options.headers);
        return _jsonBody({'items': []});
      },
      refreshHandler: (_) async => _jsonBody({}),
    );

    await env.client.get('/inventory/shop/shop_1');
    await env.client.post('/auth/signin', data: {'email': 'a@b.com', 'password': 'secret'});
    await env.client.get('/auth/me');
    await env.client.get('/auth/platforms/inventq/config');

    final protectedHeaders = capturedHeaders['/inventory/shop/shop_1']!;
    expect(protectedHeaders['Authorization'], 'Bearer $validJwt');
    for (final key in protectedHeaders.keys) {
      expect(key.toLowerCase().startsWith('x-'), isFalse, reason: 'unexpected legacy header $key');
    }

    final signinHeaders = capturedHeaders['/auth/signin']!;
    expect(signinHeaders['Authorization'], isNull);

    final meHeaders = capturedHeaders['/auth/me']!;
    expect(meHeaders['Authorization'], 'Bearer $validJwt');

    final configHeaders = capturedHeaders['/auth/platforms/inventq/config']!;
    expect(configHeaders['Authorization'], isNull);
  });

  test('proactively refreshes expired JWT once across concurrent calls (single-flight) with body {refresh_token} only', () async {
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
        expect(options.data, {'refresh_token': 'ref_old'});
        expect(options.headers['Authorization'], isNull);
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
      env.client.get('/orders/shop/shop_1'),
      env.client.get('/customers/shop/shop_1'),
      env.client.get('/suppliers/shop/shop_1'),
    ]);

    expect(refreshCalls, 1);
    expect(env.refreshRequests.length, 1);
    final saved = await env.storage.readSession();
    expect(saved.accessToken, freshJwt);
    expect(saved.refreshToken, 'ref_new');
  });

  test('skips proactive refresh and never retries 401 on public auth routes', () async {
    final expiredJwt = _jwtWithExp(pastExp);
    int refreshCalls = 0;
    int mainCalls = 0;

    final env = _buildTestClient(
      initialSession: AuthSessionTokens(
        accessToken: expiredJwt,
        refreshToken: 'ref_old',
      ),
      refreshHandler: (_) async {
        refreshCalls++;
        return _jsonBody({'detail': 'should not be called'}, statusCode: 500);
      },
      mainHandler: (options) async {
        mainCalls++;
        expect(options.headers['Authorization'], isNull);
        return _jsonBody({'detail': 'Invalid credentials'}, statusCode: 401);
      },
    );

    await expectLater(
      () => env.client.post('/auth/signin', data: {'email': 'a@b.com', 'password': 'bad'}),
      throwsA(isA<UnauthorizedException>()),
    );

    expect(refreshCalls, 0);
    expect(mainCalls, 1);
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
      refreshHandler: (options) async {
        expect(options.data, {'refresh_token': 'ref_1'});
        return _jsonBody({
          'access_token': freshJwt,
          'refresh_token': 'ref_2',
        });
      },
      mainHandler: (options) async {
        orderHits++;
        if (orderHits == 1) {
          return _jsonBody({'detail': 'Token revoked'}, statusCode: 401);
        }
        expect(options.headers['Authorization'], 'Bearer $freshJwt');
        return _jsonBody({'id': 'ord_1'});
      },
    );

    final res = await env.client.get('/orders/ord_1');
    expect(orderHits, 2);
    expect((res as Map)['id'], 'ord_1');
  });

  test('leaves anonymous 401s to the request caller', () async {
    var expiredCallbacks = 0;
    final env = _buildTestClient(
      initialSession: const AuthSessionTokens(),
      mainHandler: (_) async => _jsonBody({}, statusCode: 401),
      refreshHandler: (_) async => _jsonBody({}),
      onSessionExpired: () async {
        expiredCallbacks++;
      },
    );
    await expectLater(
      env.client.get('/orders'),
      throwsA(isA<UnauthorizedException>()),
    );
    expect(env.refreshRequests, isEmpty);
    expect(expiredCallbacks, 0);
  });

  test('ignores a 401 from a request completed after sign-out', () async {
    final started = Completer<void>();
    final response = Completer<ResponseBody>();
    var expiredCallbacks = 0;
    final env = _buildTestClient(
      initialSession: AuthSessionTokens(
        accessToken: _jwtWithExp(futureExp),
        refreshToken: 'refresh',
      ),
      mainHandler: (_) {
        started.complete();
        return response.future;
      },
      refreshHandler: (_) async => _jsonBody({}),
      onSessionExpired: () async {
        expiredCallbacks++;
      },
    );
    final request = expectLater(
      env.client.get('/orders'),
      throwsA(isA<UnauthorizedException>()),
    );
    await started.future;
    await env.storage.clearAll();
    response.complete(_jsonBody({}, statusCode: 401));
    await request;
    expect(env.refreshRequests, isEmpty);
    expect(expiredCallbacks, 0);
  });

  test('leaves the session cleared when refresh finishes after sign-out', () async {
    final started = Completer<void>();
    final response = Completer<ResponseBody>();
    var expiredCallbacks = 0;
    final env = _buildTestClient(
      initialSession: AuthSessionTokens(
        accessToken: _jwtWithExp(futureExp),
        refreshToken: 'refresh',
      ),
      mainHandler: (_) async => _jsonBody({}, statusCode: 401),
      refreshHandler: (_) {
        started.complete();
        return response.future;
      },
      onSessionExpired: () async {
        expiredCallbacks++;
      },
    );
    final request = expectLater(
      env.client.get('/orders'),
      throwsA(isA<UnauthorizedException>()),
    );
    await started.future;
    await env.storage.clearAll();
    response.complete(_jsonBody({
      'access_token': _jwtWithExp(futureExp + 1000),
      'refresh_token': 'new-refresh',
    }));
    await request;
    expect((await env.storage.readSession()).hasTokens, isFalse);
    expect(expiredCallbacks, 0);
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
      () => env.client.get('/orders/shop/shop_1'),
      throwsA(isA<UnauthorizedException>()),
    );

    expect(expiredCallbacks, 1);
    final cleared = await env.storage.readSession();
    expect(cleared.hasTokens, isFalse);
    expect(cleared.shopId, isNull);
  });
}
