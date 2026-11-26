import 'package:dio/dio.dart';
import '../api_exception.dart';

/// Translates raw [DioException] failures into structured [ApiException]
/// instances stored on `err.error`.
class ErrorInterceptor extends Interceptor {
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final parsed = ApiErrorParser.fromDioException(err);
    handler.next(
      DioException(
        requestOptions: err.requestOptions,
        response: err.response,
        type: err.type,
        error: parsed,
        message: parsed.message,
        stackTrace: err.stackTrace,
      ),
    );
  }
}
