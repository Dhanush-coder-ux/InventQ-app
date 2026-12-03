import 'package:flutter/material.dart';

import '../theme/semantic_colors.dart';
import 'semantic_badges.dart';

export 'semantic_badges.dart';

enum AppBadgeType {
  purchase,
  sales,
  salesReturn,
  purchaseReturn,
  stockOpening,
  stockAdjustment,
  success,
  warning,
  error,
  info,
  neutral,
}

typedef BadgeVariant = AppBadgeType;

class AppBadge extends StatelessWidget {
  final String label;
  final AppBadgeType type;
  final bool showDot;
  final double? fontSize;
  final EdgeInsetsGeometry? padding;

  const AppBadge({
    super.key,
    required this.label,
    AppBadgeType? type,
    AppBadgeType? variant,
    this.showDot = true,
    this.fontSize,
    this.padding,
  }) : type = variant ?? type ?? AppBadgeType.neutral;

  factory AppBadge.fromTransactionType(
    String rawType, {
    Key? key,
    bool showDot = true,
    double? fontSize,
    EdgeInsetsGeometry? padding,
  }) {
    final normalized = rawType.trim().toUpperCase().replaceAll(' ', '_');
    final AppBadgeType resolved = switch (normalized) {
      'PURCHASE' || 'INWARD' || 'GRN' || 'RESTORE' => AppBadgeType.purchase,
      'SALES' || 'SALE' || 'POS' || 'INVOICE' || 'ORDER' => AppBadgeType.sales,
      'SALES_RETURN' || 'SALE_RETURN' || 'CREDIT_NOTE' => AppBadgeType.salesReturn,
      'PURCHASE_RETURN' || 'DEBIT_NOTE' => AppBadgeType.purchaseReturn,
      'OPENING' || 'OPENING_STOCK' => AppBadgeType.stockOpening,
      'ADJUSTMENT' || 'STOCK_ADJUSTMENT' => AppBadgeType.stockAdjustment,
      'COMPLETED' || 'PAID' || 'ACTIVE' || 'SUCCESS' => AppBadgeType.success,
      'PENDING' || 'PARTIAL' || 'PARTIALLY_PAID' || 'LOW_STOCK' || 'WARNING' =>
        AppBadgeType.warning,
      'CANCELLED' || 'CANCELED' || 'FAILED' || 'ERROR' || 'OUT_OF_STOCK' =>
        AppBadgeType.error,
      _ => AppBadgeType.neutral,
    };
    return AppBadge(
      key: key,
      label: rawType,
      type: resolved,
      showDot: showDot,
      fontSize: fontSize,
      padding: padding,
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = _styleFor(type);
    return SemanticPillBadge(
      label: label,
      style: style,
      showDot: showDot,
      fontSize: fontSize ?? 11.0,
      padding: padding ?? const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
    );
  }

  static SemanticBadgeStyle _styleFor(AppBadgeType type) {
    switch (type) {
      case AppBadgeType.purchase:
        return TransactionTypeColors.purchase;
      case AppBadgeType.sales:
        return TransactionTypeColors.sales;
      case AppBadgeType.salesReturn:
        return TransactionTypeColors.salesReturn;
      case AppBadgeType.purchaseReturn:
        return TransactionTypeColors.purchaseReturn;
      case AppBadgeType.stockOpening:
        return TransactionTypeColors.opening;
      case AppBadgeType.stockAdjustment:
        return TransactionTypeColors.adjustment;
      case AppBadgeType.success:
        return PurchaseStatusColors.completed;
      case AppBadgeType.warning:
        return PaymentStatusColors.partiallyPaid;
      case AppBadgeType.error:
        return PurchaseStatusColors.cancelled;
      case AppBadgeType.info:
        return TransactionTypeColors.sales;
      case AppBadgeType.neutral:
        return PurchaseStatusColors.draft;
    }
  }
}
