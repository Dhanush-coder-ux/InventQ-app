import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/device_file_ops.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../data/providers/notification_providers.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen>
    with WidgetsBindingObserver {
  bool _unreadOnly = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(notificationsProvider.notifier).refresh();
    }
  }

  IconData _iconFor(AppNotificationItem item) {
    if (item.returnRequestId != null) return Icons.assignment_return_outlined;
    if (item.orderId != null) return Icons.shopping_bag_outlined;
    switch (item.type) {
      case AppNotificationType.warning:
        return Icons.warning_amber_rounded;
      case AppNotificationType.error:
        return Icons.error_outline_rounded;
      case AppNotificationType.success:
        return Icons.check_circle_outline_rounded;
      case AppNotificationType.info:
        return Icons.notifications_active_outlined;
    }
  }

  Color _colorFor(AppNotificationItem item) {
    switch (item.type) {
      case AppNotificationType.warning:
        return AppColors.warning;
      case AppNotificationType.error:
        return AppColors.error;
      case AppNotificationType.success:
        return AppColors.success;
      case AppNotificationType.info:
        return AppColors.primary;
    }
  }

  String _formatTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return DateFormat('dd MMM, hh:mm a').format(dt);
  }

  Future<void> _confirmClearAll(NotificationsNotifier notifier) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear all notifications?'),
        content: const Text(
          'This will permanently remove all notifications for this account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await notifier.clearAll();
        if (mounted) {
          ToastService.success('All notifications cleared permanently');
        }
      } catch (error) {
        if (mounted) {
          ToastService.error('Failed to clear notifications: $error');
        }
      }
    }
  }

  Future<void> _downloadExportFile(AppNotificationItem item) async {
    final url = item.downloadUrl;
    if (url == null || url.isEmpty) return;
    final filename = item.downloadFilename ?? 'export.xlsx';
    try {
      final api = ref.read(apiClientProvider);
      final bytes = await api.downloadBytes(url, method: 'GET');
      await DeviceFileOps.shareBytes(
        fileName: filename,
        bytes: bytes,
        mimeType: filename.toLowerCase().endsWith('.csv')
            ? 'text/csv'
            : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        subject: filename,
      );
    } catch (error) {
      if (!mounted) return;
      ToastService.error('Failed to download export file: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final allNotifications = ref.watch(notificationsProvider);
    final unreadCount = ref.watch(unreadNotificationsCountProvider);
    final isWsConnected = ref.watch(wsConnectedProvider);
    final dataMode = ref.watch(appDataModeProvider);
    final notifier = ref.read(notificationsProvider.notifier);

    final displayed = _unreadOnly
        ? allNotifications.where((n) => !n.isRead).toList()
        : allNotifications;

    final isLiveMode = dataMode == DataSourceMode.live;
    final statusLabel = !isLiveMode
        ? 'Demo'
        : (isWsConnected ? 'Live' : 'Polling');
    final statusColor = !isLiveMode
        ? AppColors.info
        : (isWsConnected ? AppColors.success : AppColors.warning);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            tooltip: 'Refresh notifications',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: notifier.refresh,
          ),
          if (unreadCount > 0)
            TextButton(
              onPressed: () async {
                try {
                  await notifier.markAllAsRead();
                  if (!context.mounted) return;
                  ToastService.success('All notifications marked as read');
                } catch (error) {
                  if (!context.mounted) return;
                  ToastService.error('Could not mark notifications as read: $error');
                }
              },
              child: const Text('Mark all read'),
            ),
          if (allNotifications.isNotEmpty)
            IconButton(
              tooltip: 'Clear all',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () => _confirmClearAll(notifier),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    selected: !_unreadOnly,
                    label: Text('All (${allNotifications.length})'),
                    onSelected: (_) => setState(() => _unreadOnly = false),
                  ),
                  ChoiceChip(
                    selected: _unreadOnly,
                    label: Text('Unread ($unreadCount)'),
                    onSelected: (_) => setState(() => _unreadOnly = true),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: statusColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          statusLabel,
                          style: AppTypography.caption.copyWith(
                            color: statusColor,
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: notifier.refresh,
              child: displayed.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.of(context).size.height * 0.55,
                          child: AppEmptyState(
                            icon: Icons.notifications_none_rounded,
                            title: _unreadOnly
                                ? 'No Unread Notifications'
                                : 'No Notifications',
                            description:
                                'Sales, inventory, purchase, and online store alerts will appear here.',
                          ),
                        ),
                      ],
                    )
                  : SafeArea(
                      top: false,
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                        itemCount: displayed.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (context, index) {
                          final item = displayed[index];
                          final color = _colorFor(item);

                          return AppCard(
                            backgroundColor: item.isRead
                                ? AppColors.surfaceMuted
                                : AppColors.surface,
                            borderColor: item.isRead
                                ? AppColors.border
                                : color.withValues(alpha: 0.35),
                            onTap: () async {
                              try {
                                if (!item.isRead) {
                                  await notifier.markAsRead(item.id);
                                }
                              } catch (error) {
                                if (!context.mounted) return;
                                ToastService.error('Could not mark notification as read: $error');
                                return;
                              }
                              if (!context.mounted) return;
                              if (item.returnRequestId != null) {
                                context.push(
                                  '/orders/returns/${item.returnRequestId}',
                                );
                              } else if (item.orderId != null) {
                                context.push('/orders/${item.orderId}');
                              }
                            },
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.12),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    _iconFor(item),
                                    color: color,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              item.title,
                                              style: AppTypography.h4.copyWith(
                                                fontWeight: item.isRead
                                                    ? FontWeight.w500
                                                    : FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          if (!item.isRead)
                                            Container(
                                              width: 8,
                                              height: 8,
                                              margin: const EdgeInsets.only(
                                                right: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: AppColors.bluePrimary,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                          IconButton(
                                            tooltip: 'Delete notification',
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(
                                              minWidth: 28,
                                              minHeight: 28,
                                            ),
                                            visualDensity:
                                                VisualDensity.compact,
                                            icon: Icon(
                                              Icons.close_rounded,
                                              size: 16,
                                              color: AppColors.textMuted,
                                            ),
                                            onPressed: () async {
                                              try {
                                                await notifier
                                                    .deleteNotification(item.id);
                                              } catch (error) {
                                                if (!context.mounted) return;
                                                ToastService.error(
                                                  'Could not delete notification: $error',
                                                );
                                              }
                                            },
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        item.message,
                                        style: AppTypography.bodySmall,
                                      ),
                                      if (item.downloadUrl != null &&
                                          item.downloadUrl!.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        FilledButton.icon(
                                          style: FilledButton.styleFrom(
                                            backgroundColor: AppColors.primary,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 6,
                                            ),
                                            minimumSize: Size.zero,
                                            tapTargetSize:
                                                MaterialTapTargetSize
                                                    .shrinkWrap,
                                          ),
                                          onPressed: () =>
                                              _downloadExportFile(item),
                                          icon: const Icon(
                                            Icons.download_rounded,
                                            size: 15,
                                          ),
                                          label: Text(
                                            'Download ${item.downloadFilename ?? 'export.xlsx'}',
                                            style: const TextStyle(fontSize: 12),
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 4),
                                      Text(
                                        _formatTime(item.createdAt),
                                        style: AppTypography.caption,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
