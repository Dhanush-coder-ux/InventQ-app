import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/api_config.dart';
import '../storage/token_storage.dart';
import 'api_exception.dart';
import 'interceptors/auth_context_interceptor.dart';
import 'interceptors/error_interceptor.dart';

/// Shared HTTP client wrapping [Dio] with normalized Gateway paths, typed
/// [ApiException] errors, and automatic JWT/shop context injection.
class ApiClient {
  final Dio _dio;

  ApiClient(this._dio);

  Dio get rawDio => _dio;

  /// Resolves an image MIME type accepted by `inventq-utility-service`
  /// (`image/jpeg`, `image/png`, `image/webp`) from a local file path.
  static DioMediaType imageMediaTypeForPath(String path) {
    final lower = path.trim().toLowerCase();
    if (lower.endsWith('.png')) return DioMediaType('image', 'png');
    if (lower.endsWith('.webp')) return DioMediaType('image', 'webp');
    return DioMediaType('image', 'jpeg');
  }

  /// Creates a [MultipartFile] with an explicit image MIME content-type so
  /// FastAPI upload endpoints do not reject it as `application/octet-stream`.
  static Future<MultipartFile> multipartFileFromPath(String path) {
    return MultipartFile.fromFile(
      path,
      contentType: imageMediaTypeForPath(path),
    );
  }

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) {
    return _execute(
      () => _dio.get<dynamic>(
        ApiConfig.normalizeEndpoint(path),
        queryParameters: _cleanQuery(queryParameters),
        options: options,
        cancelToken: cancelToken,
      ),
    );
  }

  Future<dynamic> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) {
    return _execute(
      () => _dio.post<dynamic>(
        ApiConfig.normalizeEndpoint(path),
        data: data,
        queryParameters: _cleanQuery(queryParameters),
        options: options,
        cancelToken: cancelToken,
      ),
    );
  }

  Future<dynamic> put(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) {
    return _execute(
      () => _dio.put<dynamic>(
        ApiConfig.normalizeEndpoint(path),
        data: data,
        queryParameters: _cleanQuery(queryParameters),
        options: options,
        cancelToken: cancelToken,
      ),
    );
  }

  Future<dynamic> patch(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) {
    return _execute(
      () => _dio.patch<dynamic>(
        ApiConfig.normalizeEndpoint(path),
        data: data,
        queryParameters: _cleanQuery(queryParameters),
        options: options,
        cancelToken: cancelToken,
      ),
    );
  }

  Future<dynamic> delete(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) {
    return _execute(
      () => _dio.delete<dynamic>(
        ApiConfig.normalizeEndpoint(path),
        data: data,
        queryParameters: _cleanQuery(queryParameters),
        options: options,
        cancelToken: cancelToken,
      ),
    );
  }

  Future<dynamic> postMultipart(
    String path, {
    required FormData formData,
    Map<String, dynamic>? queryParameters,
    ProgressCallback? onSendProgress,
    CancelToken? cancelToken,
  }) {
    return _execute(
      () => _dio.post<dynamic>(
        ApiConfig.normalizeEndpoint(path),
        data: formData,
        queryParameters: _cleanQuery(queryParameters),
        options: Options(contentType: Headers.multipartFormDataContentType),
        onSendProgress: onSendProgress,
        cancelToken: cancelToken,
      ),
    );
  }

  Future<Uint8List> downloadBytes(
    String path, {
    dynamic data,
    String method = 'POST',
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.request<List<int>>(
        ApiConfig.normalizeEndpoint(path),
        data: data,
        queryParameters: _cleanQuery(queryParameters),
        cancelToken: cancelToken,
        options: Options(method: method, responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(response.data ?? const <int>[]);
    } on DioException catch (e) {
      throw ApiErrorParser.fromDioException(e);
    }
  }

  Future<dynamic> _execute(Future<Response<dynamic>> Function() call) async {
    try {
      final response = await call();
      return response.data;
    } on DioException catch (e) {
      throw ApiErrorParser.fromDioException(e);
    }
  }

  static Map<String, dynamic>? _cleanQuery(Map<String, dynamic>? params) {
    if (params == null || params.isEmpty) return null;
    final cleaned = <String, dynamic>{};
    for (final entry in params.entries) {
      if (entry.value != null) {
        cleaned[entry.key] = entry.value;
      }
    }
    return cleaned.isEmpty ? null : cleaned;
  }
}

/// Separate bare [Dio] used strictly for `POST /auth/refresh` so interceptor locks
/// cannot deadlock on themselves.
final refreshDioProvider = Provider<Dio>((ref) {
  final config = ref.watch(apiConfigProvider);
  return Dio(
    BaseOptions(
      baseUrl: config.gatewayBaseUrl,
      connectTimeout: config.connectTimeout,
      receiveTimeout: config.receiveTimeout,
      headers: const {'Content-Type': 'application/json'},
    ),
  );
});

/// Broadcasts an event whenever token refresh fails permanently and the local
/// session is cleared, allowing [AuthController] to react without circular deps.
final sessionExpiredControllerProvider = Provider<StreamController<void>>((
  ref,
) {
  final controller = StreamController<void>.broadcast();
  ref.onDispose(controller.close);
  return controller;
});

final sessionExpiredStreamProvider = Provider<Stream<void>>((ref) {
  return ref.watch(sessionExpiredControllerProvider).stream;
});

/// Optional callback hook invoked when refresh fails completely and tokens are wiped.
final sessionExpiredCallbackProvider = Provider<SessionExpiredCallback?>((ref) {
  final controller = ref.watch(sessionExpiredControllerProvider);
  return () async {
    if (!controller.isClosed) {
      controller.add(null);
    }
  };
});

final dioProvider = Provider<Dio>((ref) {
  final config = ref.watch(apiConfigProvider);
  final storage = ref.watch(tokenStorageProvider);
  final refreshDio = ref.watch(refreshDioProvider);
  final onExpired = ref.watch(sessionExpiredCallbackProvider);

  final dio = Dio(
    BaseOptions(
      baseUrl: config.gatewayBaseUrl,
      connectTimeout: config.connectTimeout,
      receiveTimeout: config.receiveTimeout,
      headers: const {'Content-Type': 'application/json'},
    ),
  );

  dio.interceptors.addAll([
    AuthContextInterceptor(
      storage: storage,
      refreshDio: refreshDio,
      retryClientProvider: () => dio,
      onSessionExpired: onExpired,
    ),
    ErrorInterceptor(),
    if (config.enableHttpLogging)
      InterceptorsWrapper(
        onResponse: (response, handler) {
          debugPrint(
            'Gateway ${response.requestOptions.method}: ${response.statusCode}',
          );
          handler.next(response);
        },
        onError: (error, handler) {
          debugPrint(
            'Gateway ${error.requestOptions.method}: ${error.response?.statusCode ?? error.type.name}',
          );
          handler.next(error);
        },
      ),
  ]);
  ref.onDispose(() => dio.close(force: true));

  return dio;
});

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(ref.watch(dioProvider));
});
