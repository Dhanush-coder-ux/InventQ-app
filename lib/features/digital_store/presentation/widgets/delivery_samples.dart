import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';

/// Exact Dart port of React `DeliverySamples.tsx`.
class DeliverySamples extends StatelessWidget {
  final double base;
  final double step;
  final double fee;
  final double extra;
  final double radius;

  const DeliverySamples({
    super.key,
    required this.base,
    required this.step,
    required this.fee,
    required this.extra,
    required this.radius,
  });

  static String _formatDistance(double km) {
    final rounded = double.parse(km.toStringAsFixed(6));
    if (rounded > 0 && rounded < 1) {
      return '${(rounded * 1000).round()} m';
    }
    final clean = rounded == rounded.roundToDouble()
        ? rounded.toInt().toString()
        : rounded.toString();
    return '$clean km';
  }

  @override
  Widget build(BuildContext context) {
    final showUnitWarning =
        radius > 200 || base > 100 || (base > radius && radius > 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [0, 1, 2].map((n) {
            final km = double.parse((base + n * step).toStringAsFixed(6));
            final outside = radius > 0 && km > radius;
            final label = outside
                ? '${_formatDistance(km)} · Outside radius'
                : '${_formatDistance(km)} · ₹${(fee + n * extra).toStringAsFixed(2)}';
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: outside ? AppColors.warningBg : const Color(0xFFECFDF5),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: outside
                      ? AppColors.warning.withValues(alpha: 0.4)
                      : const Color(0xFFD1FAE5),
                ),
              ),
              child: Text(
                label,
                style: AppTypography.caption.copyWith(
                  color: outside
                      ? const Color(0xFF92400E)
                      : const Color(0xFF064E3B),
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 6),
        Text(
          'Straight-line distance from the shop pin. Enter 0.5 km for 500 m.',
          style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
        ),
        if (showUnitWarning) ...[
          const SizedBox(height: 4),
          Text(
            'Check the units before saving. The base distance is $base km and the delivery radius is $radius km.',
            style: AppTypography.caption.copyWith(
              color: const Color(0xFF92400E),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}
