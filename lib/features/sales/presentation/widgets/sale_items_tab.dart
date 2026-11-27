import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/sale_record_model.dart';

class SaleItemsTab extends StatelessWidget {
  final SaleRecordModel sale;

  const SaleItemsTab({super.key, required this.sale});

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: sale.items.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, idx) {
        final item = sale.items[idx];
        return AppCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'SKU: ${item.barcode} · HSN: ${item.hsnCode}',
                          style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  if (item.status != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        item.status!,
                        style: AppTypography.caption.copyWith(fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.error),
                      ),
                    ),
                  ],
                ],
              ),

              // Variant / Batch / Serial Tags
              if (item.variantName != null || item.batchName != null || item.serialNumbers.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (item.variantName != null)
                      _chip(Icons.layers_outlined, item.variantName!, AppColors.primary),
                    if (item.batchName != null)
                      _chip(Icons.inventory_2_outlined, 'Batch: ${item.batchName}', AppColors.info),
                    if (item.serialNumbers.isNotEmpty)
                      _chip(Icons.qr_code, 'SN: ${item.serialNumbers.join(", ")}', AppColors.bluePrimary),
                  ],
                ),
              ],

              const Divider(height: 16),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '${item.quantity.toStringAsFixed(item.quantity % 1 == 0 ? 0 : 2)} ${item.unit} × ₹${item.unitPrice.toStringAsFixed(2)}',
                      style: AppTypography.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '₹${item.finalInclusive.toStringAsFixed(2)}',
                    style: AppTypography.monoBold.copyWith(fontSize: 15),
                  ),
                ],
              ),
              if (item.discountAmount > 0) ...[
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text('Discount applied', style: AppTypography.caption.copyWith(color: AppColors.success)),
                    ),
                    Text('−₹${item.discountAmount.toStringAsFixed(2)}', style: AppTypography.caption.copyWith(color: AppColors.success, fontWeight: FontWeight.bold)),
                  ],
                ),
              ],
              if (item.returnedQuantity > 0) ...[
                const SizedBox(height: 2),
                Text(
                  '${item.returnedQuantity.toStringAsFixed(0)} ${item.unit} already returned',
                  style: AppTypography.caption.copyWith(color: AppColors.error, fontWeight: FontWeight.bold),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _chip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(4),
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
              style: AppTypography.caption.copyWith(fontSize: 9, fontWeight: FontWeight.bold, color: color),
            ),
          ),
        ],
      ),
    );
  }
}
