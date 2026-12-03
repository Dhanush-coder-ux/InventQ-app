import 'package:flutter/material.dart';
import 'package:mobile_app/core/widgets/semantic_badges.dart' as semantic;
import '../../utils/stock_calculator.dart';

class StockStatusBadge extends StatelessWidget {
  final StockStatusType status;
  final bool compact;
  final bool dense;

  const StockStatusBadge({
    super.key,
    required this.status,
    this.compact = false,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    return semantic.StockStatusBadge(
      state: status.semanticState,
      label: status.label,
      compact: compact,
      dense: dense,
    );
  }
}
