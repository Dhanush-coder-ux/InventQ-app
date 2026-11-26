import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;

import '../../../../core/config/api_config.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_response_parser.dart';
import '../mappers/notification_dto_mapper.dart';
import '../providers/notification_providers.dart';

typedef NotificationSocketConnector = Future<NotificationSocketSession> Function(
  Uri uri,
);

/// Minimal bidirectional WebSocket abstraction for live notifications + testability.
abstract class NotificationSocketSession {
  Stream<dynamic> get stream;
  void sendText(String text);
  Future<void> close();
}

class _IoNotificationSocketSession implements NotificationSocketSession {
  final io.WebSocket _socket;

  _IoNotificationSocketSession(this._socket);

  @override
  Stream<dynamic> get stream => _socket;

  @override
  void sendText(String text) => _socket.add(text);

  @override
  Future<void> close() => _socket.close();
}

abstract class INotificationRepository {
  Future<List<AppNotificationItem>> getNotifications({
    required String userId,
    String? shopId,
    bool unreadOnly = false,
    int limit = 100,
  });

  Future<void> markAsRead(String notificationId);

  Future<void> markAllAsRead({required String userId, String? shopId});

  Future<void> deleteNotification(String notificationId);

  Future<void> clearAll({required String userId, String? shopId});

  Future<void> sendNotification({
    required String title,
    required String message,
    String? userId,
    String type = 'info',
    String targetType = 'particular',
    Map<String, dynamic>? additionalMetadata,
  });

  Uri buildWebSocketUri({
    required String userId,
    String? shopId,
    String? token,
  });

  Future<NotificationSocketSession> connectWebSocket({
    required String userId,
    String? shopId,
    String? token,
  });
}

/// Live API & WebSocket implementation backed by `Hyperlocal-Notification-Service`.
class ApiNotificationRepository implements INotificationRepository {
  final ApiClient _apiClient;
  final ApiConfig _apiConfig;
  final NotificationSocketConnector _socketConnector;

  ApiNotificationRepository({
    required ApiClient apiClient,
    required ApiConfig apiConfig,
    NotificationSocketConnector? socketConnector,
  })  : _apiClient = apiClient,
        _apiConfig = apiConfig,
        _socketConnector = socketConnector ?? _defaultIoConnector;

  static Future<NotificationSocketSession> _defaultIoConnector(Uri uri) async {
    final socket = await io.WebSocket.connect(uri.toString());
    return _IoNotificationSocketSession(socket);
  }

  bool get _isProduction =>
      _apiConfig.environment == AppEnvironment.production;

  String get _environmentName => _isProduction ? 'production' : 'development';

  @override
  Future<List<AppNotificationItem>> getNotifications({
    required String userId,
    String? shopId,
    bool unreadOnly = false,
    int limit = 100,
  }) async {
    final cleanUserId = userId.trim().isNotEmpty ? userId.trim() : (shopId ?? '');
    if (cleanUserId.isEmpty) return const <AppNotificationItem>[];

    final response = await _apiClient.get(
      '${ApiEndpoints.notifications}/',
      queryParameters: <String, dynamic>{
        'user_id': cleanUserId,
        'limit': limit,
        'environment': _environmentName,
        if (shopId != null && shopId.trim().isNotEmpty && shopId != 'string')
          'shop_id': shopId.trim(),
        if (unreadOnly) 'unread_only': 'true',
      },
    );

    final rawList = ApiResponseParser.extractList(response);
    final filtered = _isProduction
        ? rawList.where(NotificationDtoMapper.isDigitalStorePayload).toList()
        : rawList;

    return filtered.map(NotificationDtoMapper.fromApi).toList();
  }

  @override
  Future<void> markAsRead(String notificationId) async {
    await _apiClient.patch('${ApiEndpoints.notifications}/$notificationId/read');
  }

  @override
  Future<void> markAllAsRead({required String userId, String? shopId}) async {
    final targetUser = userId.trim().isNotEmpty ? userId.trim() : (shopId ?? '');
    if (targetUser.isEmpty) return;
    final cleanShop =
        (shopId != null && shopId.trim().isNotEmpty && shopId != 'string')
            ? shopId.trim()
            : null;
    await _apiClient.patch(
      '${ApiEndpoints.notifications}/read-all',
      data: <String, dynamic>{
        'user_id': targetUser,
        'shop_id': ?cleanShop,
      },
      queryParameters: <String, dynamic>{
        'user_id': targetUser,
        'shop_id': ?cleanShop,
      },
    );
  }

  @override
  Future<void> deleteNotification(String notificationId) async {
    await _apiClient.delete('${ApiEndpoints.notifications}/$notificationId');
  }

  @override
  Future<void> clearAll({required String userId, String? shopId}) async {
    final targetUser = userId.trim().isNotEmpty ? userId.trim() : (shopId ?? '');
    if (targetUser.isEmpty) return;
    final cleanShop =
        (shopId != null && shopId.trim().isNotEmpty && shopId != 'string')
            ? shopId.trim()
            : null;
    await _apiClient.delete(
      '${ApiEndpoints.notifications}/clear-all',
      queryParameters: <String, dynamic>{
        'user_id': targetUser,
        'shop_id': ?cleanShop,
      },
    );
  }

  @override
  Future<void> sendNotification({
    required String title,
    required String message,
    String? userId,
    String type = 'info',
    String targetType = 'particular',
    Map<String, dynamic>? additionalMetadata,
  }) async {
    await _apiClient.post(
      '${ApiEndpoints.notifications}/send',
      data: <String, dynamic>{
        'title': title,
        'message': message,
        'type': type,
        'target_type': targetType,
        'user_id': ?userId,
        'additional_metadata': ?additionalMetadata,
      },
    );
  }

  @override
  Uri buildWebSocketUri({
    required String userId,
    String? shopId,
    String? token,
  }) {
    final effectiveId =
        userId.trim().isNotEmpty ? userId.trim() : (shopId?.trim() ?? '');
    final queryParams = <String, String>{
      if (shopId != null && shopId.trim().isNotEmpty && shopId != 'string')
        'shop_id': shopId.trim(),
      if (token != null && token.trim().isNotEmpty) 'token': token.trim(),
    };
    return _apiConfig.webSocketUri(
      '${ApiEndpoints.notifications}/ws/$effectiveId',
      queryParameters: queryParams.isEmpty ? null : queryParams,
    );
  }

  @override
  Future<NotificationSocketSession> connectWebSocket({
    required String userId,
    String? shopId,
    String? token,
  }) {
    final uri = buildWebSocketUri(
      userId: userId,
      shopId: shopId,
      token: token,
    );
    return _socketConnector(uri);
  }

  /// Parses an incoming raw WebSocket text frame and returns an [AppNotificationItem]
  /// if valid and permitted for the active environment.
  AppNotificationItem? parseIncomingSocketMessage(dynamic frame) {
    if (frame == null) return null;
    final text = frame.toString().trim();
    if (text.isEmpty || text == 'pong') return null;

    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map) return null;
      final map = Map<String, dynamic>.from(decoded);
      if (_isProduction && !NotificationDtoMapper.isDigitalStorePayload(map)) {
        return null;
      }
      final title = (map['title'] ?? '').toString().trim();
      final message = (map['message'] ?? '').toString().trim();
      if (title.isEmpty && message.isEmpty) return null;
      return NotificationDtoMapper.fromApi(map);
    } catch (_) {
      return null;
    }
  }
}
