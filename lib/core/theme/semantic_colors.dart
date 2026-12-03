import 'package:flutter/material.dart';

/// Immutable colour pairing for an Antaris v2 semantic badge, tag, or dense table indicator.
///
/// Matches `antaris-color-system-v2.html` tokens verbatim:
/// - Pill badges use [background], [border], [text], and optional [dot].
/// - Dense tables (`SemanticDotLabel`) use [tableText] and [tableDot] when available.
/// - Special badges set [outlineOnly] (e.g. Overdue) or [dashedBorder] (e.g. Not tracked).
@immutable
class SemanticBadgeStyle {
  final Color background;
  final Color border;
  final Color text;
  final Color? dot;
  final Color? tableText;
  final Color? tableDot;
  final bool outlineOnly;
  final bool dashedBorder;

  const SemanticBadgeStyle({
    required this.background,
    required this.border,
    required this.text,
    this.dot,
    this.tableText,
    this.tableDot,
    this.outlineOnly = false,
    this.dashedBorder = false,
  });

  /// Effective text colour in dense tables (falls back to [text] if unspecified).
  Color get effectiveTableText => tableText ?? text;

  /// Effective dot colour in dense tables (falls back to [dot] or [text]).
  Color get effectiveTableDot => tableDot ?? dot ?? text;
}

/// A. Transaction and Movement Type semantic tokens (v2 spec + dense table variants).
abstract final class TransactionTypeColors {
  TransactionTypeColors._();

  static const SemanticBadgeStyle purchase = SemanticBadgeStyle(
    background: Color(0xFFDBFBE8),
    border: Color(0xFF7EE2A8),
    text: Color(0xFF0F5132),
    dot: Color(0xFF12A150),
    tableText: Color(0xFF197A45),
    tableDot: Color(0xFF22B563),
  );

  static const SemanticBadgeStyle sales = SemanticBadgeStyle(
    background: Color(0xFFDCEEFE),
    border: Color(0xFF8FC5F8),
    text: Color(0xFF0A4585),
    dot: Color(0xFF1877E5),
    tableText: Color(0xFF1565C7),
    tableDot: Color(0xFF3B94F0),
  );

  static const SemanticBadgeStyle salesReturn = SemanticBadgeStyle(
    background: Color(0xFFEAE6FE),
    border: Color(0xFFC4B8FA),
    text: Color(0xFF3A2A85),
    dot: Color(0xFF7C5CE6),
    tableText: Color(0xFF5741B8),
    tableDot: Color(0xFF9478F0),
  );

  static const SemanticBadgeStyle purchaseReturn = SemanticBadgeStyle(
    background: Color(0xFFFDE4EE),
    border: Color(0xFFF9AECB),
    text: Color(0xFF7A1F42),
    dot: Color(0xFFDB3F76),
    tableText: Color(0xFFA82F5C),
    tableDot: Color(0xFFE9679A),
  );

  static const SemanticBadgeStyle opening = SemanticBadgeStyle(
    background: Color(0xFFD2F4F0),
    border: Color(0xFF79DDD4),
    text: Color(0xFF0A5450),
    dot: Color(0xFF0FA79B),
    tableText: Color(0xFF0E766D),
    tableDot: Color(0xFF17BFAF),
  );

  static const SemanticBadgeStyle adjustment = SemanticBadgeStyle(
    background: Color(0xFFFEF1D0),
    border: Color(0xFFFACC5F),
    text: Color(0xFF78430A),
    dot: Color(0xFFF0A414),
    tableText: Color(0xFF9A6208),
    tableDot: Color(0xFFF5B72E),
  );

  /// Stock movement signed quantity indicator colours (`+qty` vs `-qty`).
  static const Color positiveQtyText = Color(0xFF197A45);
  static const Color negativeQtyText = Color(0xFFB2431F);

  /// Resolve by raw transaction/movement type string (e.g. 'PURCHASE', 'SALES_RETURN').
  static SemanticBadgeStyle fromKey(String? rawType) {
    final normalized = (rawType ?? '').trim().toUpperCase().replaceAll(' ', '_');
    return switch (normalized) {
      'PURCHASE' || 'INWARD' || 'GRN' || 'RESTORE' => purchase,
      'SALES' || 'SALE' || 'POS' || 'INVOICE' || 'ORDER' || 'OUTWARD' => sales,
      'SALES_RETURN' || 'SALE_RETURN' || 'CREDIT_NOTE' => salesReturn,
      'PURCHASE_RETURN' || 'DEBIT_NOTE' || 'RETURN' => purchaseReturn,
      'OPENING' || 'OPENING_STOCK' => opening,
      'ADJUSTMENT' || 'STOCK_ADJUSTMENT' || 'UPDATE' || 'DAMAGE' || 'WASTAGE' => adjustment,
      _ => ProductStatusColors.archived,
    };
  }
}

/// B. Informational Attribute Label tokens (never carry status dots per v2 spec).
abstract final class AttributeLabelColors {
  AttributeLabelColors._();

  static const SemanticBadgeStyle gst = SemanticBadgeStyle(
    background: Color(0xFFD2F4F0),
    border: Color(0xFF79DDD4),
    text: Color(0xFF0A5450),
  );

  static const SemanticBadgeStyle variant = SemanticBadgeStyle(
    background: Color(0xFFEAE6FE),
    border: Color(0xFFC4B8FA),
    text: Color(0xFF3A2A85),
  );

  static const SemanticBadgeStyle batch = SemanticBadgeStyle(
    background: Color(0xFFFFEBDC),
    border: Color(0xFFFDBE96),
    text: Color(0xFF7C3A0F),
  );

  static const SemanticBadgeStyle serialTracked = SemanticBadgeStyle(
    background: Color(0xFFFAE3FB),
    border: Color(0xFFEFAFF2),
    text: Color(0xFF6B1F70),
  );

  static const SemanticBadgeStyle brand = SemanticBadgeStyle(
    background: Color(0xFFEEF1F5),
    border: Color(0xFFCBD3DE),
    text: Color(0xFF38414F),
  );
}

/// C. Purchase Status semantic tokens.
abstract final class PurchaseStatusColors {
  PurchaseStatusColors._();

  static const SemanticBadgeStyle completed = SemanticBadgeStyle(
    background: Color(0xFFDBFBE8),
    border: Color(0xFF7EE2A8),
    text: Color(0xFF0F5132),
    dot: Color(0xFF12A150),
    tableText: Color(0xFF197A45),
    tableDot: Color(0xFF22B563),
  );

  static const SemanticBadgeStyle draft = SemanticBadgeStyle(
    background: Color(0xFFEEF1F5),
    border: Color(0xFFCBD3DE),
    text: Color(0xFF38414F),
    dot: Color(0xFF7C8798),
    tableText: Color(0xFF5A6472),
    tableDot: Color(0xFF98A2B3),
  );

  static const SemanticBadgeStyle cancelled = SemanticBadgeStyle(
    background: Color(0xFFFEE2E2),
    border: Color(0xFFFCA5A5),
    text: Color(0xFF7F1D1D),
    dot: Color(0xFFE5484D),
    tableText: Color(0xFFB42222),
    tableDot: Color(0xFFEF6B6B),
  );

  static SemanticBadgeStyle fromStatus(String? status) {
    final normalized = (status ?? '').trim().toUpperCase().replaceAll(' ', '_');
    return switch (normalized) {
      'COMPLETED' || 'RECEIVED' || 'FINALIZED' || 'POSTED' || 'DELIVERED' || 'ACTIVE' => completed,
      'CANCELLED' || 'CANCELED' || 'VOID' || 'REJECTED' || 'FAILED' || 'DELETED' => cancelled,
      'DRAFT' || 'HOLD' || 'ARCHIVED' => draft,
      'ORDERED' || 'IN_TRANSIT' || 'DISPATCHED' || 'CONFIRMED' || 'PROCESSING' =>
        TransactionTypeColors.sales,
      'PARTIALLY_RECEIVED' || 'PARTIAL' => PaymentStatusColors.partiallyPaid,
      'PENDING' || 'WAITING' => PaymentStatusColors.pending,
      _ => draft,
    };
  }
}

/// D. Payment Status semantic tokens + separate outline-only Overdue flag.
///
/// Payment status must be derived from actual payment entries and outstanding amounts.
/// Overdue is strictly an outline-only secondary flag, never a 4th filled status pill.
abstract final class PaymentStatusColors {
  PaymentStatusColors._();

  static const SemanticBadgeStyle paid = SemanticBadgeStyle(
    background: Color(0xFFDBFBE8),
    border: Color(0xFF7EE2A8),
    text: Color(0xFF0F5132),
    dot: Color(0xFF12A150),
    tableText: Color(0xFF197A45),
    tableDot: Color(0xFF22B563),
  );

  static const SemanticBadgeStyle partiallyPaid = SemanticBadgeStyle(
    background: Color(0xFFFEF1D0),
    border: Color(0xFFFACC5F),
    text: Color(0xFF78430A),
    dot: Color(0xFFF0A414),
    tableText: Color(0xFF9A6208),
    tableDot: Color(0xFFF5B72E),
  );

  static const SemanticBadgeStyle pending = SemanticBadgeStyle(
    background: Color(0xFFFFE4DB),
    border: Color(0xFFFDB29B),
    text: Color(0xFF7E2D14),
    dot: Color(0xFFE85D34),
    tableText: Color(0xFFB2431F),
    tableDot: Color(0xFFF0805C),
  );

  /// Separate outline-only Overdue flag (transparent fill, `#FCA5A5` border, `#C0292E` text).
  static const SemanticBadgeStyle overdueFlag = SemanticBadgeStyle(
    background: Colors.transparent,
    border: Color(0xFFFCA5A5),
    text: Color(0xFFC0292E),
    outlineOnly: true,
  );

  static SemanticBadgeStyle fromStatus(String? status) {
    final normalized = (status ?? '').trim().toUpperCase().replaceAll(' ', '_');
    return switch (normalized) {
      'PAID' || 'SETTLED' || 'COMPLETED' || 'CLEAR' => paid,
      'PARTIALLY_PAID' || 'PARTIAL' || 'PARTIAL_PAID' || 'PARTIALLY' => partiallyPaid,
      'PENDING' || 'UNPAID' || 'DUE' || 'OPEN' || 'OVERDUE' || 'BALANCE_DUE' => pending,
      'REFUNDED' || 'RETURNED' => MetaLabelColors.returned,
      _ => pending,
    };
  }
}

/// E. Stock Status semantic tokens + dashed-outline Not tracked indicator.
///
/// Distinct from `neverStocked` (tracked product with zero opening/inward stock):
/// `notTracked` is transparent with a dashed `#CBD3DE` border and NO dot.
abstract final class StockStatusColors {
  StockStatusColors._();

  static const SemanticBadgeStyle inStock = SemanticBadgeStyle(
    background: Color(0xFFDBFBE8),
    border: Color(0xFF7EE2A8),
    text: Color(0xFF0F5132),
    dot: Color(0xFF12A150),
    tableText: Color(0xFF197A45),
    tableDot: Color(0xFF22B563),
  );

  static const SemanticBadgeStyle lowStock = SemanticBadgeStyle(
    background: Color(0xFFFEF1D0),
    border: Color(0xFFFACC5F),
    text: Color(0xFF78430A),
    dot: Color(0xFFF0A414),
    tableText: Color(0xFF9A6208),
    tableDot: Color(0xFFF5B72E),
  );

  static const SemanticBadgeStyle outOfStock = SemanticBadgeStyle(
    background: Color(0xFFFFE4DB),
    border: Color(0xFFFDB29B),
    text: Color(0xFF7E2D14),
    dot: Color(0xFFE85D34),
    tableText: Color(0xFFB2431F),
    tableDot: Color(0xFFF0805C),
  );

  static const SemanticBadgeStyle neverStocked = SemanticBadgeStyle(
    background: Color(0xFFEEF1F5),
    border: Color(0xFFCBD3DE),
    text: Color(0xFF38414F),
    dot: Color(0xFF7C8798),
    tableText: Color(0xFF5A6472),
    tableDot: Color(0xFF98A2B3),
  );

  static const SemanticBadgeStyle notTracked = SemanticBadgeStyle(
    background: Colors.transparent,
    border: Color(0xFFCBD3DE),
    text: Color(0xFF4B5567),
    tableText: Color(0xFF78839A),
    dashedBorder: true,
  );
}

/// F1. Product lifecycle status (reuses Completed Green & Draft Slate).
abstract final class ProductStatusColors {
  ProductStatusColors._();

  static const SemanticBadgeStyle active = PurchaseStatusColors.completed;
  static const SemanticBadgeStyle archived = PurchaseStatusColors.draft;
}

/// F2. Digital Store visibility status (reuses Sales Blue & Draft Slate).
abstract final class DigitalStoreStatusColors {
  DigitalStoreStatusColors._();

  static const SemanticBadgeStyle onStore = TransactionTypeColors.sales;
  static const SemanticBadgeStyle notListed = PurchaseStatusColors.draft;
}

/// F3. Version metadata & Returned / Partially returned tags.
abstract final class MetaLabelColors {
  MetaLabelColors._();

  /// Standard version tag (`v2`): 7px radius, monospace styling.
  static const SemanticBadgeStyle version = SemanticBadgeStyle(
    background: Color(0xFFEAECFB),
    border: Color(0xFFC3C9F2),
    text: Color(0xFF363E8F),
  );

  /// Amended / corrected version tag (`v3 · corrected`): reuses Sales Return violet.
  static const SemanticBadgeStyle versionCorrected = SemanticBadgeStyle(
    background: Color(0xFFEAE6FE),
    border: Color(0xFFC4B8FA),
    text: Color(0xFF3A2A85),
  );

  /// Returned / Partially returned record badge (Purchase Return rose).
  static const SemanticBadgeStyle returned = SemanticBadgeStyle(
    background: Color(0xFFFDE4EE),
    border: Color(0xFFF9AECB),
    text: Color(0xFF7A1F42),
    dot: Color(0xFFDB3F76),
    tableText: Color(0xFFA82F5C),
    tableDot: Color(0xFFE9679A),
  );

  /// Sales-side return badge (Sales Return violet).
  static const SemanticBadgeStyle salesReturned = TransactionTypeColors.salesReturn;
}

/// Unified entry point for the Antaris Label Colour System v2.
abstract final class SemanticColors {
  SemanticColors._();

  /// Positive / neutral / warning / destructive semantic convenience accessors.
  static const SemanticBadgeStyle positive = PurchaseStatusColors.completed;
  static const SemanticBadgeStyle warning = PaymentStatusColors.partiallyPaid;
  static const SemanticBadgeStyle danger = PurchaseStatusColors.cancelled;
  static const SemanticBadgeStyle dangerAlert = StockStatusColors.outOfStock;
  static const SemanticBadgeStyle info = TransactionTypeColors.sales;
  static const SemanticBadgeStyle neutral = PurchaseStatusColors.draft;

  /// Derives a PaymentStatus style cleanly from paid amount vs total amount.
  static SemanticBadgeStyle derivePaymentStyle({
    required double totalAmount,
    required double paidAmount,
  }) {
    if (totalAmount <= 0 || paidAmount >= totalAmount - 0.01) {
      return PaymentStatusColors.paid;
    }
    if (paidAmount > 0.01) {
      return PaymentStatusColors.partiallyPaid;
    }
    return PaymentStatusColors.pending;
  }

  /// Derives a canonical PaymentStatus label from paid amount vs total amount.
  static String derivePaymentLabel({
    required double totalAmount,
    required double paidAmount,
  }) {
    if (totalAmount <= 0 || paidAmount >= totalAmount - 0.01) {
      return 'Paid';
    }
    if (paidAmount > 0.01) {
      return 'Partially paid';
    }
    return 'Pending';
  }
}
