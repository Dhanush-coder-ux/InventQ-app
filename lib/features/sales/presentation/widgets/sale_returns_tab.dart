import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/sale_record_model.dart';

class SaleReturnsTab extends StatelessWidget {
  final SaleRecordModel sale;

  const SaleReturnsTab({super.key, required this.sale});

  @override
  Widget build(BuildContext context) {
    if (sale.returns.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.assignment_return_outlined, size: 48, color: AppColors.textMuted),
              const SizedBox(height: 12),
              Text('No Returns Processed', style: AppTypography.h3, textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Text(
                'No items from this order have been returned or exchanged.',
                style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: sale.returns.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, idx) {
        final ret = sale.returns[idx];
        final isExchange = ret.mode == 'exchange';

        return AppCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      ret.returnUiId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.monoBold.copyWith(fontSize: 13, color: AppColors.primary),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isExchange ? AppColors.info.withValues(alpha: 0.1) : AppColors.error.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      isExchange ? 'Exchange' : 'Refund',
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isExchange ? AppColors.info : AppColors.error,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Settlement: ₹${ret.amount.toStringAsFixed(2)} via ${ret.paymentMode}',
                style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold),
              ),
              Text('Reason: ${ret.reason}', style: AppTypography.caption),
              const Divider(height: 16),
              Text('Returned Items:', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              ...ret.returnedItemNames.map((name) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 1.5),
                  child: Row(
                    children: [
                      const Icon(Icons.circle, size: 5, color: AppColors.textSecondary),
                      const SizedBox(width: 6),
                      Expanded(child: Text(name, style: AppTypography.caption)),
                    ],
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}
