import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../data/providers/notification_providers.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool _unreadOnly = false;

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

  @override
  Widget build(BuildContext context) {
    final allNotifications = ref.watch(notificationsProvider);
    final unreadCount = ref.watch(unreadNotificationsCountProvider);
    final notifier = ref.read(notificationsProvider.notifier);

    final displayed = _unreadOnly
        ? allNotifications.where((n) => !n.isRead).toList()
        : allNotifications;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (unreadCount > 0)
            TextButton(
              onPressed: notifier.markAllAsRead,
              child: const Text('Mark all read'),
            ),
          if (allNotifications.isNotEmpty)
            IconButton(
              tooltip: 'Clear all',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: notifier.clearAll,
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
                ],
              ),
            ),
          ),
          Expanded(
            child: displayed.isEmpty
                ? AppEmptyState(
                    icon: Icons.notifications_none_rounded,
                    title: _unreadOnly
                        ? 'No Unread Notifications'
                        : 'No Notifications',
                    description:
                        'Digital Store order updates and inventory alerts will appear here.',
                  )
                : SafeArea(
                    top: false,
                    child: ListView.separated(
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
                        onTap: () {
                          notifier.markAsRead(item.id);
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
                                crossAxisAlignment: CrossAxisAlignment.start,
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
                                          decoration: BoxDecoration(
                                            color: AppColors.bluePrimary,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.message,
                                    style: AppTypography.bodySmall,
                                  ),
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
        ],
      ),
    );
  }
}
