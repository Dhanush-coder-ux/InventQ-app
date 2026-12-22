import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;

import '../../../../core/config/api_config.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../mappers/notification_dto_mapper.dart';
import '../providers/notification_providers.dart';

typedef NotificationSocketConnector =
    Future<NotificationSocketSession> Function(Uri uri);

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
  final String? Function()? _shopIdGetter;

  ApiNotificationRepository({
    required ApiClient apiClient,
    required ApiConfig apiConfig,
    NotificationSocketConnector? socketConnector,
    String? Function()? shopIdGetter,
  }) : _apiClient = apiClient,
       _apiConfig = apiConfig,
       _socketConnector = socketConnector ?? _defaultIoConnector,
       _shopIdGetter = shopIdGetter;

  static Future<NotificationSocketSession> _defaultIoConnector(Uri uri) async {
    final socket = await io.WebSocket.connect(uri.toString());
    return _IoNotificationSocketSession(socket);
  }

  String _requireShop([String? shopId]) {
    final id = (shopId ?? _shopIdGetter?.call())?.trim() ?? '';
    if (id.isEmpty || id == 'string') {
      throw StateError('Select a shop to use notifications.');
    }
    return id;
  }

  static const _deletionUnavailable = ApiException(
    statusCode: 501,
    title: 'Notification deletion unavailable',
    message: 'The Notification Service does not support deletion.',
  );

  Future<List<Map<String, dynamic>>> _inbox(
    String shopId, {
    required bool unreadOnly,
    required int offset,
  }) async {
    final raw = await _apiClient.get(
      ApiEndpoints.notificationsByShop(shopId),
      queryParameters: {
        'limit': 200,
        'offset': offset,
        'unread_only': unreadOnly,
      },
    );
    final data = ApiResponseParser.extractMap(raw);
    return ApiResponseParser.extractList(data?['notifications'] ?? raw);
  }

  bool _visibleTo(Map<String, dynamic> record, String userId) {
    final recipient = record['recipient_id']?.toString().trim() ?? '';
    return recipient.isEmpty || recipient == userId.trim();
  }

  @override
  Future<List<AppNotificationItem>> getNotifications({
    required String userId,
    String? shopId,
    bool unreadOnly = false,
    int limit = 100,
  }) async {
    final shop = _requireShop(shopId);
    final maxItems = limit.clamp(1, 200);
    final result = <AppNotificationItem>[];
    for (var offset = 0; result.length < maxItems; offset += 200) {
      final page = await _inbox(shop, unreadOnly: unreadOnly, offset: offset);
      result.addAll(
        page
            .where((item) => _visibleTo(item, userId))
            .map(NotificationDtoMapper.fromApi),
      );
      if (page.length < 200) break;
    }
    return result.take(maxItems).toList();
  }

  @override
  Future<void> markAsRead(String notificationId) async {
    await _markRead(notificationId, _requireShop());
  }

  Future<void> _markRead(String id, String shopId) async {
    await _apiClient.patch(
      ApiEndpoints.notificationRead(id),
      queryParameters: {'shop_id': shopId},
    );
  }

  @override
  Future<void> markAllAsRead({required String userId, String? shopId}) async {
    final shop = _requireShop(shopId);
    final ids = <String>{};
    for (var offset = 0; ; offset += 200) {
      final page = await _inbox(shop, unreadOnly: true, offset: offset);
      ids.addAll(
        page
            .where((item) => _visibleTo(item, userId))
            .map((item) => item['id'])
            .whereType<String>()
            .where((id) => id.isNotEmpty),
      );
      if (page.length < 200) break;
    }
    for (final id in ids) {
      await _markRead(id, shop);
    }
  }

  @override
  Future<void> deleteNotification(String notificationId) async {
    throw _deletionUnavailable;
  }

  @override
  Future<void> clearAll({required String userId, String? shopId}) async {
    throw _deletionUnavailable;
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
      ApiEndpoints.notificationsSend,
      data: <String, dynamic>{
        'title': title,
        'shop_id': _requireShop(),
        'user_message': message,
        'event_type': type,
        'channel': 'IN_APP',
        if (userId != null && userId.trim().isNotEmpty)
          'recipient_id': userId.trim(),
        'detailed_content': ?additionalMetadata,
      },
    );
  }

  @override
  Uri buildWebSocketUri({
    required String userId,
    String? shopId,
    String? token,
  }) {
    return _apiConfig.webSocketUri(
      ApiEndpoints.notificationsWebSocket(_requireShop(shopId)),
    );
  }

  @override
  Future<NotificationSocketSession> connectWebSocket({
    required String userId,
    String? shopId,
    String? token,
  }) {
    final uri = buildWebSocketUri(userId: userId, shopId: shopId, token: token);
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
      final title = (map['title'] ?? '').toString().trim();
      final message = (map['user_message'] ?? map['message'] ?? '')
          .toString()
          .trim();
      if (title.isEmpty && message.isEmpty) return null;
      return NotificationDtoMapper.fromApi(map);
    } catch (_) {
      return null;
    }
  }
}
