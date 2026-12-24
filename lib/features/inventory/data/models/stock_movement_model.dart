import 'package:flutter/material.dart';
import 'package:mobile_app/core/theme/semantic_colors.dart';

enum MovementType {
  opening,
  stockCreated,
  purchase,
  poPurchase,
  purchaseUpdate,
  purchaseCancel,
  purchaseReturn,
  sales,
  saleReturn,
  transfer,
  stockAdjustment,
  production;

  String get label {
    switch (this) {
      case MovementType.opening:
        return 'Opening Stock';
      case MovementType.stockCreated:
        return 'Stock Created';
      case MovementType.purchase:
        return 'Purchase';
      case MovementType.poPurchase:
        return 'PO Purchase';
      case MovementType.purchaseUpdate:
        return 'Purchase Update';
      case MovementType.purchaseCancel:
        return 'Purchase Cancel';
      case MovementType.purchaseReturn:
        return 'Purchase Return';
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

  SemanticBadgeStyle get semanticStyle {
    switch (this) {
      case MovementType.opening:
      case MovementType.stockCreated:
        return TransactionTypeColors.opening;
      case MovementType.purchase:
      case MovementType.poPurchase:
      case MovementType.production:
        return TransactionTypeColors.purchase;
      case MovementType.sales:
      case MovementType.transfer:
        return TransactionTypeColors.sales;
      case MovementType.saleReturn:
        return TransactionTypeColors.salesReturn;
      case MovementType.purchaseCancel:
      case MovementType.purchaseReturn:
        return TransactionTypeColors.purchaseReturn;
      case MovementType.stockAdjustment:
      case MovementType.purchaseUpdate:
        return TransactionTypeColors.adjustment;
    }
  }

  Color get color => semanticStyle.text;

  Color get backgroundColor => semanticStyle.background;

  Color get borderColor => semanticStyle.border;

  Color get dotColor => semanticStyle.dot ?? semanticStyle.text;

  IconData get icon {
    switch (this) {
      case MovementType.opening:
      case MovementType.stockCreated:
      case MovementType.purchase:
      case MovementType.poPurchase:
      case MovementType.saleReturn:
      case MovementType.production:
        return Icons.trending_up_rounded;
      case MovementType.sales:
      case MovementType.purchaseCancel:
        return Icons.trending_down_rounded;
      case MovementType.purchaseReturn:
        return Icons.assignment_return_outlined;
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
