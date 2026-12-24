import '../providers/notification_providers.dart';

/// Translates `Hyperlocal-Notification-Service` REST & WebSocket payloads
/// into [AppNotificationItem] and applies React `notificationFilter.ts` rules.
class NotificationDtoMapper {
  NotificationDtoMapper._();

  static AppNotificationType _parseType(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    switch (normalized) {
      case 'warning':
      case 'low_stock':
      case 'return_request':
        return AppNotificationType.warning;
      case 'error':
      case 'failed':
      case 'customer_order_cancelled':
        return AppNotificationType.error;
      case 'success':
      case 'delivered':
      case 'completed':
        return AppNotificationType.success;
      default:
        return AppNotificationType.info;
    }
  }

  static Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return const <String, dynamic>{};
  }

  static DateTime _parseDateTime(dynamic raw) {
    if (raw is DateTime) return raw;
    if (raw is String && raw.trim().isNotEmpty) {
      final parsed = DateTime.tryParse(raw.trim());
      if (parsed != null) return parsed;
    }
    return DateTime.now();
  }

  static AppNotificationItem fromApi(Map<String, dynamic> json) {
    final details = _asMap(json['detailed_content']);
    final meta = {
      ..._asMap(json['additional_metadata']),
      ...details,
      ..._asMap(details['raw_payload']),
    };
    final orderId = (meta['order_id'] ?? meta['orderId'] ?? json['order_id'])
        ?.toString()
        .trim();
    final returnRequestId =
        (meta['return_request_id'] ??
                meta['returnRequestId'] ??
                json['return_request_id'])
            ?.toString()
            .trim();

    final rawOrigin = (meta['origin'] ?? meta['order_origin'] ?? '')
        .toString()
        .trim()
        .toUpperCase();
    final origin = isDigitalStorePayload(json)
        ? 'ONLINE'
        : (rawOrigin == 'ONLINE' ? 'ONLINE' : 'SYSTEM');

    final rawEventType = (json['event_type'] ?? json['type'] ?? '')
        .toString()
        .trim();
    final lowerEvent = rawEventType.toLowerCase();
    final failedCount =
        int.tryParse('${details['failed_count'] ?? meta['failed_count'] ?? 0}') ??
        0;
    final resolvedType =
        lowerEvent == 'automation.data_import' && failedCount > 0
        ? AppNotificationType.warning
        : (lowerEvent == 'automation.analytics_sync_completed' ||
              lowerEvent == 'automation.data_export' ||
              lowerEvent == 'automation.data_import')
        ? AppNotificationType.success
        : _parseType(rawEventType.replaceAll('.', '_'));

    final downloadUrl =
        (details['download_url'] ?? meta['download_url'] ?? '')
            .toString()
            .trim();
    final downloadFilename =
        (details['filename'] ?? meta['filename'] ?? 'export.xlsx')
            .toString()
            .trim();

    return AppNotificationItem(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      title: (json['title'] ?? 'Notification').toString(),
      message: (json['user_message'] ?? json['message'] ?? '').toString(),
      type: resolvedType,
      isRead: json['is_read'] == true,
      createdAt: _parseDateTime(json['created_at']),
      orderId: (orderId != null && orderId.isNotEmpty) ? orderId : null,
      returnRequestId: (returnRequestId != null && returnRequestId.isNotEmpty)
          ? returnRequestId
          : null,
      origin: origin,
      eventType: rawEventType.isNotEmpty ? rawEventType : null,
      downloadUrl: downloadUrl.isNotEmpty ? downloadUrl : null,
      downloadFilename: downloadUrl.isNotEmpty
          ? (downloadFilename.isNotEmpty ? downloadFilename : 'export.xlsx')
          : null,
      failedCount: failedCount,
    );
  }

  /// Mirrors `isDigitalStoreNotification` from `market-place/src/utils/notificationFilter.ts`.
  static bool isDigitalStorePayload(Map<String, dynamic> raw) {
    final details = _asMap(raw['detailed_content']);
    final meta = {
      ..._asMap(raw['additional_metadata']),
      ...details,
      ..._asMap(details['raw_payload']),
    };
    final category = (meta['category'] ?? '').toString().trim().toLowerCase();
    final origin = (meta['origin'] ?? meta['order_origin'] ?? '')
        .toString()
        .trim()
        .toUpperCase();
    final channel = (meta['channel'] ?? '').toString().trim().toLowerCase();
    final source = (meta['source'] ?? '').toString().trim().toLowerCase();
    final moduleName = (meta['module'] ?? meta['service'] ?? '')
        .toString()
        .trim()
        .toLowerCase();

    if (const {
      'digital_store',
      'digitalstore',
      'online_orders',
      'online_order',
      'online',
    }.contains(category)) {
      return true;
    }
    if (const {'ONLINE', 'DIGITAL_STORE', 'DIGITALSTORE'}.contains(origin)) {
      return true;
    }
    if (meta['is_online'] == true || meta['digital_store'] == true) {
      return true;
    }
    if (const {'online', 'digital_store', 'web'}.contains(channel)) {
      return true;
    }
    if (const {
      'digital_store',
      'digitalstore',
      'online_store',
    }.contains(source)) {
      return true;
    }
    if (const {
      'digital_store',
      'digitalstore',
      'online_orders',
    }.contains(moduleName)) {
      return true;
    }

    final ntype = (raw['event_type'] ?? raw['type'] ?? '')
        .toString()
        .trim()
        .toLowerCase()
        .replaceAll('.', '_');
    if (ntype.contains('digital_store') ||
        ntype.contains('digitalstore') ||
        ntype.contains('online_order')) {
      return true;
    }

    final title = (raw['title'] ?? '').toString().toLowerCase();
    final message = (raw['user_message'] ?? raw['message'] ?? '')
        .toString()
        .toLowerCase();
    final text = '$title $message';
    const keywords = [
      'digital store',
      'digitalstore',
      'online order',
      'online store',
      'web store',
      'storefront',
      'store profile',
      'store domain',
      'store setting',
      'store visibility',
      'store hours',
      'store vacation',
      'store announcement',
      'customer review',
      'store review',
    ];
    return keywords.any(text.contains);
  }

  static bool isAnalyticsSyncPayload(Map<String, dynamic> raw) {
    final meta = _asMap(raw['additional_metadata']);
    final metaType = (meta['type'] ?? '').toString().trim().toLowerCase();
    if (metaType == 'analytics_sync') return true;
    final title = (raw['title'] ?? '').toString().toLowerCase();
    return title.contains('sync');
  }
}
