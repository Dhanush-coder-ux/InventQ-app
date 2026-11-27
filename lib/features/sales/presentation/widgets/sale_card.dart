import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../data/models/sale_record_model.dart';

class SaleCard extends StatelessWidget {
  final SaleRecordModel sale;
  final VoidCallback onTap;

  const SaleCard({super.key, required this.sale, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final customerName = sale.customer?.name ?? 'Walk-in Customer';
    final primaryPayment = sale.primaryPaymentMode;
    final totalUnits = sale.totalUnits;
    final isOnline = sale.origin == 'ONLINE';
    final isReturn = sale.origin == 'OFFLINE_SALES_RETURN' || sale.status == 'Refunded';

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row: Order ID, Origin pill, and Time
          Row(
            children: [
              Flexible(
                child: Text(
                  sale.uiId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.monoBold.copyWith(fontSize: 13, color: AppColors.primary),
                ),
              ),
              const SizedBox(width: 8),
              _originPill(isOnline: isOnline, isReturn: isReturn),
              const SizedBox(width: 8),
              const Spacer(),
              Text(
                '${sale.date.day}/${sale.date.month} ${sale.date.hour}:${sale.date.minute.toString().padLeft(2, '0')}',
                style: AppTypography.caption.copyWith(color: AppColors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Customer and Amount Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customerName,
                      style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${sale.items.length} items · ${totalUnits.toStringAsFixed(0)} units',
                      style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '₹${sale.calculationInfos.payable.toStringAsFixed(2)}',
                    style: AppTypography.monoBold.copyWith(fontSize: 16),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          primaryPayment,
                          style: AppTypography.caption.copyWith(fontSize: 9, fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (sale.billingType == 'INVOICE') ...[
                        const SizedBox(width: 4),
                        const AppBadge(label: 'GST', type: AppBadgeType.neutral, showDot: false),
                      ],
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _originPill({required bool isOnline, required bool isReturn}) {
    Color bg = AppColors.info.withValues(alpha: 0.1);
    Color text = AppColors.info;
    String label = 'In-Store';

    if (isReturn) {
      bg = AppColors.error.withValues(alpha: 0.1);
      text = AppColors.error;
      label = 'Return';
    } else if (isOnline) {
      bg = AppColors.bluePrimary.withValues(alpha: 0.1);
      text = AppColors.bluePrimary;
      label = 'Online';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: AppTypography.caption.copyWith(fontSize: 9, fontWeight: FontWeight.bold, color: text),
      ),
    );
  }
}
