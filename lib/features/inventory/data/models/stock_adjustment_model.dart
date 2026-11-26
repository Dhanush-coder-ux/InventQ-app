enum StockAdjustmentType {
  increment,
  decrement;

  String get label => this == StockAdjustmentType.increment ? 'Increase (+)' : 'Decrease (−)';
}

enum StockAdjustmentReason {
  damaged,
  expired,
  lostStolen,
  stockCorrection,
  returnedDefective;

  String get label {
    switch (this) {
      case StockAdjustmentReason.damaged:
        return 'Damaged';
      case StockAdjustmentReason.expired:
        return 'Expired';
      case StockAdjustmentReason.lostStolen:
        return 'Lost / Stolen';
      case StockAdjustmentReason.stockCorrection:
        return 'Stock Correction';
      case StockAdjustmentReason.returnedDefective:
        return 'Returned (Defective)';
    }
  }
}

class StockAdjustmentItem {
  final String productId;
  final String productName;
  final String? variantId;
  final String? variantName;
  final String? batchId;
  final String? batchName;
  final StockAdjustmentType type;
  final double quantity;
  final StockAdjustmentReason reason;
  final String? notes;
  final List<String> serialNumbers;
  final double currentStock;

  const StockAdjustmentItem({
    required this.productId,
    required this.productName,
    this.variantId,
    this.variantName,
    this.batchId,
    this.batchName,
    required this.type,
    required this.quantity,
    required this.reason,
    this.notes,
    this.serialNumbers = const [],
    required this.currentStock,
  });

  double get resultingStock {
    if (type == StockAdjustmentType.increment) {
      return currentStock + quantity;
    } else {
      return (currentStock - quantity).clamp(0, double.infinity);
    }
  }
}

class StockAdjustmentSubmission {
  final String id;
  final DateTime date;
  final String? notes;
  final List<StockAdjustmentItem> items;

  const StockAdjustmentSubmission({
    required this.id,
    required this.date,
    this.notes,
    required this.items,
  });

  double get netStockImpact {
    return items.fold<double>(0, (acc, item) {
      return acc + (item.type == StockAdjustmentType.increment ? item.quantity : -item.quantity);
    });
  }
}
