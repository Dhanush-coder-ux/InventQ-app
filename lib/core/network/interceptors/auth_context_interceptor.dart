import 'dart:async';
import 'package:dio/dio.dart';
import '../../config/api_config.dart';
import '../../constants/api_endpoints.dart';
import '../../storage/token_storage.dart';
import '../jwt_helper.dart';

typedef SessionExpiredCallback = Future<void> Function();

/// Dio interceptor aligned with `market-place/src/services/api/apiClient.ts`
/// & `tokenManager.ts` against the new inventq backend:
/// - Injects only `Authorization: Bearer <access_token>` for protected routes
/// - Proactively refreshes tokens within 30s of JWT `exp` using a single-flight lock
/// - Refresh request body is `{ "refresh_token": "..." }` only
/// - Retries failed `401` responses once after token refresh before expiring session
class AuthContextInterceptor extends Interceptor {
  static const String _retriedKey = '_auth_retried';

  final ITokenStorage _storage;
  final Dio _refreshDio;
  final Dio Function()? _retryClientProvider;
  final SessionExpiredCallback? _onSessionExpired;

  ({String token, Completer<String?> completer})? _pendingRefresh;

  AuthContextInterceptor({
    required ITokenStorage storage,
    required Dio refreshDio,
    Dio Function()? retryClientProvider,
    SessionExpiredCallback? onSessionExpired,
  })  : _storage = storage,
        _refreshDio = refreshDio,
        _retryClientProvider = retryClientProvider,
        _onSessionExpired = onSessionExpired;

  /// Public authentication routes that must not trigger token refresh or carry
  /// a Bearer token. `/auth/me` and `/auth/change-password` require auth.
  static bool isPublicAuthPath(String path) {
    final normalized = ApiConfig.normalizeEndpoint(path);
    if (RegExp(r'^/orders/[^/]+/verify-delivery$').hasMatch(normalized)) {
      return true;
    }
    if (normalized == ApiEndpoints.authMe ||
        normalized == ApiEndpoints.authChangePassword) {
      return false;
    }
    return normalized == ApiEndpoints.employeeActivate ||
        normalized == ApiEndpoints.authSignup ||
        normalized == ApiEndpoints.authSignin ||
        normalized == ApiEndpoints.authOtpSend ||
        normalized == ApiEndpoints.authForgotPassword ||
        normalized == ApiEndpoints.authResetPassword ||
        normalized == ApiEndpoints.authRefresh ||
        (normalized.startsWith('/auth/platforms/') &&
            normalized.endsWith('/config'));
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final isPublic = isPublicAuthPath(options.path);
    if (isPublic) {
      handler.next(options);
      return;
    }

    var session = await _storage.readSession();
    final token = session.accessToken;
    final refreshToken = session.refreshToken;
    if (options.extra[_retriedKey] == true) {
      if (token == null || options.headers['Authorization'] != 'Bearer $token') {
        handler.reject(DioException.requestCancelled(
          requestOptions: options,
          reason: 'Authentication session changed',
        ));
      } else {
        handler.next(options);
      }
      return;
    }

    if (token != null &&
        token.isNotEmpty &&
        JwtHelper.isExpired(token) &&
        refreshToken != null &&
        refreshToken.isNotEmpty) {
      final refreshed = await _refreshSingleFlight(
        refreshToken: refreshToken,
      );
      session = await _storage.readSession();
      final expectedToken = refreshed ?? token;
      if (session.accessToken != expectedToken ||
          (refreshed == null && session.refreshToken != refreshToken)) {
        handler.reject(DioException.requestCancelled(
          requestOptions: options,
          reason: 'Authentication session changed',
        ));
        return;
      }
    }

    _applyAuthHeader(options, session);
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final statusCode = err.response?.statusCode;
    final options = err.requestOptions;
    final alreadyRetried = options.extra[_retriedKey] == true;

    if (statusCode != 401 || alreadyRetried || isPublicAuthPath(options.path)) {
      handler.next(err);
      return;
    }

    final session = await _storage.readSession();
    final accessToken = session.accessToken;
    if (accessToken == null ||
        accessToken.isEmpty ||
        options.headers['Authorization'] != 'Bearer $accessToken') {
      // Anonymous requests and late responses from a signed-out session
      // cannot expire the current session.
      handler.next(err);
      return;
    }
    final refreshToken = session.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      await _expireSession(session);
      handler.next(err);
      return;
    }

    final newAccessToken = await _refreshSingleFlight(
      refreshToken: refreshToken,
    );

    if (newAccessToken == null) {
      await _expireSession(session);
      handler.next(err);
      return;
    }

    final updatedSession = await _storage.readSession();
    if (updatedSession.accessToken != newAccessToken) {
      handler.next(err);
      return;
    }
    options.extra[_retriedKey] = true;
    _applyAuthHeader(options, updatedSession);

    try {
      final retryDio = _retryClientProvider?.call() ?? _refreshDio;
      final retryResponse = await retryDio.fetch<dynamic>(options);
      handler.resolve(retryResponse);
    } on DioException catch (retryErr) {
      handler.next(retryErr);
    }
  }

  void _applyAuthHeader(RequestOptions options, AuthSessionTokens session) {
    final token = session.accessToken;
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
  }

  Future<String?> _refreshSingleFlight({required String refreshToken}) async {
    final pending = _pendingRefresh;
    if (pending != null && pending.token == refreshToken) {
      return pending.completer.future;
    }

    final completer = Completer<String?>();
    _pendingRefresh = (token: refreshToken, completer: completer);

    try {
      final response = await _refreshDio.post<dynamic>(
        ApiEndpoints.authRefresh,
        data: {'refresh_token': refreshToken},
      );

      final body = response.data;
      String? newAccess;
      String? newRefresh;
      if (body is Map) {
        final inner = body['data'] is Map ? body['data'] as Map : body;
        newAccess = inner['access_token']?.toString();
        newRefresh = inner['refresh_token']?.toString();
      }

      final currentSession = await _storage.readSession();
      if (newAccess == null ||
          newAccess.isEmpty ||
          currentSession.refreshToken != refreshToken) {
        completer.complete(null);
        return null;
      }

      await _storage.saveTokens(
        accessToken: newAccess,
        refreshToken: newRefresh,
      );
      completer.complete(newAccess);
      return newAccess;
    } catch (_) {
      completer.complete(null);
      return null;
    } finally {
      if (_pendingRefresh?.completer == completer) {
        _pendingRefresh = null;
      }
    }
  }

  Future<void> _expireSession(AuthSessionTokens failedSession) async {
    final currentSession = await _storage.readSession();
    if (currentSession.accessToken != failedSession.accessToken ||
        currentSession.refreshToken != failedSession.refreshToken) {
      return;
    }
    await _storage.clearAll();
    if (_onSessionExpired != null) {
      await _onSessionExpired();
    }
  }
}
