import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Supported deployment environments for the inventQ Gateway.
enum AppEnvironment {
  local,
  dev,
  staging,
  production;

  static AppEnvironment fromString(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'dev':
      case 'development':
        return AppEnvironment.dev;
      case 'staging':
      case 'test':
        return AppEnvironment.staging;
      case 'prod':
      case 'production':
        return AppEnvironment.production;
      case 'local':
      default:
        return AppEnvironment.local;
    }
  }
}

/// Controls whether Riverpod repositories use offline fixtures or live HTTP APIs.
enum DataSourceMode { mock, live }

/// Compile-time and runtime configuration for backend HTTP & WebSocket calls.
/// Mirrors React `market-place/src/services/api/tokenManager.ts` +
/// `apiClient.ts` (gateway root always ends in `/api/v1`).
@immutable
class ApiConfig {
  final AppEnvironment environment;
  final String gatewayBaseUrl;
  final DataSourceMode defaultDataMode;
  final Duration connectTimeout;
  final Duration receiveTimeout;
  final bool enableHttpLogging;

  const ApiConfig({
    required this.environment,
    required this.gatewayBaseUrl,
    this.defaultDataMode = DataSourceMode.mock,
    this.connectTimeout = const Duration(seconds: 15),
    this.receiveTimeout = const Duration(seconds: 30),
    this.enableHttpLogging = kDebugMode,
  });

  /// Resolves settings from `--dart-define` flags with safe defaults so
  /// development builds can run offline against mocks or connect to Gateway.
  factory ApiConfig.fromEnvironment({bool? isAndroid}) {
    const envRaw = String.fromEnvironment('APP_ENV', defaultValue: 'local');
    const urlOverride = String.fromEnvironment('API_BASE_URL');
    const useMock = bool.fromEnvironment('USE_MOCK_DATA', defaultValue: true);

    final env = AppEnvironment.fromString(envRaw);
    final androidPlatform =
        isAndroid ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);
    final resolvedUrl = normalizeBaseUrl(
      urlOverride.trim().isNotEmpty
          ? urlOverride
          : defaultUrlFor(env, isAndroid: androidPlatform),
    );

    return ApiConfig(
      environment: env,
      gatewayBaseUrl: resolvedUrl,
      defaultDataMode: useMock ? DataSourceMode.mock : DataSourceMode.live,
      enableHttpLogging: kDebugMode,
    );
  }

  /// Default Gateway URL per environment, accounting for Android emulator's
  /// `10.0.2.2` loopback mapping. Gateway serves every service under `/api/v1`
  /// on port `8080`.
  static String defaultUrlFor(AppEnvironment env, {required bool isAndroid}) {
    switch (env) {
      case AppEnvironment.dev:
      case AppEnvironment.staging:
        return 'https://dev.gateway.inventq.in/api/v1';
      case AppEnvironment.production:
        return 'https://gateway.inventq.in/api/v1';
      case AppEnvironment.local:
        return isAndroid
            ? 'http://10.0.2.2:8080/api/v1'
            : 'http://127.0.0.1:8080/api/v1';
    }
  }

  /// Normalizes [baseUrl] the same way React `normalizeGatewayBaseUrl` does:
  /// trims trailing slashes and guarantees an `/api/v1` suffix.
  static String normalizeBaseUrl(String baseUrl) {
    var trimmed = baseUrl.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (trimmed.isEmpty) return trimmed;
    if (trimmed.endsWith('/api/v1')) return trimmed;
    if (trimmed.endsWith('/api')) return '$trimmed/v1';
    return '$trimmed/api/v1';
  }

  /// Mirrors React `apiClient.ts` `buildUrl` path cleaning: ensures a single
  /// leading `/` and strips an accidental `/api/v1` or legacy `/api` prefix
  /// because [gatewayBaseUrl] already ends in `/api/v1`.
  static String normalizeEndpoint(String endpoint) {
    var clean = endpoint.trim();
    if (clean == '/api/v1' || clean == '/api') {
      return '/';
    }
    if (clean.startsWith('/api/v1/')) {
      clean = clean.substring(7);
    } else if (clean.startsWith('/api/')) {
      clean = clean.substring(4);
    }
    if (!clean.startsWith('/')) {
      clean = '/$clean';
    }
    return clean;
  }

  /// Converts the HTTP(S) Gateway URL to a WS(S) URI. Gateway proxies
  /// notification sockets at `/ws/notifications/{shop_id}`.
  Uri webSocketUri(String path, {Map<String, String>? queryParameters}) {
    final normalizedPath = normalizeEndpoint(path);
    final httpUri = Uri.parse('$gatewayBaseUrl$normalizedPath');
    final wsScheme = httpUri.scheme == 'https' ? 'wss' : 'ws';
    return httpUri.replace(
      scheme: wsScheme,
      queryParameters: (queryParameters == null || queryParameters.isEmpty)
          ? null
          : queryParameters,
    );
  }
}

final apiConfigProvider = Provider<ApiConfig>((ref) {
  return ApiConfig.fromEnvironment();
});

final appDataModeProvider = StateProvider<DataSourceMode>((ref) {
  return ref.watch(apiConfigProvider).defaultDataMode;
});
