import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/pricing_calculator.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/cart_item_model.dart';
import 'line_discount_dialog.dart';

class PosCartItemCard extends StatelessWidget {
  final CartItemModel item;
  final void Function(double newQty) onQtyChanged;
  final void Function(DiscountMode mode, double value) onDiscountChanged;
  final void Function(String unitName, double factor)? onUnitChanged;
  final VoidCallback? onToggleSellAtMrp;
  final VoidCallback? onToggleProductDiscount;
  final VoidCallback? onEditSelection;
  final VoidCallback onRemove;

  const PosCartItemCard({
    super.key,
    required this.item,
    required this.onQtyChanged,
    required this.onDiscountChanged,
    this.onUnitChanged,
    this.onToggleSellAtMrp,
    this.onToggleProductDiscount,
    this.onEditSelection,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final hasDiscount =
        item.productDiscountAmount > 0 || item.lineDiscountAmount > 0;
    final baseUnit = item.baseUnit ?? item.unit;
    final unitFactors = <String, double>{baseUnit: 1};
    if (!item.isSerialTracked) {
      for (final unit in item.subUnits) {
        if (unit.name.trim().isNotEmpty &&
            unit.factor.isFinite &&
            unit.factor > 0) {
          unitFactors.putIfAbsent(unit.name, () => unit.factor);
        }
      }
    }
    unitFactors.putIfAbsent(item.unit, () => item.unitFactor);

    return Dismissible(
      key: Key(item.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onRemove(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(
          Icons.delete_outline,
          color: AppColors.error,
          size: 24,
        ),
      ),
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Title, SKU & Trash button
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: AppTypography.bodyMedium.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          'SKU: ${item.code}',
                          '₹${item.price.toStringAsFixed(2)}/${item.unit}',
                          if (item.isStockTracked && item.maxStock != null)
                            'Stock: ${item.maxStock! % 1 == 0 ? item.maxStock!.toStringAsFixed(0) : item.maxStock!.toStringAsFixed(2)}',
                        ].join(' · '),
                        style: AppTypography.caption.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (item.mrp != null && item.mrp! > item.price)
                            Text(
                              'MRP: ₹${item.mrp!.toStringAsFixed(2)}',
                              style: AppTypography.caption.copyWith(
                                fontSize: 10,
                                color: AppColors.textMuted,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          if (item.gstRate > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF4F46E5,
                                ).withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'GST ${item.gstRate % 1 == 0 ? item.gstRate.toStringAsFixed(0) : item.gstRate.toStringAsFixed(1)}%',
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF4F46E5),
                                ),
                              ),
                            ),
                          if (item.hasProductDiscount)
                            InkWell(
                              onTap: onToggleProductDiscount,
                              borderRadius: BorderRadius.circular(4),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      (!item.sellAtMrp &&
                                          item.productDiscountEnabled)
                                      ? AppColors.success.withValues(
                                          alpha: 0.14,
                                        )
                                      : AppColors.background,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color:
                                        (!item.sellAtMrp &&
                                            item.productDiscountEnabled)
                                        ? AppColors.success.withValues(
                                            alpha: 0.6,
                                          )
                                        : AppColors.border,
                                  ),
                                ),
                                child: Text(
                                  (!item.sellAtMrp &&
                                          item.productDiscountEnabled)
                                      ? 'Discount ON (−₹${item.productDiscountAmount.toStringAsFixed(2)})'
                                      : 'Discount OFF',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color:
                                        (!item.sellAtMrp &&
                                            item.productDiscountEnabled)
                                        ? AppColors.success
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          if (item.hasMrpOption && onToggleSellAtMrp != null)
                            InkWell(
                              onTap: onToggleSellAtMrp,
                              borderRadius: BorderRadius.circular(4),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: item.sellAtMrp
                                      ? AppColors.info.withValues(alpha: 0.14)
                                      : AppColors.background,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: item.sellAtMrp
                                        ? AppColors.info.withValues(alpha: 0.6)
                                        : AppColors.border,
                                  ),
                                ),
                                child: Text(
                                  item.sellAtMrp
                                      ? 'MRP Active (Switch to Sell)'
                                      : 'Sell at MRP (₹${item.mrp!.toStringAsFixed(2)})',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: item.sellAtMrp
                                        ? AppColors.info
                                        : AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 180),
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Unit',
                            isDense: true,
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: item.unit,
                              isDense: true,
                              isExpanded: true,
                              items: [
                                for (final name in unitFactors.keys)
                                  DropdownMenuItem(
                                    value: name,
                                    child: Text(name),
                                  ),
                              ],
                              onChanged:
                                  item.isSerialTracked || onUnitChanged == null
                                  ? null
                                  : (name) {
                                      if (name != null && name != item.unit) {
                                        onUnitChanged!(
                                          name,
                                          unitFactors[name]!,
                                        );
                                      }
                                    },
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: AppColors.textMuted,
                  ),
                  onPressed: onRemove,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),

            // Metadata Chips (Variant, Batch, Expiry, Serials)
            if (item.variantName != null ||
                item.batchNumber != null ||
                item.expiryDate != null ||
                item.serialNumbers.isNotEmpty ||
                onEditSelection != null) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (item.variantName != null)
                    AttributeBadge.variant(label: item.variantName!),
                  if (item.batchNumber != null)
                    AttributeBadge.batch(label: 'Batch: ${item.batchNumber}'),
                  if (item.expiryDate != null)
                    StatusBadge(
                      label:
                          'Exp: ${DateFormat('dd MMM yy').format(item.expiryDate!)}',
                      style: item.expiryDate!.isBefore(DateTime.now())
                          ? PurchaseStatusColors.cancelled
                          : StockStatusColors.lowStock,
                      compact: true,
                      showDot: false,
                    ),
                  if (item.serialNumbers.isNotEmpty)
                    AttributeBadge.serialTracked(
                      label:
                          'SN (${item.serialNumbers.length}): ${item.serialNumbers.join(", ")}',
                    ),
                  if (onEditSelection != null)
                    InkWell(
                      onTap: onEditSelection,
                      borderRadius: BorderRadius.circular(4),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: Text(
                          'Edit Selection',
                          style: AppTypography.caption.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],

            const Divider(height: 16),

            // Bottom Row: Quantity adjuster, Line Discount Trigger, and Price
            LayoutBuilder(
              builder: (context, constraints) {
                final stepper = Container(
                  height: 34,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                    color: AppColors.background,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: () => onQtyChanged(item.qty - 1),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Icon(
                            Icons.remove,
                            size: 14,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      _InlineQtyField(
                        qty: item.qty,
                        maxStock: item.maxStock,
                        readOnly: item.isSerialTracked,
                        onTapReadOnly: onEditSelection,
                        onSubmitted: onQtyChanged,
                      ),
                      InkWell(
                        onTap: () {
                          if (item.isSerialTracked) {
                            onEditSelection?.call();
                            return;
                          }
                          if (item.maxStock == null ||
                              item.qty < item.maxStock!) {
                            onQtyChanged(item.qty + 1);
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Icon(
                            Icons.add,
                            size: 14,
                            color:
                                (item.isSerialTracked &&
                                        onEditSelection == null) ||
                                    (item.maxStock != null &&
                                        item.qty >= item.maxStock!)
                                ? AppColors.textMuted
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                );

                final discountBtn = InkWell(
                  onTap: () {
                    showDialog(
                      context: context,
                      builder: (ctx) => LineDiscountDialog(
                        itemName: item.name,
                        currentPrice: item.price,
                        currentQty: item.qty,
                        initialMode: item.lineDiscountMode,
                        initialValue: item.lineDiscountValue,
                        onApply: onDiscountChanged,
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: item.lineDiscountAmount > 0
                          ? AppColors.success.withValues(alpha: 0.1)
                          : AppColors.background,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: item.lineDiscountAmount > 0
                            ? AppColors.success.withValues(alpha: 0.5)
                            : AppColors.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.local_offer_outlined,
                          size: 12,
                          color: item.lineDiscountAmount > 0
                              ? AppColors.success
                              : AppColors.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          item.lineDiscountAmount > 0
                              ? '−₹${item.lineDiscountAmount.toStringAsFixed(0)}'
                              : 'Discount',
                          style: AppTypography.caption.copyWith(
                            fontWeight: FontWeight.bold,
                            color: item.lineDiscountAmount > 0
                                ? AppColors.success
                                : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );

                final priceCol = Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (hasDiscount)
                      Text(
                        '₹${item.baseTotal.toStringAsFixed(2)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption.copyWith(
                          decoration: TextDecoration.lineThrough,
                          color: AppColors.textMuted,
                          fontSize: 10,
                        ),
                      ),
                    Text(
                      '₹${item.lineNetTotal.toStringAsFixed(2)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.monoBold.copyWith(
                        fontSize: 15,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                );

                if (constraints.maxWidth < 280) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [stepper, discountBtn],
                      ),
                      const SizedBox(height: 6),
                      Align(alignment: Alignment.centerRight, child: priceCol),
                    ],
                  );
                }

                return Row(
                  children: [
                    stepper,
                    const SizedBox(width: AppSpacing.sm),
                    discountBtn,
                    const SizedBox(width: 6),
                    Expanded(child: priceCol),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineQtyField extends StatefulWidget {
  final double qty;
  final double? maxStock;
  final bool readOnly;
  final VoidCallback? onTapReadOnly;
  final ValueChanged<double> onSubmitted;

  const _InlineQtyField({
    required this.qty,
    required this.maxStock,
    required this.readOnly,
    required this.onTapReadOnly,
    required this.onSubmitted,
  });

  @override
  State<_InlineQtyField> createState() => _InlineQtyFieldState();
}

class _InlineQtyFieldState extends State<_InlineQtyField> {
  late final TextEditingController _ctrl;
  late final FocusNode _focusNode;

  static String _fmt(double v) =>
      v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: _fmt(widget.qty));
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant _InlineQtyField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus && oldWidget.qty != widget.qty) {
      _ctrl.text = _fmt(widget.qty);
    }
  }

  void _handleFocusChange() {
    if (_focusNode.hasFocus) {
      _ctrl.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _ctrl.text.length,
      );
    } else {
      _commit();
    }
  }

  void _commit() {
    if (widget.readOnly) return;
    final parsed = double.tryParse(_ctrl.text.trim());
    if (parsed == null || parsed <= 0) {
      _ctrl.text = _fmt(widget.qty);
      return;
    }
    final clamped = widget.maxStock != null
        ? parsed.clamp(0.0, widget.maxStock!)
        : parsed;
    final nextText = _fmt(clamped);
    if (_ctrl.text != nextText) {
      _ctrl.text = nextText;
    }
    if (clamped != widget.qty) {
      widget.onSubmitted(clamped);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 52,
      child: TextField(
        controller: _ctrl,
        focusNode: _focusNode,
        readOnly: widget.readOnly,
        onTap: widget.readOnly ? widget.onTapReadOnly : null,
        textAlign: TextAlign.center,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _commit(),
        style: AppTypography.monoBold.copyWith(fontSize: 13),
        decoration: const InputDecoration(
          isDense: true,
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        ),
      ),
    );
  }
}
