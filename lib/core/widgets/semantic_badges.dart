import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../theme/semantic_colors.dart';

/// Base pill badge implementing Antaris Label Colour System v2 geometry:
/// - Full capsule (`borderRadius: 999`) or explicit [borderRadius]
/// - Supports solid border, outline-only (`Overdue`), or dashed outline (`Not tracked`)
/// - Optional leading dot (`dotSize`), optional leading [icon]
/// - Scales smoothly at compact screen widths without overflow
class SemanticPillBadge extends StatelessWidget {
  final String label;
  final SemanticBadgeStyle style;
  final bool showDot;
  final bool compact;
  final IconData? icon;
  final double? fontSize;
  final EdgeInsetsGeometry? padding;
  final double borderRadius;
  final TextStyle? textStyle;

  const SemanticPillBadge({
    super.key,
    required this.label,
    required this.style,
    this.showDot = true,
    this.compact = false,
    this.icon,
    this.fontSize,
    this.padding,
    this.borderRadius = 999,
    this.textStyle,
  });

  @override
  Widget build(BuildContext context) {
    final effectivePadding = padding ??
        EdgeInsets.symmetric(
          horizontal: compact ? 9 : 12,
          vertical: compact ? 3 : 5,
        );
    final effectiveFontSize = fontSize ?? (compact ? 11.0 : 12.0);
    final dotSize = compact ? 6.0 : 7.0;
    final hasDot = showDot &&
        style.dot != null &&
        !style.outlineOnly &&
        !style.dashedBorder &&
        icon == null;
    final strokeWidth = (style.outlineOnly || style.dashedBorder) ? 1.4 : 1.0;

    final content = Padding(
      padding: effectivePadding,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: compact ? 11 : 12,
              color: style.text,
            ),
            SizedBox(width: compact ? 4 : 5),
          ] else if (hasDot) ...[
            Container(
              width: dotSize,
              height: dotSize,
              decoration: BoxDecoration(
                color: style.dot,
                shape: BoxShape.circle,
              ),
            ),
            SizedBox(width: compact ? 5 : 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textStyle ??
                  TextStyle(
                    fontSize: effectiveFontSize,
                    fontWeight: FontWeight.w600,
                    color: style.text,
                    height: 1.15,
                    letterSpacing: style.outlineOnly ? 0.45 : 0.1,
                  ),
            ),
          ),
        ],
      ),
    );

    if (style.dashedBorder) {
      return CustomPaint(
        painter: _DashedPillPainter(
          color: style.border,
          strokeWidth: strokeWidth,
          radius: borderRadius,
        ),
        child: content,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: style.outlineOnly ? Colors.transparent : style.background,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: style.border,
          width: strokeWidth,
        ),
      ),
      child: content,
    );
  }
}

class _DashedPillPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double radius;

  const _DashedPillPainter({
    required this.color,
    required this.strokeWidth,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(strokeWidth / 2),
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);

    const dashLength = 4.0;
    const gapLength = 3.0;
    for (final PathMetric metric in path.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final next = distance + dashLength;
        canvas.drawPath(
          metric.extractPath(distance, next.clamp(0.0, metric.length)),
          paint,
        );
        distance = next + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedPillPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.radius != radius;
}

/// Dense table variant: dot + coloured text without pill fill/border.
///
/// Matches `.mini` in `antaris-color-system-v2.html`: 8px dot using `tableDot`
/// and high-contrast `tableText` (dot omitted for `Not tracked`).
class SemanticDotLabel extends StatelessWidget {
  final String label;
  final SemanticBadgeStyle style;
  final bool compact;
  final TextStyle? textStyle;

  const SemanticDotLabel({
    super.key,
    required this.label,
    required this.style,
    this.compact = false,
    this.textStyle,
  });

  @override
  Widget build(BuildContext context) {
    final showDot = !style.dashedBorder && !style.outlineOnly && style.dot != null;
    final dotSize = compact ? 7.0 : 8.0;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showDot) ...[
          Container(
            width: dotSize,
            height: dotSize,
            decoration: BoxDecoration(
              color: style.effectiveTableDot,
              shape: BoxShape.circle,
            ),
          ),
          SizedBox(width: compact ? 6 : 8),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textStyle ??
                TextStyle(
                  fontSize: compact ? 12.0 : 13.0,
                  fontWeight: FontWeight.w600,
                  color: style.effectiveTableText,
                  height: 1.2,
                ),
          ),
        ),
      ],
    );
  }
}

/// Supported transaction & stock movement types in Antaris v2.
enum SemanticTransactionKind {
  purchase,
  sales,
  salesReturn,
  purchaseReturn,
  opening,
  adjustment,
}

/// Reusable badge for Transaction & Stock Movement types.
class TransactionBadge extends StatelessWidget {
  final SemanticTransactionKind kind;
  final String? label;
  final bool compact;
  final bool dense;

  const TransactionBadge({
    super.key,
    required this.kind,
    this.label,
    this.compact = false,
    this.dense = false,
  });

  factory TransactionBadge.fromRaw(
    String? rawType, {
    Key? key,
    String? label,
    bool compact = false,
    bool dense = false,
  }) {
    final normalized = (rawType ?? '').trim().toUpperCase().replaceAll(' ', '_');
    final kind = switch (normalized) {
      'PURCHASE' || 'INWARD' || 'GRN' || 'RESTORE' => SemanticTransactionKind.purchase,
      'SALES' || 'SALE' || 'POS' || 'INVOICE' || 'ORDER' || 'OUTWARD' =>
        SemanticTransactionKind.sales,
      'SALES_RETURN' || 'SALE_RETURN' || 'CREDIT_NOTE' => SemanticTransactionKind.salesReturn,
      'PURCHASE_RETURN' || 'DEBIT_NOTE' || 'RETURN' => SemanticTransactionKind.purchaseReturn,
      'OPENING' || 'OPENING_STOCK' => SemanticTransactionKind.opening,
      _ => SemanticTransactionKind.adjustment,
    };
    return TransactionBadge(
      key: key,
      kind: kind,
      label: label ?? _defaultLabel(kind),
      compact: compact,
      dense: dense,
    );
  }

  static SemanticBadgeStyle styleFor(SemanticTransactionKind kind) => switch (kind) {
        SemanticTransactionKind.purchase => TransactionTypeColors.purchase,
        SemanticTransactionKind.sales => TransactionTypeColors.sales,
        SemanticTransactionKind.salesReturn => TransactionTypeColors.salesReturn,
        SemanticTransactionKind.purchaseReturn => TransactionTypeColors.purchaseReturn,
        SemanticTransactionKind.opening => TransactionTypeColors.opening,
        SemanticTransactionKind.adjustment => TransactionTypeColors.adjustment,
      };

  static String _defaultLabel(SemanticTransactionKind kind) => switch (kind) {
        SemanticTransactionKind.purchase => 'Purchase',
        SemanticTransactionKind.sales => 'Sales',
        SemanticTransactionKind.salesReturn => 'Sales Return',
        SemanticTransactionKind.purchaseReturn => 'Purchase Return',
        SemanticTransactionKind.opening => 'Opening',
        SemanticTransactionKind.adjustment => 'Adjustment',
      };

  @override
  Widget build(BuildContext context) {
    final style = styleFor(kind);
    final text = label ?? _defaultLabel(kind);
    if (dense) {
      return SemanticDotLabel(label: text, style: style, compact: compact);
    }
    return SemanticPillBadge(label: text, style: style, compact: compact);
  }
}

/// Reusable badge for Purchase / Document / Product / Digital Store statuses.
class StatusBadge extends StatelessWidget {
  final String label;
  final SemanticBadgeStyle style;
  final bool compact;
  final bool dense;
  final bool showDot;

  const StatusBadge({
    super.key,
    required this.label,
    required this.style,
    this.compact = false,
    this.dense = false,
    this.showDot = true,
  });

  factory StatusBadge.purchase(
    String? rawStatus, {
    Key? key,
    String? label,
    bool compact = false,
    bool dense = false,
  }) {
    final normalized = (rawStatus ?? '').trim().toUpperCase().replaceAll(' ', '_');
    final display = label ??
        switch (normalized) {
          'COMPLETED' || 'RECEIVED' || 'FINALIZED' || 'POSTED' => 'Completed',
          'CANCELLED' || 'CANCELED' || 'VOID' || 'REJECTED' => 'Cancelled',
          'DRAFT' => 'Draft',
          _ => rawStatus?.trim().isNotEmpty == true ? rawStatus!.trim() : 'Draft',
        };
    return StatusBadge(
      key: key,
      label: display,
      style: PurchaseStatusColors.fromStatus(rawStatus),
      compact: compact,
      dense: dense,
    );
  }

  factory StatusBadge.product({
    Key? key,
    required bool isActive,
    bool compact = false,
    bool dense = false,
  }) =>
      StatusBadge(
        key: key,
        label: isActive ? 'Active' : 'Archived',
        style: isActive ? ProductStatusColors.active : ProductStatusColors.archived,
        compact: compact,
        dense: dense,
      );

  factory StatusBadge.digitalStore({
    Key? key,
    required bool isListed,
    String? listedLabel,
    String? unlistedLabel,
    bool compact = false,
    bool dense = false,
  }) =>
      StatusBadge(
        key: key,
        label: isListed ? (listedLabel ?? 'On store') : (unlistedLabel ?? 'Not listed'),
        style: isListed ? DigitalStoreStatusColors.onStore : DigitalStoreStatusColors.notListed,
        compact: compact,
        dense: dense,
      );

  factory StatusBadge.returned({
    Key? key,
    String label = 'Returned',
    bool isSalesSide = false,
    bool compact = false,
    bool dense = false,
  }) =>
      StatusBadge(
        key: key,
        label: label,
        style: isSalesSide ? MetaLabelColors.salesReturned : MetaLabelColors.returned,
        compact: compact,
        dense: dense,
      );

  @override
  Widget build(BuildContext context) {
    if (dense) {
      return SemanticDotLabel(label: label, style: style, compact: compact);
    }
    return SemanticPillBadge(
      label: label,
      style: style,
      compact: compact,
      showDot: showDot,
    );
  }
}

/// Separate outline-only `OVERDUE` flag (`#FCA5A5` border, `#C0292E` text, transparent bg + clock).
///
/// Must always accompany a primary PaymentStatusBadge rather than replacing it.
class OverdueFlag extends StatelessWidget {
  final String label;
  final bool compact;

  const OverdueFlag({
    super.key,
    this.label = 'OVERDUE',
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return SemanticPillBadge(
      label: label,
      style: PaymentStatusColors.overdueFlag,
      showDot: false,
      compact: compact,
      icon: Icons.access_time_rounded,
      fontSize: compact ? 10.0 : 10.5,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 2.5 : 3.5,
      ),
    );
  }
}

/// Reusable badge for Payment Statuses (`Paid`, `Partially paid`, `Pending`),
/// with optional secondary [OverdueFlag] when `isOverdue == true`.
class PaymentStatusBadge extends StatelessWidget {
  final String? status;
  final double? totalAmount;
  final double? paidAmount;
  final bool isOverdue;
  final bool compact;
  final bool dense;
  final String? labelOverride;

  const PaymentStatusBadge({
    super.key,
    this.status,
    this.totalAmount,
    this.paidAmount,
    this.isOverdue = false,
    this.compact = false,
    this.dense = false,
    this.labelOverride,
  });

  @override
  Widget build(BuildContext context) {
    final SemanticBadgeStyle resolvedStyle;
    final String resolvedLabel;

    if (totalAmount != null && paidAmount != null) {
      resolvedStyle = SemanticColors.derivePaymentStyle(
        totalAmount: totalAmount!,
        paidAmount: paidAmount!,
      );
      resolvedLabel = labelOverride ??
          SemanticColors.derivePaymentLabel(
            totalAmount: totalAmount!,
            paidAmount: paidAmount!,
          );
    } else {
      resolvedStyle = PaymentStatusColors.fromStatus(status);
      resolvedLabel = labelOverride ?? _formatPaymentStatus(status);
    }

    final primary = dense
        ? SemanticDotLabel(label: resolvedLabel, style: resolvedStyle, compact: compact)
        : SemanticPillBadge(label: resolvedLabel, style: resolvedStyle, compact: compact);

    if (!isOverdue) return primary;

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        primary,
        OverdueFlag(compact: compact),
      ],
    );
  }

  static String _formatPaymentStatus(String? raw) {
    final norm = (raw ?? '').trim().toUpperCase().replaceAll(' ', '_');
    return switch (norm) {
      'PAID' || 'SETTLED' || 'COMPLETED' || 'CLEAR' => 'Paid',
      'PARTIALLY_PAID' || 'PARTIAL' || 'PARTIAL_PAID' || 'PARTIALLY' => 'Partially paid',
      'PENDING' || 'UNPAID' || 'DUE' || 'OPEN' || 'OVERDUE' || 'BALANCE_DUE' => 'Pending',
      'REFUNDED' || 'RETURNED' => 'Returned',
      _ => raw?.trim().isNotEmpty == true ? raw!.trim() : 'Pending',
    };
  }
}

/// Supported stock levels matching `antaris-color-system-v2.html`.
enum SemanticStockState {
  inStock,
  lowStock,
  outOfStock,
  neverStocked,
  notTracked,
}

/// Reusable Stock Status badge preserving the distinction between `Never stocked`
/// (filled slate pill with dot) and `Not tracked` (dashed slate outline, transparent bg, no dot).
class StockStatusBadge extends StatelessWidget {
  final SemanticStockState state;
  final String? label;
  final bool compact;
  final bool dense;

  const StockStatusBadge({
    super.key,
    required this.state,
    this.label,
    this.compact = false,
    this.dense = false,
  });

  /// Derives stock state cleanly from product tracking & quantity attributes.
  factory StockStatusBadge.fromInventory({
    Key? key,
    required bool trackInventory,
    required double currentStock,
    double reorderLevel = 5,
    bool hasStockHistory = true,
    String? label,
    bool compact = false,
    bool dense = false,
  }) {
    final SemanticStockState state;
    if (!trackInventory) {
      state = SemanticStockState.notTracked;
    } else if (currentStock <= 0) {
      state = hasStockHistory
          ? SemanticStockState.outOfStock
          : SemanticStockState.neverStocked;
    } else if (currentStock <= reorderLevel) {
      state = SemanticStockState.lowStock;
    } else {
      state = SemanticStockState.inStock;
    }
    return StockStatusBadge(
      key: key,
      state: state,
      label: label,
      compact: compact,
      dense: dense,
    );
  }

  static SemanticBadgeStyle styleFor(SemanticStockState state) => switch (state) {
        SemanticStockState.inStock => StockStatusColors.inStock,
        SemanticStockState.lowStock => StockStatusColors.lowStock,
        SemanticStockState.outOfStock => StockStatusColors.outOfStock,
        SemanticStockState.neverStocked => StockStatusColors.neverStocked,
        SemanticStockState.notTracked => StockStatusColors.notTracked,
      };

  static String _defaultLabel(SemanticStockState state) => switch (state) {
        SemanticStockState.inStock => 'In stock',
        SemanticStockState.lowStock => 'Low stock',
        SemanticStockState.outOfStock => 'Out of stock',
        SemanticStockState.neverStocked => 'Never stocked',
        SemanticStockState.notTracked => 'Not tracked',
      };

  @override
  Widget build(BuildContext context) {
    final style = styleFor(state);
    final text = label ?? _defaultLabel(state);
    if (dense) {
      return SemanticDotLabel(label: text, style: style, compact: compact);
    }
    return SemanticPillBadge(
      label: text,
      style: style,
      compact: compact,
      showDot: state != SemanticStockState.notTracked,
    );
  }
}

/// Informational product/transaction attribute tag (`GST`, `Variant`, `Batch`, `Serial tracked`, `Brand`).
///
/// Strictly informational — renders without status dots.
class AttributeBadge extends StatelessWidget {
  final String label;
  final SemanticBadgeStyle style;
  final bool compact;

  const AttributeBadge({
    super.key,
    required this.label,
    required this.style,
    this.compact = true,
  });

  const AttributeBadge.gst({
    super.key,
    this.label = 'GST',
    this.compact = true,
  }) : style = AttributeLabelColors.gst;

  const AttributeBadge.variant({
    super.key,
    this.label = 'Variant',
    this.compact = true,
  }) : style = AttributeLabelColors.variant;

  const AttributeBadge.batch({
    super.key,
    this.label = 'Batch',
    this.compact = true,
  }) : style = AttributeLabelColors.batch;

  const AttributeBadge.serialTracked({
    super.key,
    this.label = 'Serial tracked',
    this.compact = true,
  }) : style = AttributeLabelColors.serialTracked;

  const AttributeBadge.brand({
    super.key,
    this.label = 'Brand',
    this.compact = true,
  }) : style = AttributeLabelColors.brand;

  @override
  Widget build(BuildContext context) {
    return SemanticPillBadge(
      label: label,
      style: style,
      showDot: false,
      compact: compact,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 11,
        vertical: compact ? 3 : 4,
      ),
    );
  }
}

/// Compact 7px-radius monospace version metadata pill (`v2`, `v3 · corrected`).
class VersionTag extends StatelessWidget {
  final String versionLabel;
  final bool isCorrected;
  final bool compact;

  const VersionTag({
    super.key,
    required this.versionLabel,
    this.isCorrected = false,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final style = isCorrected
        ? MetaLabelColors.versionCorrected
        : MetaLabelColors.version;
    return SemanticPillBadge(
      label: versionLabel,
      style: style,
      showDot: false,
      borderRadius: 7,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 2 : 3,
      ),
      textStyle: TextStyle(
        fontFamily: 'monospace',
        fontSize: compact ? 10.5 : 11.5,
        fontWeight: FontWeight.w500,
        color: style.text,
        height: 1.15,
      ),
    );
  }
}
