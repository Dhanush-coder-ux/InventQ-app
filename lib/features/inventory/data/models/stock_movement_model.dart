import 'package:flutter/material.dart';

enum MovementType {
  opening,
  purchase,
  poPurchase,
  purchaseUpdate,
  purchaseCancel,
  sales,
  saleReturn,
  transfer,
  stockAdjustment,
  production;

  String get label {
    switch (this) {
      case MovementType.opening:
        return 'Opening Stock';
      case MovementType.purchase:
        return 'Direct Purchase';
      case MovementType.poPurchase:
        return 'PO Purchase';
      case MovementType.purchaseUpdate:
        return 'Purchase Update';
      case MovementType.purchaseCancel:
        return 'Purchase Cancel';
      case MovementType.sales:
        return 'Sales';
      case MovementType.saleReturn:
        return 'Sale Return';
      case MovementType.transfer:
        return 'Transfer';
      case MovementType.stockAdjustment:
        return 'Adjustment';
      case MovementType.production:
        return 'Production';
    }
  }

  Color get color {
    switch (this) {
      case MovementType.opening:
      case MovementType.purchase:
      case MovementType.poPurchase:
      case MovementType.saleReturn:
      case MovementType.production:
        return const Color(0xFF16A34A); // Emerald / Green
      case MovementType.sales:
      case MovementType.purchaseCancel:
        return const Color(0xFFDC2626); // Rose / Red
      case MovementType.transfer:
        return const Color(0xFF2563EB); // Blue
      case MovementType.stockAdjustment:
      case MovementType.purchaseUpdate:
        return const Color(0xFF7C3AED); // Violet
    }
  }

  Color get backgroundColor {
    switch (this) {
      case MovementType.opening:
      case MovementType.purchase:
      case MovementType.poPurchase:
      case MovementType.saleReturn:
      case MovementType.production:
        return const Color(0xFFDCFCE7);
      case MovementType.sales:
      case MovementType.purchaseCancel:
        return const Color(0xFFFEE2E2);
      case MovementType.transfer:
        return const Color(0xFFDBEAFE);
      case MovementType.stockAdjustment:
      case MovementType.purchaseUpdate:
        return const Color(0xFFF3E8FF);
    }
  }

  IconData get icon {
    switch (this) {
      case MovementType.opening:
      case MovementType.purchase:
      case MovementType.poPurchase:
      case MovementType.saleReturn:
      case MovementType.production:
        return Icons.trending_up_rounded;
      case MovementType.sales:
      case MovementType.purchaseCancel:
        return Icons.trending_down_rounded;
      case MovementType.transfer:
        return Icons.swap_horiz_rounded;
      case MovementType.stockAdjustment:
      case MovementType.purchaseUpdate:
        return Icons.tune_rounded;
    }
  }
}

class StockMovementRecord {
  final String id;
  final String reference;
  final MovementType type;
  final String productId;
  final String productName;
  final String sku;
  final String? variantId;
  final String? variantName;
  final String? batchId;
  final String? batchNumber;
  final DateTime? mfgDate;
  final DateTime? expDate;
  final List<String> serialNumbers;
  final double quantity; // Signed: positive for IN, negative for OUT
  final double stocksBefore;
  final double stocksAfter;
  final String sourceLocation;
  final String destinationLocation;
  final DateTime timestamp;
  final String executedBy;
  final String? notes;

  const StockMovementRecord({
    required this.id,
    required this.reference,
    required this.type,
    required this.productId,
    required this.productName,
    required this.sku,
    this.variantId,
    this.variantName,
    this.batchId,
    this.batchNumber,
    this.mfgDate,
    this.expDate,
    this.serialNumbers = const [],
    required this.quantity,
    required this.stocksBefore,
    required this.stocksAfter,
    this.sourceLocation = 'Warehouse A',
    this.destinationLocation = 'Store Front',
    required this.timestamp,
    required this.executedBy,
    this.notes,
  });

  bool get isInbound => quantity > 0;
  bool get isOutbound => quantity < 0;

  String get formattedQuantity =>
      quantity > 0 ? '+${quantity.toStringAsFixed(quantity.truncateToDouble() == quantity ? 0 : 2)}' : quantity.toStringAsFixed(quantity.truncateToDouble() == quantity ? 0 : 2);
}
