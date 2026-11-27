import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/pricing_calculator.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/cart_item_model.dart';
import 'line_discount_dialog.dart';

class PosCartItemCard extends StatelessWidget {
  final CartItemModel item;
  final void Function(double newQty) onQtyChanged;
  final void Function(DiscountMode mode, double value) onDiscountChanged;
  final void Function(String unitName, double factor)? onUnitChanged;
  final VoidCallback? onEditSelection;
  final VoidCallback onRemove;

  const PosCartItemCard({
    super.key,
    required this.item,
    required this.onQtyChanged,
    required this.onDiscountChanged,
    this.onUnitChanged,
    this.onEditSelection,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final hasDiscount = item.productDiscountAmount > 0 || item.lineDiscountAmount > 0;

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
        child: const Icon(Icons.delete_outline, color: AppColors.error, size: 24),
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
                        style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'SKU: ${item.code} · ${item.unit}',
                        style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 18, color: AppColors.textMuted),
                  onPressed: onRemove,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),

            // Metadata Chips (Variant, Batch, Expiry, Serials, Sub-unit)
            if (item.variantName != null ||
                item.batchNumber != null ||
                item.expiryDate != null ||
                item.serialNumbers.isNotEmpty ||
                (item.subUnits.isNotEmpty && !item.isSerialTracked)) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (item.variantName != null)
                    _tagChip(
                      icon: Icons.layers_outlined,
                      label: item.variantName!,
                      color: AppColors.primary,
                    ),
                  if (item.batchNumber != null)
                    _tagChip(
                      icon: Icons.inventory_2_outlined,
                      label: 'Batch: ${item.batchNumber}',
                      color: AppColors.info,
                    ),
                  if (item.expiryDate != null)
                    _tagChip(
                      icon: Icons.event_outlined,
                      label: 'Exp: ${DateFormat('dd MMM yy').format(item.expiryDate!)}',
                      color: item.expiryDate!.isBefore(DateTime.now())
                          ? AppColors.error
                          : AppColors.warning,
                    ),
                  if (item.serialNumbers.isNotEmpty)
                    _tagChip(
                      icon: Icons.qr_code,
                      label: 'SN (${item.serialNumbers.length}): ${item.serialNumbers.join(", ")}',
                      color: AppColors.primary,
                    ),
                  if (item.subUnits.isNotEmpty && !item.isSerialTracked && onUnitChanged != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: item.unit,
                          isDense: true,
                          style: AppTypography.caption.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                          items: [
                            DropdownMenuItem(
                              value: item.baseUnit ?? item.unit,
                              child: Text(item.baseUnit ?? item.unit),
                            ),
                            ...item.subUnits.map(
                              (su) => DropdownMenuItem(
                                value: su.name,
                                child: Text('${su.name} (${su.factor}x)'),
                              ),
                            ),
                          ],
                          onChanged: (val) {
                            if (val == null || val == item.unit) return;
                            final baseName = item.baseUnit ?? item.unit;
                            if (val == baseName) {
                              onUnitChanged!(val, 1.0);
                            } else {
                              final su = item.subUnits.where((u) => u.name == val).firstOrNull;
                              if (su != null) {
                                onUnitChanged!(su.name, su.factor);
                              }
                            }
                          },
                        ),
                      ),
                    ),
                  if (onEditSelection != null)
                    InkWell(
                      onTap: onEditSelection,
                      borderRadius: BorderRadius.circular(4),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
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
                          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          child: Icon(Icons.remove, size: 14, color: AppColors.textSecondary),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          item.qty.toStringAsFixed(item.qty % 1 == 0 ? 0 : 2),
                          style: AppTypography.monoBold.copyWith(fontSize: 13),
                        ),
                      ),
                      InkWell(
                        onTap: () {
                          if (item.isSerialTracked) {
                            onEditSelection?.call();
                            return;
                          }
                          if (item.maxStock == null || item.qty < item.maxStock!) {
                            onQtyChanged(item.qty + 1);
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          child: Icon(
                            Icons.add,
                            size: 14,
                            color: (item.isSerialTracked && onEditSelection == null) ||
                                    (item.maxStock != null && item.qty >= item.maxStock!)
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
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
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
                          color: item.lineDiscountAmount > 0 ? AppColors.success : AppColors.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          item.lineDiscountAmount > 0
                              ? '−₹${item.lineDiscountAmount.toStringAsFixed(0)}'
                              : 'Discount',
                          style: AppTypography.caption.copyWith(
                            fontWeight: FontWeight.bold,
                            color: item.lineDiscountAmount > 0 ? AppColors.success : AppColors.textSecondary,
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

  Widget _tagChip({required IconData icon, required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
