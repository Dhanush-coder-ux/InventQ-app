class SerialCandidate {
  final String id;
  final String name;
  final String status;

  const SerialCandidate({
    required this.id,
    required this.name,
    this.status = 'AVAILABLE',
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SerialCandidate && id == other.id && name == other.name;

  @override
  int get hashCode => Object.hash(id, name);
}

class SerialAssignmentItemInput {
  final String key;
  final String? orderItemId;
  final String productId;
  final String? variantId;
  final String? batchId;
  final String name;
  final String? variantLabel;
  final int quantity;
  final List<SerialCandidate> availableSerials;

  const SerialAssignmentItemInput({
    required this.key,
    this.orderItemId,
    required this.productId,
    this.variantId,
    this.batchId,
    required this.name,
    this.variantLabel,
    required this.quantity,
    required this.availableSerials,
  });

  bool get hasInsufficientStock => availableSerials.length < quantity;
}

class SerialAssignmentPayload {
  final String? orderItemId;
  final String productId;
  final String? variantId;
  final String? batchId;
  final List<SerialCandidate> serials;

  const SerialAssignmentPayload({
    this.orderItemId,
    required this.productId,
    this.variantId,
    this.batchId,
    required this.serials,
  });

  Map<String, dynamic> toJson() => {
        if (orderItemId != null) 'order_item_id': orderItemId,
        'product_id': productId,
        if (variantId != null) 'variant_id': variantId,
        if (batchId != null) 'batch_id': batchId,
        'serialno_infos': serials
            .map((s) => {'id': s.id, 'name': s.name})
            .toList(),
      };
}
