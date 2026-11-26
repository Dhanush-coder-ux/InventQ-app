import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import '../../config/api_config.dart';
import '../../constants/api_endpoints.dart';
import '../../storage/token_storage.dart';
import '../jwt_helper.dart';

typedef SessionExpiredCallback = Future<void> Function();

/// Dio interceptor reproducing `market-place/src/services/api/apiClient.ts`
/// & `tokenManager.ts`:
/// - Injects `Authorization`, `x-shop-id`, `x-user-id`, `x-user-infos`, `x-session-id`
/// - Proactively refreshes tokens within 30s of JWT `exp` using a single-flight lock
/// - Retries failed `401` responses once after token refresh before expiring session
class AuthContextInterceptor extends Interceptor {
  static const String _retriedKey = '_auth_retried';

  final ITokenStorage _storage;
  final Dio _refreshDio;
  final ApiConfig _config;
  final Dio Function()? _retryClientProvider;
  final SessionExpiredCallback? _onSessionExpired;

  Completer<String?>? _refreshCompleter;

  AuthContextInterceptor({
    required ITokenStorage storage,
    required Dio refreshDio,
    required ApiConfig config,
    Dio Function()? retryClientProvider,
    SessionExpiredCallback? onSessionExpired,
  })  : _storage = storage,
        _refreshDio = refreshDio,
        _config = config,
        _retryClientProvider = retryClientProvider,
        _onSessionExpired = onSessionExpired;

  static bool isPublicAuthPath(String path) {
    final normalized = ApiConfig.normalizeEndpoint(path);
    return normalized == ApiEndpoints.authLogin ||
        normalized == ApiEndpoints.authSignup ||
        normalized == ApiEndpoints.authLoginUrl ||
        normalized == ApiEndpoints.authSignupUrl ||
        normalized == ApiEndpoints.authCallback ||
        normalized == ApiEndpoints.authPollStatus ||
        normalized == ApiEndpoints.authVerify ||
        normalized == ApiEndpoints.authSigninVerify ||
        normalized == ApiEndpoints.authSignupVerify ||
        normalized == ApiEndpoints.authRefresh ||
        normalized == ApiEndpoints.authForgotPassword ||
        normalized == ApiEndpoints.authResetPassword;
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final isPublic = isPublicAuthPath(options.path);
    var session = await _storage.readSession();

    if (!isPublic &&
        session.accessToken != null &&
        JwtHelper.isExpired(session.accessToken!)) {
      if (session.refreshToken != null && session.refreshToken!.isNotEmpty) {
        final refreshed = await _refreshSingleFlight(
          refreshToken: session.refreshToken!,
          version: JwtHelper.extractVersion(session.accessToken!) ??
              _config.authKeyVersion,
        );
        if (refreshed != null) {
          session = await _storage.readSession();
        }
      }
    }

    _applyContextHeaders(options, session, includeAuth: !isPublic);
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
    final refreshToken = session.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      await _expireSession();
      handler.next(err);
      return;
    }

    final version = (session.accessToken != null
            ? JwtHelper.extractVersion(session.accessToken!)
            : null) ??
        JwtHelper.extractVersion(refreshToken) ??
        _config.authKeyVersion;

    final newAccessToken = await _refreshSingleFlight(
      refreshToken: refreshToken,
      version: version,
    );

    if (newAccessToken == null) {
      await _expireSession();
      handler.next(err);
      return;
    }

    final updatedSession = await _storage.readSession();
    options.extra[_retriedKey] = true;
    _applyContextHeaders(options, updatedSession, includeAuth: true);

    try {
      final retryDio = _retryClientProvider?.call() ?? _refreshDio;
      final retryResponse = await retryDio.fetch<dynamic>(options);
      handler.resolve(retryResponse);
    } on DioException catch (retryErr) {
      handler.next(retryErr);
    }
  }

  void _applyContextHeaders(
    RequestOptions options,
    AuthSessionTokens session, {
    required bool includeAuth,
  }) {
    final token = session.accessToken;
    if (includeAuth && token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }

    final shopId = session.validShopId ??
        (token != null ? JwtHelper.extractShopId(token) : null);
    if (shopId != null) {
      options.headers['x-shop-id'] = shopId;
    }

    final userId =
        session.userId ?? (token != null ? JwtHelper.extractUserId(token) : null);
    if (userId != null) {
      options.headers['x-user-id'] = userId;
    }

    if (session.sessionId != null && session.sessionId!.isNotEmpty) {
      options.headers['x-session-id'] = session.sessionId;
    }

    final email =
        session.userEmail ?? (token != null ? JwtHelper.extractEmail(token) : null);
    final name =
        session.userName ?? (token != null ? JwtHelper.extractName(token) : null);
    final role =
        session.userRole ?? (token != null ? JwtHelper.extractRole(token) : null);

    if (userId != null || email != null || name != null) {
      options.headers['x-user-infos'] = jsonEncode({
        'user_id': userId ?? '',
        'id': userId ?? '',
        'name': name ?? '',
        'email': email ?? '',
        'role': role ?? '',
      });
    }
  }

  Future<String?> _refreshSingleFlight({
    required String refreshToken,
    required String version,
  }) async {
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }

    final completer = Completer<String?>();
    _refreshCompleter = completer;

    try {
      final response = await _refreshDio.post<dynamic>(
        ApiEndpoints.authRefresh,
        data: {
          'refresh_token': refreshToken,
          'version': version,
        },
      );

      final body = response.data;
      String? newAccess;
      String? newRefresh;
      if (body is Map) {
        final inner = body['data'] is Map ? body['data'] as Map : body;
        newAccess = inner['access_token']?.toString();
        newRefresh = inner['refresh_token']?.toString();
      }

      if (newAccess == null || newAccess.isEmpty) {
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
      _refreshCompleter = null;
    }
  }

  Future<void> _expireSession() async {
    await _storage.clearAll();
    if (_onSessionExpired != null) {
      await _onSessionExpired();
    }
  }
}
