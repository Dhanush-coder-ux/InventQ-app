import 'package:flutter/material.dart';
import 'package:mobile_app/core/theme/semantic_colors.dart';
import 'package:mobile_app/core/widgets/semantic_badges.dart' show SemanticStockState;

enum StockStatusType {
  inStock,
  lowStock,
  outOfStock,
  neverStocked,
  notTracked;

  String get label {
    switch (this) {
      case StockStatusType.inStock:
        return 'In stock';
      case StockStatusType.lowStock:
        return 'Low stock';
      case StockStatusType.outOfStock:
        return 'Out of stock';
      case StockStatusType.neverStocked:
        return 'Never stocked';
      case StockStatusType.notTracked:
        return 'Not tracked';
    }
  }

  SemanticStockState get semanticState {
    switch (this) {
      case StockStatusType.inStock:
        return SemanticStockState.inStock;
      case StockStatusType.lowStock:
        return SemanticStockState.lowStock;
      case StockStatusType.outOfStock:
        return SemanticStockState.outOfStock;
      case StockStatusType.neverStocked:
        return SemanticStockState.neverStocked;
      case StockStatusType.notTracked:
        return SemanticStockState.notTracked;
    }
  }

  SemanticBadgeStyle get semanticStyle {
    switch (this) {
      case StockStatusType.inStock:
        return StockStatusColors.inStock;
      case StockStatusType.lowStock:
        return StockStatusColors.lowStock;
      case StockStatusType.outOfStock:
        return StockStatusColors.outOfStock;
      case StockStatusType.neverStocked:
        return StockStatusColors.neverStocked;
      case StockStatusType.notTracked:
        return StockStatusColors.notTracked;
    }
  }

  Color get color => semanticStyle.effectiveTableText;

  Color get backgroundColor => semanticStyle.background;
}

enum ExpiryStatus {
  expired,
  expiresToday,
  urgent, // <= 90 days
  normal, // > 90 days
  depleted;

  String label(int? days) {
    switch (this) {
      case ExpiryStatus.depleted:
        return 'Depleted';
      case ExpiryStatus.expired:
        return 'Expired (${days?.abs() ?? 0}d ago)';
      case ExpiryStatus.expiresToday:
        return 'Expires Today';
      case ExpiryStatus.urgent:
      case ExpiryStatus.normal:
        return '${days ?? 0} days left';
    }
  }

  Color get color {
    switch (this) {
      case ExpiryStatus.depleted:
        return const Color(0xFF64748B);
      case ExpiryStatus.expired:
        return const Color(0xFFDC2626);
      case ExpiryStatus.expiresToday:
        return const Color(0xFFEA580C);
      case ExpiryStatus.urgent:
        return const Color(0xFFD97706);
      case ExpiryStatus.normal:
        return const Color(0xFF16A34A);
    }
  }

  Color get backgroundColor {
    switch (this) {
      case ExpiryStatus.depleted:
        return const Color(0xFFF1F5F9);
      case ExpiryStatus.expired:
        return const Color(0xFFFEE2E2);
      case ExpiryStatus.expiresToday:
        return const Color(0xFFFFEDD5);
      case ExpiryStatus.urgent:
        return const Color(0xFFFEF3C7);
      case ExpiryStatus.normal:
        return const Color(0xFFDCFCE7);
    }
  }
}

/// Ported 1:1 from React `StockTree.tsx`
class StockCalculator {
  /// Calculate the days remaining until expiry using local midnight boundaries
  static int? calculateDaysToExpiry(DateTime? expiryDate, [DateTime? currentDate]) {
    if (expiryDate == null) return null;

    final expMidnight = DateTime(expiryDate.year, expiryDate.month, expiryDate.day);
    final now = currentDate ?? DateTime.now();
    final todayMidnight = DateTime(now.year, now.month, now.day);

    final diffMs = expMidnight.difference(todayMidnight).inMilliseconds;
    return (diffMs / (1000 * 60 * 60 * 24)).round();
  }

  /// Evaluates batch expiry status given the date and available quantity
  static ExpiryStatus getExpiryStatus(DateTime? expiryDate, double quantity, [DateTime? currentDate]) {
    if (quantity <= 0) return ExpiryStatus.depleted;
    final days = calculateDaysToExpiry(expiryDate, currentDate);
    if (days == null) return ExpiryStatus.normal;

    if (days < 0) return ExpiryStatus.expired;
    if (days == 0) return ExpiryStatus.expiresToday;
    if (days <= 90) return ExpiryStatus.urgent;
    return ExpiryStatus.normal;
  }

  /// Formats location string from components (warehouse, shelf, bin)
  static String formatLocation({
    String? warehouse,
    String? shelf,
    String? bin,
    String? fallback,
  }) {
    final parts = [warehouse, shelf, bin].where((p) => p != null && p.trim().isNotEmpty).toList();
    if (parts.isNotEmpty) return parts.join(' / ');
    return fallback ?? 'Store Front';
  }
}
