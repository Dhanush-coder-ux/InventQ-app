import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/storage/token_storage.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../dashboard/data/providers/dashboard_provider.dart';
import '../mappers/notification_dto_mapper.dart';
import '../repositories/notification_repository.dart';

enum AppNotificationType { info, success, warning, error }

class AppNotificationItem {
  final String id;
  final String title;
  final String message;
  final AppNotificationType type;
  final bool isRead;
  final DateTime createdAt;
  final String? orderId;
  final String? returnRequestId;
  final String origin; // 'ONLINE' | 'SYSTEM'
  final String? eventType;
  final String? downloadUrl;
  final String? downloadFilename;
  final int failedCount;

  const AppNotificationItem({
    required this.id,
    required this.title,
    required this.message,
    this.type = AppNotificationType.info,
    this.isRead = false,
    required this.createdAt,
    this.orderId,
    this.returnRequestId,
    this.origin = 'ONLINE',
    this.eventType,
    this.downloadUrl,
    this.downloadFilename,
    this.failedCount = 0,
  });

  AppNotificationItem copyWith({bool? isRead}) {
    return AppNotificationItem(
      id: id,
      title: title,
      message: message,
      type: type,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
      orderId: orderId,
      returnRequestId: returnRequestId,
      origin: origin,
      eventType: eventType,
      downloadUrl: downloadUrl,
      downloadFilename: downloadFilename,
      failedCount: failedCount,
    );
  }
}

final notificationRepositoryProvider = Provider<INotificationRepository?>((
  ref,
) {
  final mode = ref.watch(appDataModeProvider);
  if (mode == DataSourceMode.mock) return null;
  return ApiNotificationRepository(
    apiClient: ref.watch(apiClientProvider),
    apiConfig: ref.watch(apiConfigProvider),
    shopIdGetter: () => ref.read(activeShopIdProvider),
  );
});

final wsConnectedProvider = StateProvider<bool>((ref) => false);

final latestIncomingNotificationProvider = StateProvider<AppNotificationItem?>(
  (ref) => null,
);

class NotificationsNotifier extends StateNotifier<List<AppNotificationItem>> {
  final INotificationRepository? _repository;
  final String? _userId;
  final String? _shopId;
  final Future<String?> Function()? _tokenGetter;
  final void Function()? _onAnalyticsSync;
  final void Function(bool connected)? _onConnectionChanged;
  final void Function(AppNotificationItem item)? _onIncomingNotification;
  final Duration _pollInterval;

  NotificationSocketSession? _socket;
  StreamSubscription<dynamic>? _socketSub;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  Timer? _pollingTimer;
  int _reconnectAttempts = 0;
  bool _isConnected = false;
  bool _disposed = false;
  bool _hasLoadedInbox = false;
  bool _refreshingInbox = false;

  bool get isConnected => _isConnected;

  NotificationsNotifier({
    INotificationRepository? repository,
    String? userId,
    String? shopId,
    Future<String?> Function()? tokenGetter,
    void Function()? onAnalyticsSync,
    void Function(bool connected)? onConnectionChanged,
    void Function(AppNotificationItem item)? onIncomingNotification,
    Duration pollInterval = const Duration(seconds: 15),
    bool autoStart = true,
    bool enableWebSocket = true,
  }) : _repository = repository,
       _userId = userId,
       _shopId = shopId,
       _tokenGetter = tokenGetter,
       _onAnalyticsSync = onAnalyticsSync,
       _onConnectionChanged = onConnectionChanged,
       _onIncomingNotification = onIncomingNotification,
       _pollInterval = pollInterval,
       super(repository == null ? _seedNotifications() : const []) {
    if (_repository != null && autoStart) {
      unawaited(refresh());
      if (enableWebSocket) unawaited(connectWebSocket());
      _pollingTimer = Timer.periodic(_pollInterval, (_) {
        if (!_disposed && !_isConnected) {
          unawaited(refresh());
        }
      });
    }
  }

  void _setConnected(bool value) {
    if (_disposed || _isConnected == value) return;
    _isConnected = value;
    _onConnectionChanged?.call(value);
  }

  static List<AppNotificationItem> _seedNotifications() {
    final now = DateTime.now();
    return [
      AppNotificationItem(
        id: 'notif-1',
        title: 'New Online Order Received (#ORD-9821)',
        message: 'Pooja Hegde placed a Digital Store order for ₹1,240.00.',
        type: AppNotificationType.info,
        createdAt: now.subtract(const Duration(minutes: 5)),
        orderId: 'ord-online-9821',
        origin: 'ONLINE',
      ),
      AppNotificationItem(
        id: 'notif-2',
        title: 'New Online Order (#ORD-9822) — Serial Required',
        message:
            'Rahul Sharma ordered OnePlus Nord CE 4 5G (₹24,999.00). Assign serial on accept.',
        type: AppNotificationType.warning,
        createdAt: now.subtract(const Duration(minutes: 18)),
        orderId: 'ord-online-9822',
        origin: 'ONLINE',
      ),
      AppNotificationItem(
        id: 'notif-3',
        title: 'Return Request Pending (#ORD-9818)',
        message:
            'Priya Patel submitted a return request for Aashirvaad Atta 10kg.',
        type: AppNotificationType.warning,
        createdAt: now.subtract(const Duration(hours: 2)),
        orderId: 'ord-uuid-1004',
        returnRequestId: 'ret-req-001',
        origin: 'ONLINE',
      ),
      AppNotificationItem(
        id: 'notif-4',
        title: 'Low Stock Alert: Fortune Sunlite Oil 1L',
        message:
            'Current stock is 8 units. Reorder point threshold is 15 units.',
        type: AppNotificationType.warning,
        isRead: true,
        createdAt: now.subtract(const Duration(hours: 4)),
        origin: 'SYSTEM',
      ),
    ];
  }

  String get _effectiveUserId {
    final uid = _userId?.trim() ?? '';
    if (uid.isNotEmpty) return uid;
    return _shopId?.trim() ?? '';
  }

  Future<void> refresh() async {
    final repo = _repository;
    final uid = _effectiveUserId;
    if (repo == null || uid.isEmpty || _refreshingInbox) return;
    _refreshingInbox = true;

    try {
      final list = await repo.getNotifications(userId: uid, shopId: _shopId);
      if (!_disposed) {
        final previousIds = state.map((item) => item.id).toSet();
        final newItems = _hasLoadedInbox
            ? list.where(
                (item) => !item.isRead && !previousIds.contains(item.id),
              )
            : const <AppNotificationItem>[];
        state = list;
        _hasLoadedInbox = true;
        for (final item in newItems.toList().reversed) {
          _onIncomingNotification?.call(item);
        }
      }
    } catch (_) {
      // Preserve current notifications cleanly on transient network failures.
    } finally {
      _refreshingInbox = false;
    }
  }

  Future<void> connectWebSocket() async {
    final repo = _repository;
    final uid = _effectiveUserId;
    if (repo == null || uid.isEmpty || _disposed) return;

    await _closeSocketOnly();
    try {
      final token = _tokenGetter != null ? await _tokenGetter() : null;
      if (_disposed) return;
      final session = await repo.connectWebSocket(
        userId: uid,
        shopId: _shopId,
        token: token,
      );
      if (_disposed) {
        await session.close();
        return;
      }
      _socket = session;
      _reconnectAttempts = 0;
      _setConnected(true);

      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        try {
          _socket?.sendText('ping');
        } catch (_) {}
      });

      _socketSub = session.stream.listen(
        (frame) => _handleIncomingSocketFrame(frame),
        onError: (_) {
          _setConnected(false);
          _scheduleReconnect();
        },
        onDone: () {
          _setConnected(false);
          _scheduleReconnect();
        },
        cancelOnError: true,
      );
    } catch (_) {
      _setConnected(false);
      _scheduleReconnect();
    }
  }

  void _handleIncomingSocketFrame(dynamic frame) {
    final repo = _repository;
    if (_disposed || repo == null) return;
    if (repo is ApiNotificationRepository) {
      final parsed = repo.parseIncomingSocketMessage(frame);
      if (parsed == null) return;

      if (!state.any((existing) => existing.id == parsed.id)) {
        state = [parsed, ...state];
        _onIncomingNotification?.call(parsed);
      }

      try {
        final decoded = jsonDecode(frame.toString());
        if (decoded is Map &&
            NotificationDtoMapper.isAnalyticsSyncPayload(
              Map<String, dynamic>.from(decoded),
            )) {
          _onAnalyticsSync?.call();
        }
      } catch (_) {}
    }
  }

  void _scheduleReconnect() {
    if (_disposed || _repository == null) return;
    _heartbeatTimer?.cancel();
    _reconnectTimer?.cancel();
    final backoffSec = math.min(math.pow(2, _reconnectAttempts).toInt(), 10);
    _reconnectAttempts++;
    _reconnectTimer = Timer(Duration(seconds: backoffSec), () {
      if (!_disposed) {
        unawaited(connectWebSocket());
      }
    });
  }

  Future<void> _closeSocketOnly() async {
    _setConnected(false);
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    await _socketSub?.cancel();
    _socketSub = null;
    await _socket?.close();
    _socket = null;
  }

  void pushOrderNotification({
    required String title,
    required String message,
    AppNotificationType type = AppNotificationType.info,
    String? orderId,
    String? returnRequestId,
  }) {
    final item = AppNotificationItem(
      id: 'notif-${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      message: message,
      type: type,
      createdAt: DateTime.now(),
      orderId: orderId,
      returnRequestId: returnRequestId,
      origin: 'ONLINE',
    );
    state = [item, ...state];
    _onIncomingNotification?.call(item);
  }

  Future<void> markAsRead(String id) async {
    final repo = _repository;
    if (repo != null) {
      await repo.markAsRead(id);
      if (_disposed) return;
    }
    state = [
      for (final n in state)
        if (n.id == id) n.copyWith(isRead: true) else n,
    ];
  }

  Future<void> markAllAsRead() async {
    final repo = _repository;
    final uid = _effectiveUserId;
    if (repo != null && uid.isNotEmpty) {
      await repo.markAllAsRead(userId: uid, shopId: _shopId);
      if (_disposed) return;
    }
    state = [for (final n in state) n.copyWith(isRead: true)];
  }

  Future<void> deleteNotification(String id) async {
    final repo = _repository;
    if (repo != null) {
      await repo.deleteNotification(id);
      if (_disposed) return;
    }
    state = state.where((n) => n.id != id).toList();
  }

  Future<void> clearAll() async {
    final repo = _repository;
    final uid = _effectiveUserId;
    if (repo != null && uid.isNotEmpty) {
      await repo.clearAll(userId: uid, shopId: _shopId);
      if (_disposed) return;
    }
    state = const [];
  }

  @override
  void dispose() {
    _disposed = true;
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    unawaited(_closeSocketOnly());
    super.dispose();
  }
}

final notificationsProvider =
    StateNotifierProvider<NotificationsNotifier, List<AppNotificationItem>>((
      ref,
    ) {
      final repo = ref.watch(notificationRepositoryProvider);
      if (repo == null) {
        return NotificationsNotifier(
          onIncomingNotification: (item) {
            Future.microtask(() {
              ref.read(latestIncomingNotificationProvider.notifier).state =
                  item;
            });
          },
        );
      }
      final userId = ref.watch(
        authControllerProvider.select((s) => s.user?.id),
      );
      final shopId = ref.watch(activeShopIdProvider);
      final storage = ref.watch(tokenStorageProvider);

      return NotificationsNotifier(
        repository: repo,
        userId: userId,
        shopId: shopId,
        enableWebSocket: false,
        tokenGetter: () async => (await storage.readSession()).accessToken,
        onAnalyticsSync: () => ref.invalidate(dashboardControllerProvider),
        onConnectionChanged: (connected) {
          Future.microtask(() {
            ref.read(wsConnectedProvider.notifier).state = connected;
          });
        },
        onIncomingNotification: (item) {
          Future.microtask(() {
            ref.read(latestIncomingNotificationProvider.notifier).state = item;
          });
        },
      );
    });

final unreadNotificationsCountProvider = Provider<int>((ref) {
  return ref.watch(notificationsProvider).where((n) => !n.isRead).length;
});
