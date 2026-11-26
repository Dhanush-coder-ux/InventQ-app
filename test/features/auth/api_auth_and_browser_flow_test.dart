import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/config/api_config.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/interceptors/auth_context_interceptor.dart';
import 'package:mobile_app/core/network/interceptors/error_interceptor.dart';
import 'package:mobile_app/core/storage/token_storage.dart';
import 'package:mobile_app/core/utils/browser_launcher.dart';
import 'package:mobile_app/features/auth/data/models/browser_auth_models.dart';
import 'package:mobile_app/features/auth/data/models/shop_model.dart';
import 'package:mobile_app/features/auth/data/repositories/api_auth_repository.dart';
import 'package:mobile_app/features/auth/data/repositories/auth_repository.dart';
import 'package:mobile_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:mobile_app/features/auth/presentation/screens/login_screen.dart';

String _testJwt({String userId = 'usr_live_1', String role = 'OWNER'}) {
  final exp = (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) + 3600;
  final header = base64Url.encode(utf8.encode(jsonEncode({'alg': 'RS256'})));
  final payload = base64Url.encode(utf8.encode(jsonEncode({
    'sub': userId,
    'user_id': userId,
    'email': 'merchant@inventq.in',
    'entity_name': 'Ravi Traders',
    'role': role,
    'version': '1',
    'exp': exp,
  })));
  return '$header.$payload.sig';
}

typedef _RequestHandler = Future<ResponseBody> Function(RequestOptions options);

class _FakeHttpAdapter implements HttpClientAdapter {
  final _RequestHandler handler;

  _FakeHttpAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

class _FakeBrowserLauncher implements IBrowserLauncher {
  final List<Uri> launchedUris = [];
  bool shouldSucceed = true;

  @override
  Future<bool> launchExternalUrl(Uri uri) async {
    launchedUris.add(uri);
    return shouldSucceed;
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

({
  ApiAuthRepository repo,
  MemoryTokenStorage storage,
}) _buildRepo(_RequestHandler handler) {
  const config = ApiConfig(
    environment: AppEnvironment.local,
    gatewayBaseUrl: 'http://127.0.0.1:8000/api',
    enableHttpLogging: false,
  );
  final storage = MemoryTokenStorage();
  final refreshDio = Dio(BaseOptions(baseUrl: config.gatewayBaseUrl))
    ..httpClientAdapter = _FakeHttpAdapter(handler);
  final dio = Dio(BaseOptions(baseUrl: config.gatewayBaseUrl))
    ..httpClientAdapter = _FakeHttpAdapter(handler);

  dio.interceptors.addAll([
    AuthContextInterceptor(
      storage: storage,
      refreshDio: refreshDio,
      config: config,
      retryClientProvider: () => dio,
    ),
    ErrorInterceptor(),
  ]);

  return (
    repo: ApiAuthRepository(
      apiClient: ApiClient(dio),
      storage: storage,
      config: config,
    ),
    storage: storage,
  );
}

void main() {
  group('ApiAuthRepository (Option B Browser DAuth & Shop Context)', () {
    test('startBrowserAuth, pollBrowserAuthStatus, getUserShops, createShop, and signOut work end-to-end', () async {
      final token = _testJwt();
      final recordedRequests = <String>[];
      Map<String, dynamic>? capturedShopBody;
      var pollCount = 0;

      final env = _buildRepo((options) async {
        recordedRequests.add('${options.method} ${options.path}');

        if (options.path == '/auth/login-url') {
          expect(options.queryParameters['service'], 'HYPERLOCAL-INVENTORY');
          expect(options.queryParameters['version'], '1');
          expect(options.queryParameters['flow_type'], 'signin');
          expect(options.queryParameters.containsKey('is_app'), isFalse);
          expect(options.queryParameters.containsKey('client_type'), isFalse);
          expect(options.queryParameters.containsKey('entity_type'), isFalse);
          expect(options.queryParameters.containsKey('platform'), isFalse);
          expect(options.queryParameters.containsKey('redirect_url'), isFalse);
          return _json({
            'signin_url': 'https://auth.debugger.in/authorize?ticket=t1',
            'temp_id': 'tmp_123',
            'expires_in': 300,
          });
        }

        if (options.path == '/auth/signup-url') {
          expect(options.queryParameters['service'], 'HYPERLOCAL-INVENTORY');
          expect(options.queryParameters['version'], '1');
          expect(options.queryParameters.containsKey('is_app'), isFalse);
          expect(options.queryParameters.containsKey('redirect_url'), isFalse);
          return _json({
            'signup_url': 'https://auth.debugger.in/signup?ticket=t2',
            'temp_id': 'tmp_456',
            'expires_in': 300,
          });
        }

        if (options.path == '/auth/poll-status') {
          pollCount++;
          if (pollCount == 1) {
            return _json({'status': 'pending', 'temp_id': 'tmp_123'});
          }
          return _json({
            'status': 'authenticated',
            'temp_id': 'tmp_123',
            'access_token': token,
            'refresh_token': 'ref_live_1',
            'user_id': 'usr_live_1',
            'email': 'merchant@inventq.in',
          });
        }

        if (options.path == '/shops/by/user/usr_live_1') {
          return _json({
            'data': [
              {
                'id': 'shop_live_1',
                'name': 'Ravi Mart',
                'categories': ['Groceries & Food'],
                'address': {'full_address': 'Indiranagar, Bengaluru', 'zip_code': '560038'},
                'business_infos': {
                  'type': 'SOLO_PROPRIETOR',
                  'gst_infos': {'registered': true, 'number': '29ABCDE1234F1Z5'},
                },
                'visible_online': true,
                'is_deleted': false,
              },
              {
                'id': 'shop_deleted',
                'name': 'Closed Branch',
                'is_deleted': true,
              },
            ],
          });
        }

        if (options.method == 'POST' && options.path == '/shops') {
          capturedShopBody = Map<String, dynamic>.from(options.data as Map);
          return _json({
            'data': {
              'id': 'shop_live_2',
              'name': capturedShopBody!['name'],
              'categories': capturedShopBody!['categories'],
              'address': capturedShopBody!['address'],
              'business_infos': capturedShopBody!['business_infos'],
              'visible_online': true,
            },
          });
        }

        if (options.path == '/auth/revoke') {
          expect((options.data as Map)['token'], token);
          return _json({'message': 'Token revoked successfully'});
        }

        return _json({}, status: 404);
      });

      final signInTicket = await env.repo.startBrowserAuth();
      expect(signInTicket.authUrl, 'https://auth.debugger.in/authorize?ticket=t1');
      expect(signInTicket.tempId, 'tmp_123');

      final signUpTicket = await env.repo.startBrowserAuth(isSignUp: true);
      expect(signUpTicket.authUrl, 'https://auth.debugger.in/signup?ticket=t2');

      final pending = await env.repo.pollBrowserAuthStatus('tmp_123');
      expect(pending.status, BrowserAuthPollStatus.pending);

      final authed = await env.repo.pollBrowserAuthStatus('tmp_123');
      expect(authed.status, BrowserAuthPollStatus.authenticated);
      expect(authed.user?.id, 'usr_live_1');
      expect(authed.user?.name, 'Ravi Traders');

      final shops = await env.repo.getUserShops();
      expect(shops.length, 1);
      expect(shops.first.id, 'shop_live_1');
      expect(shops.first.gstin, '29ABCDE1234F1Z5');

      await env.repo.selectShop(shops.first);
      expect(await env.repo.getSavedShopId(), 'shop_live_1');

      final created = await env.repo.createShop(
        const ShopModel(
          id: '',
          name: 'Ravi Mart Express',
          category: 'Electronics & Mobiles',
          addressLine: '100 Ft Road',
          city: 'Bengaluru',
          state: 'Karnataka',
          zipCode: '560038',
          gstin: '29ABCDE1234F1Z5',
        ),
      );
      expect(created.id, 'shop_live_2');
      expect(capturedShopBody!['business_infos']['currency'], 'INR');
      expect(capturedShopBody!['address']['zip_code'], '560038');
      expect(await env.repo.getSavedShopId(), 'shop_live_2');

      await env.repo.signOut();
      expect((await env.storage.readSession()).hasTokens, isFalse);
      expect(recordedRequests, contains('POST /auth/revoke'));
    });
  });

  group('AuthController & LoginScreen (Live Option B UI)', () {
    test('AuthController handles browser polling completion and shop switch invalidation', () async {
      final token = _testJwt();
      var pollAttempts = 0;
      final env = _buildRepo((options) async {
        if (options.path == '/auth/login-url') {
          return _json({
            'signin_url': 'https://auth.debugger.in/authorize?t=abc',
            'temp_id': 'tmp_ctrl',
            'expires_in': 300,
          });
        }
        if (options.path == '/auth/poll-status') {
          pollAttempts++;
          return _json({
            'status': 'authenticated',
            'access_token': token,
            'refresh_token': 'ref_ctrl',
          });
        }
        if (options.path == '/shops/by/user/usr_live_1') {
          return _json({
            'data': [
              {'id': 's1', 'name': 'Branch One'},
              {'id': 's2', 'name': 'Branch Two'},
            ],
          });
        }
        return _json({});
      });

      final launcher = _FakeBrowserLauncher();
      var scopeChanges = 0;
      final controller = AuthController(
        env.repo,
        browserLauncher: launcher,
        onShopScopeChanged: () => scopeChanges++,
        pollInterval: const Duration(seconds: 60),
      );
      addTearDown(controller.dispose);

      final started = await controller.startBrowserAuth();
      expect(started, isTrue);
      expect(launcher.launchedUris.single.toString(), 'https://auth.debugger.in/authorize?t=abc');
      expect(controller.state.isPollingBrowserAuth, isTrue);

      final done = await controller.pollBrowserAuthOnce();
      expect(done, isTrue);
      expect(pollAttempts, 1);
      expect(controller.state.isAuthenticated, isTrue);
      expect(controller.state.currentShop?.id, 's1');
      expect(scopeChanges, 1);

      await controller.switchShop(controller.state.availableShops[1]);
      expect(controller.state.currentShop?.id, 's2');
      expect(await env.repo.getSavedShopId(), 's2');
      expect(scopeChanges, 2);
    });

    testWidgets('LoginScreen renders Browser DAuth controls and waiting state in live mode', (tester) async {
      tester.view.physicalSize = const Size(360, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final env = _buildRepo((options) async {
        if (options.path == '/auth/login-url' || options.path == '/auth/signup-url') {
          return _json({
            'signin_url': 'https://auth.debugger.in/authorize?t=ui',
            'signup_url': 'https://auth.debugger.in/signup?t=ui',
            'temp_id': 'tmp_ui',
            'expires_in': 300,
          });
        }
        if (options.path == '/auth/poll-status') {
          return _json({'status': 'pending'});
        }
        return _json({});
      });

      final launcher = _FakeBrowserLauncher();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDataModeProvider.overrideWith((_) => DataSourceMode.live),
            authRepositoryProvider.overrideWith((_) => env.repo),
            browserLauncherProvider.overrideWith((_) => launcher),
          ],
          child: const MaterialApp(home: LoginScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sign In via Browser'), findsOneWidget);

      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();
      expect(find.text('Create Account via Browser'), findsOneWidget);

      await tester.tap(find.text('Create Account via Browser'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(launcher.launchedUris.length, 1);
      expect(find.text('Waiting for browser verification...'), findsOneWidget);
      expect(find.text('Reopen Browser'), findsOneWidget);
      expect(find.text('Check Status Now'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Create Account via Browser'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
