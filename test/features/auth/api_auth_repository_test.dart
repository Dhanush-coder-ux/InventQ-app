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
import 'package:mobile_app/core/notifications/app_toast.dart';
import 'package:mobile_app/core/storage/token_storage.dart';
import 'package:mobile_app/features/auth/data/models/auth_result_models.dart';
import 'package:mobile_app/features/auth/data/models/shop_model.dart';
import 'package:mobile_app/features/auth/data/repositories/api_auth_repository.dart';
import 'package:mobile_app/features/auth/data/repositories/auth_repository.dart';
import 'package:mobile_app/features/auth/presentation/controllers/auth_controller.dart';
import 'package:mobile_app/features/auth/presentation/screens/login_screen.dart';

String _testJwt({
  String userId = 'usr_live_1',
  String email = 'merchant@inventq.in',
  String role = 'OWNER',
  bool expired = false,
}) {
  final now = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
  final header = base64Url.encode(utf8.encode(jsonEncode({'alg': 'HS256'})));
  final payload = base64Url.encode(
    utf8.encode(
      jsonEncode({
        'sub': userId,
        'email': email,
        'name': 'Ravi Traders',
        'role': role,
        'type': 'access',
        'exp': expired ? now - 120 : now + 3600,
      }),
    ),
  );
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
  ) => handler(options);

  @override
  void close({bool force = false}) {}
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
  List<RequestOptions> requests,
})
_buildRepo(_RequestHandler handler) {
  const config = ApiConfig(
    environment: AppEnvironment.local,
    gatewayBaseUrl: 'http://127.0.0.1:8080/api/v1',
    enableHttpLogging: false,
  );
  final storage = MemoryTokenStorage();
  final requests = <RequestOptions>[];
  final refreshDio = Dio(BaseOptions(baseUrl: config.gatewayBaseUrl))
    ..httpClientAdapter = _FakeHttpAdapter((options) {
      requests.add(options);
      return handler(options);
    });
  final dio = Dio(BaseOptions(baseUrl: config.gatewayBaseUrl))
    ..httpClientAdapter = _FakeHttpAdapter((options) {
      requests.add(options);
      return handler(options);
    });

  dio.interceptors.addAll([
    AuthContextInterceptor(
      storage: storage,
      refreshDio: refreshDio,
      retryClientProvider: () => dio,
    ),
    ErrorInterceptor(),
  ]);

  return (
    repo: ApiAuthRepository(apiClient: ApiClient(dio), storage: storage),
    storage: storage,
    requests: requests,
  );
}

void main() {
  group('ApiAuthRepository (new inventq auth contract)', () {
    test(
      'signup posts verified payload, persists tokens and returns dev generated password',
      () async {
        final token = _testJwt();
        Map<String, dynamic>? capturedBody;
        final env = _buildRepo((options) async {
          if (options.method == 'POST' && options.path == '/auth/signup') {
            capturedBody = Map<String, dynamic>.from(options.data as Map);
            expect(options.headers['Authorization'], isNull);
            return _json({
              'access_token': token,
              'refresh_token': 'ref_signup',
              'token_type': 'bearer',
              'expires_in_seconds': 3600,
              'dev_generated_password': 'Gen#1234',
              'user': {
                'id': 'usr_live_1',
                'email': 'merchant@inventq.in',
                'full_name': 'Ravi Traders',
                'role': 'SUPER_ADMIN',
                'platform': 'inventq',
                'phone': '9876500001',
              },
            }, status: 201);
          }
          return _json({'detail': 'Not Found'}, status: 404);
        });

        final result = await env.repo.signUp(
          email: ' merchant@inventq.in ',
          password: 'secret123',
          otp: ' 654321 ',
          fullName: ' Ravi Traders ',
          phone: '9876500001',
        );

        expect(capturedBody, {
          'platform': 'inventq',
          'email': 'merchant@inventq.in',
          'password': 'secret123',
          'otp': '654321',
          'full_name': 'Ravi Traders',
          'phone': '9876500001',
        });
        expect(result.user?.id, 'usr_live_1');
        expect(result.user?.name, 'Ravi Traders');
        expect(result.devGeneratedPassword, 'Gen#1234');

        final saved = await env.storage.readSession();
        expect(saved.accessToken, token);
        expect(saved.refreshToken, 'ref_signup');
        expect(saved.userId, 'usr_live_1');
        expect(saved.userRole, 'SUPER_ADMIN');
        expect(saved.userEmail, 'merchant@inventq.in');
      },
    );

    test(
      'signin supports password and OTP bodies and stores session',
      () async {
        final token = _testJwt();
        final bodies = <Map<String, dynamic>>[];
        final env = _buildRepo((options) async {
          if (options.path == '/auth/signin') {
            bodies.add(Map<String, dynamic>.from(options.data as Map));
            expect(options.headers['Authorization'], isNull);
            return _json({
              'access_token': token,
              'refresh_token': 'ref_signin',
              'token_type': 'bearer',
              'expires_in_seconds': 3600,
              'user': {
                'id': 'usr_live_1',
                'email': 'merchant@inventq.in',
                'full_name': 'Ravi Traders',
                'role': 'SUPER_ADMIN',
                'platform': 'inventq',
              },
            });
          }
          return _json({'detail': 'Not Found'}, status: 404);
        });

        final pwdResult = await env.repo.signIn(
          email: 'merchant@inventq.in',
          password: 'secret123',
          shopId: 'shop_9',
        );
        expect(pwdResult.user?.role, 'SUPER_ADMIN');
        expect(bodies.first, {
          'platform': 'inventq',
          'email': 'merchant@inventq.in',
          'password': 'secret123',
          'shop_id': 'shop_9',
        });

        final otpResult = await env.repo.signIn(
          email: 'merchant@inventq.in',
          otp: '123456',
        );
        expect(otpResult.user?.id, 'usr_live_1');
        expect(bodies.last, {
          'platform': 'inventq',
          'email': 'merchant@inventq.in',
          'otp': '123456',
        });

        final saved = await env.storage.readSession();
        expect(saved.hasTokens, isTrue);
        expect(saved.refreshToken, 'ref_signin');
      },
    );

    test(
      'sendOtp, forgotPassword, resetPassword, changePassword and getPlatformConfig use new routes',
      () async {
        final env = _buildRepo((options) async {
          if (options.path == '/auth/otp/send') {
            return _json({
              'sent': true,
              'email': 'merchant@inventq.in',
              'platform': 'inventq',
              'purpose': 'SIGNIN',
              'expires_in_minutes': 10,
              'dev_otp': '111222',
            });
          }
          if (options.path == '/auth/forgot-password') {
            return _json({
              'sent': true,
              'email': 'merchant@inventq.in',
              'platform': 'inventq',
              'purpose': 'FORGOT_PASSWORD',
              'expires_in_minutes': 10,
              'dev_otp': '333444',
            });
          }
          if (options.path == '/auth/reset-password') {
            return _json({
              'reset': true,
              'email': 'merchant@inventq.in',
              'platform': 'inventq',
            });
          }
          if (options.path == '/auth/change-password') {
            return _json({
              'updated': true,
              'user_id': 'usr_live_1',
              'platform': 'inventq',
            });
          }
          if (options.path == '/auth/platforms/inventq/config') {
            return _json({
              'platform': 'inventq',
              'allow_signup': true,
              'allow_signin': true,
              'auto_create_on_signin': false,
              'signup_mode': 'EMAIL_AND_PASSWORD',
              'signin_mode': 'EMAIL_AND_PASSWORD',
            });
          }
          return _json({'detail': 'Not Found'}, status: 404);
        });

        final otp = await env.repo.sendOtp(
          email: 'merchant@inventq.in',
          purpose: OtpPurpose.signIn,
        );
        expect(otp.devOtp, '111222');

        final forgot = await env.repo.forgotPassword(
          email: 'merchant@inventq.in',
        );
        expect(forgot.devOtp, '333444');

        final reset = await env.repo.resetPassword(
          email: 'merchant@inventq.in',
          otp: '333444',
          newPassword: 'newpass123',
        );
        expect(reset.message, contains('updated'));

        final changed = await env.repo.changePassword(
          newPassword: 'newpass456',
        );
        expect(changed.message, contains('updated'));

        final config = await env.repo.getPlatformConfig();
        expect(config.platform, 'inventq');
        expect(config.signinMode, 'EMAIL_AND_PASSWORD');

        final byPath = {
          for (final r in env.requests)
            if (r.method == 'POST')
              r.path: Map<String, dynamic>.from(r.data as Map),
        };
        expect(byPath['/auth/otp/send'], {
          'platform': 'inventq',
          'email': 'merchant@inventq.in',
          'purpose': 'SIGNIN',
        });
        expect(byPath['/auth/forgot-password'], {
          'platform': 'inventq',
          'email': 'merchant@inventq.in',
        });
        expect(byPath['/auth/reset-password'], {
          'platform': 'inventq',
          'email': 'merchant@inventq.in',
          'otp': '333444',
          'new_password': 'newpass123',
        });
        expect(byPath['/auth/change-password'], {
          'platform': 'inventq',
          'new_password': 'newpass456',
        });
      },
    );

    test('fetchMe hydrates session from /auth/me profile', () async {
      final token = _testJwt();
      final env = _buildRepo((options) async {
        if (options.path == '/auth/me') {
          expect(options.headers['Authorization'], 'Bearer $token');
          return _json({
            'id': 'usr_live_1',
            'email': 'merchant@inventq.in',
            'full_name': 'Ravi Traders',
            'role': 'SUPER_ADMIN',
            'accessible_platforms': ['inventq'],
            'platform_login_counts': {'inventq': 2},
            'recent_logins': [],
          });
        }
        return _json({}, status: 404);
      });
      await env.storage.saveTokens(
        accessToken: token,
        refreshToken: 'ref_me',
        userId: 'usr_live_1',
        email: 'old@inventq.in',
        name: 'Old Name',
      );
      final me = await env.repo.fetchMe();
      expect(me.user?.email, 'merchant@inventq.in');
      expect(me.user?.name, 'Ravi Traders');
      final saved = await env.storage.readSession();
      expect(saved.userEmail, 'merchant@inventq.in');
      expect(saved.userName, 'Ravi Traders');
      expect(saved.userRole, 'SUPER_ADMIN');
    });

    test(
      'getUserShops, selectShop, createShop and signOut follow new shop-service contract',
      () async {
        final token = _testJwt();
        Map<String, dynamic>? capturedShopBody;
        final env = _buildRepo((options) async {
          if (options.path == '/auth/signin') {
            return _json({
              'access_token': token,
              'refresh_token': 'ref_1',
              'user': {
                'id': 'usr_live_1',
                'email': 'merchant@inventq.in',
                'full_name': 'Ravi Traders',
                'role': 'SUPER_ADMIN',
              },
            });
          }
          if (options.path == '/shops/user/usr_live_1') {
            expect(options.headers['Authorization'], 'Bearer $token');
            return _json({
              'user_id': 'usr_live_1',
              'count': 2,
              'items': [
                {
                  'id': 'shop_live_1',
                  'name': 'Ravi Mart',
                  'category': 'grocery',
                  'categories': ['grocery', 'bakery'],
                  'city': 'Bengaluru',
                  'address': 'Indiranagar',
                  'is_gst_registered': true,
                  'gst_number': '29ABCDE1234F1Z5',
                  'has_digital_store': true,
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
              'id': 'shop_live_2',
              'name': capturedShopBody!['name'],
              'categories': capturedShopBody!['categories'],
              'city': capturedShopBody!['city'],
              'is_deleted': false,
            }, status: 201);
          }
          return _json({'detail': 'Not Found'}, status: 404);
        });

        await env.repo.signIn(
          email: 'merchant@inventq.in',
          password: 'secret123',
        );

        final shops = await env.repo.getUserShops();
        expect(shops.length, 1);
        expect(shops.first.id, 'shop_live_1');
        expect(shops.first.gstin, '29ABCDE1234F1Z5');
        expect(shops.first.visibleOnline, isTrue);

        await env.repo.selectShop(shops.first);
        expect(await env.repo.getSavedShopId(), 'shop_live_1');

        final created = await env.repo.createShop(
          const ShopModel(
            id: '',
            name: 'Ravi Mart Express',
            category: 'grocery',
            addressLine: '100 Ft Road',
            city: 'Bengaluru',
            gstin: '29abcde1234f1z5',
            mobileNumbers: ['9876500001'],
          ),
        );
        expect(created.id, 'shop_live_2');
        expect(capturedShopBody, {
          'name': 'Ravi Mart Express',
          'user_id': 'usr_live_1',
          'city': 'Bengaluru',
          'category': 'grocery',
          'categories': ['grocery'],
          'address': '100 Ft Road',
          'phone': '9876500001',
          'is_active': true,
          'is_gst_registered': true,
          'gst_number': '29ABCDE1234F1Z5',
          'has_verified_badge': false,
          'has_digital_store': false,
        });
        expect(await env.repo.getSavedShopId(), 'shop_live_2');

        final requestCountBeforeSignOut = env.requests.length;
        await env.repo.signOut();
        expect((await env.storage.readSession()).hasTokens, isFalse);
        expect(env.requests.length, requestCountBeforeSignOut);
        expect(
          env.requests.where((r) => r.path.contains('/auth/revoke')),
          isEmpty,
        );
      },
    );

    test(
      'getCurrentUser returns null when access token expired without refresh token',
      () async {
        final env = _buildRepo((_) async => _json({}));
        await env.storage.saveTokens(
          accessToken: _testJwt(expired: true),
          userId: 'usr_live_1',
          email: 'merchant@inventq.in',
        );
        expect(await env.repo.getCurrentUser(), isNull);
        expect((await env.storage.readSession()).hasTokens, isFalse);
      },
    );
  });

  group('AuthController (new auth flows)', () {
    test(
      'signIn initializes shops, calls onShopScopeChanged, and switchShop persists shop',
      () async {
        final token = _testJwt();
        final env = _buildRepo((options) async {
          if (options.path == '/auth/signin') {
            return _json({
              'access_token': token,
              'refresh_token': 'ref_ctrl',
              'user': {
                'id': 'usr_live_1',
                'email': 'merchant@inventq.in',
                'full_name': 'Ravi Traders',
                'role': 'SUPER_ADMIN',
              },
            });
          }
          if (options.path == '/shops/user/usr_live_1') {
            return _json({
              'items': [
                {'id': 's1', 'name': 'Branch One'},
                {'id': 's2', 'name': 'Branch Two'},
              ],
            });
          }
          return _json({}, status: 404);
        });

        var scopeChanges = 0;
        final controller = AuthController(
          env.repo,
          onShopScopeChanged: () => scopeChanges++,
        );
        addTearDown(controller.dispose);
        await controller.initialize();

        final result = await controller.signIn(
          email: 'merchant@inventq.in',
          password: 'secret123',
        );
        expect(result, isNotNull);
        expect(controller.state.isAuthenticated, isTrue);
        expect(controller.state.currentShop?.id, 's1');
        expect(controller.state.availableShops.length, 2);
        expect(scopeChanges, 1);

        await controller.switchShop(controller.state.availableShops[1]);
        expect(controller.state.currentShop?.id, 's2');
        expect(await env.repo.getSavedShopId(), 's2');
        expect(scopeChanges, 2);

        await controller.logout();
        expect(controller.state.isAuthenticated, isFalse);
        expect((await env.storage.readSession()).hasTokens, isFalse);
      },
    );

    test('surfaces backend errors without corrupting auth state', () async {
      final env = _buildRepo((options) async {
        if (options.path == '/auth/signin') {
          return _json({'ui_msg': 'Invalid email or password.'}, status: 401);
        }
        return _json({}, status: 404);
      });

      final controller = AuthController(env.repo);
      addTearDown(controller.dispose);
      await controller.initialize();

      final result = await controller.signIn(
        email: 'merchant@inventq.in',
        password: 'wrong',
      );
      expect(result, isNull);
      expect(controller.state.isAuthenticated, isFalse);
      expect(controller.state.error, contains('Invalid email or password.'));
    });
  });

  group('LoginScreen (live mode)', () {
    testWidgets('shows network failures in the global toast overlay', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final env = _buildRepo((request) async {
        if (request.path == '/auth/signin') {
          throw DioException(
            requestOptions: request,
            type: DioExceptionType.connectionError,
          );
        }
        return _json({}, status: 404);
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDataModeProvider.overrideWith((_) => DataSourceMode.live),
            authRepositoryProvider.overrideWithValue(env.repo),
          ],
          child: MaterialApp(
            builder: (_, child) => AppToastHost(child: child!),
            home: const LoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, 'merchant@inventq.in');
      await tester.enterText(fields.at(1), 'test-password');
      await tester.tap(find.text('Sign In to Store'));
      await tester.pumpAndSettle();
      expect(
        find.text('Unable to reach server. Check your internet connection.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Dismiss notification'), findsOneWidget);
    });

    testWidgets('supports email OTP request and forgot-password reset flow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final env = _buildRepo((options) async {
        if (options.path == '/auth/otp/send') {
          return _json({
            'sent': true,
            'email': 'merchant@inventq.in',
            'platform': 'inventq',
            'purpose': 'SIGNIN',
            'dev_otp': '654321',
          });
        }
        if (options.path == '/auth/forgot-password') {
          return _json({
            'sent': true,
            'email': 'merchant@inventq.in',
            'dev_otp': '112233',
          });
        }
        if (options.path == '/auth/reset-password') {
          return _json({'reset': true});
        }
        return _json({}, status: 404);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDataModeProvider.overrideWith((_) => DataSourceMode.live),
            authRepositoryProvider.overrideWith((_) => env.repo),
          ],
          child: const MaterialApp(home: LoginScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sign in with Email OTP'), findsOneWidget);
      expect(find.text('Sign in with Email OTP'), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);

      // Toggle OTP sign-in mode and request an OTP.
      await tester.tap(find.text('Sign in with Email OTP'));
      await tester.pumpAndSettle();
      expect(find.text('Verification OTP *'), findsOneWidget);

      await tester.enterText(
        find.byType(TextFormField).first,
        'merchant@inventq.in',
      );
      await tester.tap(find.text('Send OTP'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final otpRequest = env.requests.lastWhere(
        (r) => r.path == '/auth/otp/send',
      );
      expect(otpRequest.data, {
        'platform': 'inventq',
        'email': 'merchant@inventq.in',
        'purpose': 'SIGNIN',
      });
      expect(find.textContaining('Resend OTP in'), findsOneWidget);
      expect(find.textContaining('Development OTP: 654321'), findsOneWidget);

      // Back to password mode then open Forgot Password.
      await tester.tap(find.text('Use password instead'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(find.text('Reset Password'), findsOneWidget);

      await tester.enterText(
        find.byType(TextFormField).first,
        'merchant@inventq.in',
      );
      await tester.tap(find.text('Send Reset OTP'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final forgotRequest = env.requests.lastWhere(
        (r) => r.path == '/auth/forgot-password',
      );
      expect(forgotRequest.data, {
        'platform': 'inventq',
        'email': 'merchant@inventq.in',
      });
      expect(find.text('Reset OTP *'), findsOneWidget);
      expect(find.text('New Password *'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(1), '112233');
      await tester.enterText(find.byType(TextFormField).at(2), 'newpass123');
      await tester.ensureVisible(find.text('Reset Password').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset Password').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final resetRequest = env.requests.lastWhere(
        (r) => r.path == '/auth/reset-password',
      );
      expect(resetRequest.data, {
        'platform': 'inventq',
        'email': 'merchant@inventq.in',
        'otp': '112233',
        'new_password': 'newpass123',
      });
      expect(find.text('Sign in with Email OTP'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
