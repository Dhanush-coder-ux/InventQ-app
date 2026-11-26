import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/dashboard_models.dart';

class CategorySalesChartCard extends StatelessWidget {
  final List<CategorySalesItem> categories;

  const CategorySalesChartCard({
    super.key,
    required this.categories,
  });

  Color _getCategoryColor(int index) {
    const palette = [
      AppColors.primary, // Forest Green
      AppColors.accentTeal, // Teal
      Color(0xFF6366F1), // Indigo
      AppColors.accentGold, // Gold
      Color(0xFFEC4899), // Pink
      Color(0xFF8B5CF6), // Purple
    ];
    return palette[index % palette.length];
  }

  @override
  Widget build(BuildContext context) {
    if (categories.isEmpty) {
      return const SizedBox.shrink();
    }

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Category-wise Sales',
                  style: AppTypography.h4,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  'By Contribution',
                  style: AppTypography.caption.copyWith(color: AppColors.textTertiary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Horizontal stacked multi-color bar
          ClipRRect(
            borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
            child: SizedBox(
              height: 10,
              child: Row(
                children: categories.asMap().entries.map((entry) {
                  final i = entry.key;
                  final item = entry.value;
                  final color = _getCategoryColor(i);
                  return Flexible(
                    flex: (item.percentage * 10).round().clamp(1, 1000),
                    child: Container(
                      color: color,
                      margin: const EdgeInsets.symmetric(horizontal: 0.5),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Detailed List of Categories
          Column(
            children: categories.asMap().entries.map((entry) {
              final i = entry.key;
              final item = entry.value;
              final color = _getCategoryColor(i);

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.categoryName,
                            style: AppTypography.captionBold.copyWith(
                              color: AppColors.textPrimary,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            '${item.itemsSold} items sold',
                            style: AppTypography.caption.copyWith(
                              fontSize: 10,
                              color: AppColors.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          CurrencyFormatter.format(item.amount),
                          style: AppTypography.monoBold.copyWith(fontSize: 12),
                        ),
                        Text(
                          '${item.percentage.toStringAsFixed(1)}%',
                          style: AppTypography.captionBold.copyWith(
                            color: color,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
