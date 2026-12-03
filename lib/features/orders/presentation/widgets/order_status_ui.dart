import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../data/models/order_model.dart';
import '../../data/models/return_request_model.dart';
import '../../data/providers/order_providers.dart';
import 'accept_order_serial_sheet.dart';
import 'create_return_request_sheet.dart';
import 'verify_delivery_sheet.dart';

AppBadgeType orderStatusBadgeType(OrderStatus status) {
  switch (status) {
    case OrderStatus.pending:
      return AppBadgeType.warning;
    case OrderStatus.accepted:
      return AppBadgeType.info;
    case OrderStatus.outForDelivery:
      return AppBadgeType.stockAdjustment;
    case OrderStatus.delivered:
    case OrderStatus.completed:
      return AppBadgeType.success;
    case OrderStatus.refunded:
      return AppBadgeType.salesReturn;
    case OrderStatus.canceled:
    case OrderStatus.rejected:
      return AppBadgeType.error;
  }
}

AppBadgeType returnStatusBadgeType(ReturnRequestStatus status) {
  switch (status) {
    case ReturnRequestStatus.pending:
      return AppBadgeType.warning;
    case ReturnRequestStatus.accepted:
      return AppBadgeType.success;
    case ReturnRequestStatus.rejected:
      return AppBadgeType.error;
  }
}

String formatOrderCurrency(double amount) {
  final fmt = NumberFormat('#,##,##0.00', 'en_IN');
  return '₹${fmt.format(amount)}';
}

String formatOrderTimestamp(DateTime dt) {
  return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
}

/// Shared coordinator for status updates (handles serial modal on Accept),
/// delivery OTP verification sheet, and return request creation sheet.
class OrderUiActions {
  OrderUiActions._();

  static Future<void> handleStatusTransition({
    required BuildContext context,
    required WidgetRef ref,
    required OrderModel order,
    required OrderStatus nextStatus,
  }) async {
    final controller = ref.read(orderActionsControllerProvider.notifier);

    if (order.status == OrderStatus.pending &&
        nextStatus == OrderStatus.accepted) {
      final serialItems = await controller.checkRequiredSerials(order.id);
      if (!context.mounted) return;
      if (serialItems.isNotEmpty) {
        await AcceptOrderSerialSheet.show(
          context: context,
          order: order,
          items: serialItems,
        );
        return;
      }
    }

    if (nextStatus == OrderStatus.canceled) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Cancel Order ${order.uiId}?'),
          content: const Text(
            'This will cancel the online order and stamp InventQ (Manual) in the audit trail.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Keep Order'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Cancel Order'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }

    final updated = await controller.updateStatus(
      orderId: order.id,
      newStatus: nextStatus,
    );

    if (!context.mounted) return;
    if (updated != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Order ${updated.uiId} marked as ${updated.status.displayLabel}',
          ),
          backgroundColor: AppColors.primary,
        ),
      );
    } else {
      final err = ref.read(orderActionsControllerProvider).errorMessage;
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err), backgroundColor: AppColors.error),
        );
      }
    }
  }

  static Future<void> openVerifyDelivery({
    required BuildContext context,
    required OrderModel order,
  }) {
    return VerifyDeliverySheet.show(context: context, order: order);
  }

  static Future<void> openCreateReturnRequest({
    required BuildContext context,
    required OrderModel order,
  }) {
    return CreateReturnRequestSheet.show(context: context, order: order);
  }
}
