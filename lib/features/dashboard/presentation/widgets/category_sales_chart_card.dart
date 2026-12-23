import 'package:flutter/material.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/dashboard_models.dart';

class CategorySalesChartCard extends StatelessWidget {
  final List<CategorySalesItem> categories;

  const CategorySalesChartCard({super.key, required this.categories});

  static const Color _borderColor = Color(0xFFE5EAF0);
  static const Color _titleColor = Color(0xFF27364B);
  static const Color _mutedColor = Color(0xFF74839A);
  static const Color _barTrack = Color(0xFFEAF2E8);
  static const Color _barFill = Color(0xFF88B878);

  @override
  Widget build(BuildContext context) {
    final top = categories.take(5).toList();
    final maxRevenue = top.isNotEmpty
        ? top.map((c) => c.amount).reduce((a, b) => a > b ? a : b)
        : 1.0;

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _borderColor)),
            ),
            child: Text(
              'Sales by Category',
              style: AppTypography.h4.copyWith(
                color: _titleColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (top.isEmpty)
            SizedBox(
              height: 140,
              width: double.infinity,
              child: Center(
                child: Text(
                  'No category data for this period',
                  style: AppTypography.caption.copyWith(
                    color: _mutedColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: top.map((item) {
                  final fraction = maxRevenue > 0
                      ? (item.amount / maxRevenue).clamp(0.02, 1.0)
                      : 0.02;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                item.categoryName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.caption.copyWith(
                                  color: _titleColor,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              CurrencyFormatter.format(item.amount),
                              style: AppTypography.caption.copyWith(
                                color: _titleColor,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: fraction,
                            minHeight: 8,
                            backgroundColor: _barTrack,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              _barFill,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}
