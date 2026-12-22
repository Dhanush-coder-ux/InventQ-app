import 'package:dio/dio.dart';

/// Base normalized HTTP/API exception aligned with inventQ FastAPI services
/// and Unified Gateway error envelopes.
class ApiException implements Exception {
  final int? statusCode;
  final String title;
  final String message;
  final dynamic rawError;

  const ApiException({
    this.statusCode,
    this.title = 'Request Error',
    required this.message,
    this.rawError,
  });

  String get userMessage => message;

  @override
  String toString() => 'ApiException($statusCode, $title): $message';
}

class UnauthorizedException extends ApiException {
  const UnauthorizedException({
    super.statusCode = 401,
    super.title = 'Authentication Error',
    super.message = 'Session expired. Please sign in again.',
    super.rawError,
  });
}

class SubscriptionExpiredException extends ApiException {
  const SubscriptionExpiredException({
    super.statusCode = 403,
    super.title = 'Subscription Expired',
    super.message =
        'Your subscription has ended. All operations and data views for this workspace are locked until renewed.',
    super.rawError,
  });
}

class PermissionDeniedException extends ApiException {
  const PermissionDeniedException({
    super.statusCode = 403,
    super.title = 'Access Denied',
    super.message = 'You do not have permission to perform this action.',
    super.rawError,
  });
}

class ValidationException extends ApiException {
  const ValidationException({
    super.statusCode = 422,
    super.title = 'Validation Error',
    required super.message,
    super.rawError,
  });
}

class ConflictException extends ApiException {
  const ConflictException({
    super.statusCode = 409,
    super.title = 'Conflict',
    required super.message,
    super.rawError,
  });
}

class NetworkUnavailableException extends ApiException {
  const NetworkUnavailableException({
    super.statusCode,
    super.title = 'Network Error',
    super.message = 'Unable to reach server. Check your internet connection.',
    super.rawError,
  });
}

/// Parses FastAPI / Gateway responses and [DioException]s into typed [ApiException]s,
/// mirroring `market-place/src/services/api/apiClient.ts`.
class ApiErrorParser {
  ApiErrorParser._();

  static ApiException fromDioException(DioException error) {
    if (error.error is ApiException) {
      return error.error as ApiException;
    }

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return NetworkUnavailableException(
          title: 'Request Timeout',
          message: 'Server took too long to respond. Please try again.',
          rawError: error,
        );
      case DioExceptionType.connectionError:
        return NetworkUnavailableException(rawError: error);
      case DioExceptionType.cancel:
        return ApiException(
          title: 'Cancelled',
          message: 'Request was cancelled.',
          rawError: error,
        );
      case DioExceptionType.badCertificate:
        return NetworkUnavailableException(
          title: 'Security Error',
          message: 'Secure connection to server failed.',
          rawError: error,
        );
      case DioExceptionType.badResponse:
      case DioExceptionType.unknown:
        final response = error.response;
        if (response == null) {
          return NetworkUnavailableException(rawError: error);
        }
        return fromStatusAndBody(
          statusCode: response.statusCode,
          body: response.data,
        );
    }
  }

  static ApiException fromStatusAndBody({
    required int? statusCode,
    required dynamic body,
  }) {
    String? title;
    String? message;

    if (body is Map) {
      final detail = body['detail'];
      if (detail is List && detail.isNotEmpty) {
        final formatted = detail.map((item) {
          if (item is Map) {
            final loc = item['loc'];
            final field = (loc is List && loc.isNotEmpty) ? loc.last.toString() : null;
            final msg = item['msg']?.toString() ?? 'Invalid value';
            return field != null ? '$field: $msg' : msg;
          }
          return item.toString();
        }).join(', ');
        message = formatted;
      } else if (detail is Map) {
        title = _nonEmpty(detail['title']) ?? _nonEmpty(detail['msg']);
        message = _nonEmpty(detail['ui_msg']) ??
            _nonEmpty(detail['description']) ??
            _nonEmpty(detail['msg']) ??
            _nonEmpty(detail['message']);
      } else if (detail is String && detail.trim().isNotEmpty) {
        message = detail.trim();
      }

      title ??= _nonEmpty(body['title']);
      // Prioritize new backend `ui_msg` contract (mirrors React errors.ts).
      message ??= _nonEmpty(body['ui_msg']) ??
          _nonEmpty(body['message']) ??
          _nonEmpty(body['msg']) ??
          _nonEmpty(body['error']);
    } else if (body is String && body.trim().isNotEmpty) {
      message = body.trim();
    }

    final resolvedMessage = message ?? _defaultMessageForStatus(statusCode);
    final resolvedTitle = title ?? _defaultTitleForStatus(statusCode);

    if (statusCode == 401) {
      return UnauthorizedException(
        statusCode: statusCode,
        title: resolvedTitle,
        message: resolvedMessage,
        rawError: body,
      );
    }

    if (statusCode == 403) {
      final lowerTitle = resolvedTitle.toLowerCase();
      final lowerMsg = resolvedMessage.toLowerCase();
      if (lowerTitle.contains('subscription expired') ||
          lowerMsg.contains('subscription has ended') ||
          lowerMsg.contains('workspace are locked')) {
        return SubscriptionExpiredException(
          statusCode: statusCode,
          title: resolvedTitle,
          message: resolvedMessage,
          rawError: body,
        );
      }
      return PermissionDeniedException(
        statusCode: statusCode,
        title: resolvedTitle,
        message: resolvedMessage,
        rawError: body,
      );
    }

    if (statusCode == 409) {
      return ConflictException(
        statusCode: statusCode,
        title: resolvedTitle,
        message: resolvedMessage,
        rawError: body,
      );
    }

    if (statusCode == 422 || statusCode == 400) {
      return ValidationException(
        statusCode: statusCode,
        title: resolvedTitle,
        message: resolvedMessage,
        rawError: body,
      );
    }

    return ApiException(
      statusCode: statusCode,
      title: resolvedTitle,
      message: resolvedMessage,
      rawError: body,
    );
  }

  static String? _nonEmpty(dynamic val) {
    if (val == null) return null;
    final s = val.toString().trim();
    return s.isEmpty ? null : s;
  }

  static String _defaultTitleForStatus(int? statusCode) {
    if (statusCode == 401) return 'Authentication Error';
    if (statusCode == 403) return 'Access Denied';
    if (statusCode == 404) return 'Not Found';
    if (statusCode == 409) return 'Conflict';
    if (statusCode == 422 || statusCode == 400) return 'Validation Error';
    if (statusCode != null && statusCode >= 500) return 'Server Error';
    return 'Request Error';
  }

  static String _defaultMessageForStatus(int? statusCode) {
    if (statusCode == 400) return 'Bad request. Please verify your input.';
    if (statusCode == 401) return 'Session expired. Please sign in again.';
    if (statusCode == 403) return 'You do not have permission to perform this action.';
    if (statusCode == 404) return 'The requested resource was not found.';
    if (statusCode == 409) return 'A conflicting record already exists.';
    if (statusCode == 422) return 'Validation failed. Please check the submitted fields.';
    if (statusCode != null && statusCode >= 500) {
      return 'Server error. Please try again later.';
    }
    return 'Request failed${statusCode != null ? ' ($statusCode)' : ''}.';
  }
}
