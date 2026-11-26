import '../../inventory/data/models/stock_item_model.dart';
import '../../products/data/models/product_model.dart';
import '../data/models/order_model.dart';
import '../data/models/order_serial_assignment.dart';

class OrderSerialHelper {
  OrderSerialHelper._();

  /// Extracts available (`SerialStatus.available`) serial candidates from a
  /// [StockItemModel], prioritizing variant-specific serials when [variantId]
  /// is supplied, and deduplicating by `(id, name)`.
  static List<SerialCandidate> extractAvailableSerials(
    StockItemModel? stockItem, {
    String? variantId,
  }) {
    if (stockItem == null) return const [];

    final seen = <String>{};
    final out = <SerialCandidate>[];

    void addSerial(ProductSerialModel sn) {
      if (sn.status != SerialStatus.available) return;
      if (variantId != null &&
          sn.variantId != null &&
          sn.variantId != variantId) {
        return;
      }
      final key = '${sn.id}::${sn.serialNumber}';
      if (seen.add(key)) {
        out.add(SerialCandidate(
          id: sn.id,
          name: sn.serialNumber,
          status: 'AVAILABLE',
        ));
      }
    }

    for (final sn in stockItem.serials) {
      addSerial(sn);
    }

    return out;
  }

  /// Identifies line items in a `PENDING` order that require serial number
  /// assignment on acceptance, matching React `buildSerialAssignmentItems`.
  static List<SerialAssignmentItemInput> buildSerialAssignmentItems(
    List<OrderItemModel> orderItems,
    Map<String, StockItemModel> stockByProductId,
  ) {
    final result = <SerialAssignmentItemInput>[];

    for (var idx = 0; idx < orderItems.length; idx++) {
      final item = orderItems[idx];

      // Skip items that already have serial numbers assigned
      if (item.serialNumbers.isNotEmpty) continue;

      if (item.productId.isEmpty) continue;

      final stockItem = stockByProductId[item.productId];
      final isSerialProduct =
          (stockItem?.hasSerials ?? false) || item.hasSerialNo;
      if (!isSerialProduct) continue;

      final qty = item.quantity.round().clamp(1, 9999);
      final availableSerials = extractAvailableSerials(
        stockItem,
        variantId: item.variantId,
      );

      final key = item.id.isNotEmpty
          ? item.id
          : '${item.productId}-${item.variantId ?? ''}-${item.batchId ?? ''}-$idx';

      result.add(SerialAssignmentItemInput(
        key: key,
        orderItemId: item.id.isNotEmpty ? item.id : null,
        productId: item.productId,
        variantId: item.variantId,
        batchId: item.batchId,
        name: item.name.isNotEmpty
            ? item.name
            : (stockItem?.name ?? 'Item ${idx + 1}'),
        variantLabel: item.variantName,
        quantity: qty,
        availableSerials: availableSerials,
      ));
    }

    return result;
  }
}
