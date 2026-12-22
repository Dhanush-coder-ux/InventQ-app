import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/pricing_calculator.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';

class LineDiscountDialog extends StatefulWidget {
  final String itemName;
  final double currentPrice;
  final double currentQty;
  final DiscountMode initialMode;
  final double initialValue;
  final void Function(DiscountMode mode, double value) onApply;

  const LineDiscountDialog({
    super.key,
    required this.itemName,
    required this.currentPrice,
    required this.currentQty,
    this.initialMode = DiscountMode.fixedAmount,
    this.initialValue = 0.0,
    required this.onApply,
  });

  @override
  State<LineDiscountDialog> createState() => _LineDiscountDialogState();
}

class _LineDiscountDialogState extends State<LineDiscountDialog> {
  late DiscountMode _mode;
  late TextEditingController _valController;

  static String _formatInitial(double v) {
    if (v <= 0) return '';
    return v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
  }

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _valController = TextEditingController(text: _formatInitial(widget.initialValue));
  }

  @override
  void dispose() {
    _valController.dispose();
    super.dispose();
  }

  double get lineTotal => widget.currentPrice * widget.currentQty;

  double get calculatedDiscount {
    final val = double.tryParse(_valController.text.trim()) ?? 0.0;
    if (_mode == DiscountMode.percentage) {
      return (lineTotal * (val / 100.0) * 100).roundToDouble() / 100.0;
    }
    return val.clamp(0.0, lineTotal);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Line Discount',
                    style: AppTypography.h3,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20, color: AppColors.textSecondary),
                  onPressed: () => Navigator.pop(context),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              widget.itemName,
              style: AppTypography.bodySmall.copyWith(color: AppColors.textSecondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: AppSpacing.md),

            // Mode Toggle
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _mode = DiscountMode.fixedAmount),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: _mode == DiscountMode.fixedAmount
                            ? AppColors.primary.withValues(alpha: 0.1)
                            : AppColors.background,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _mode == DiscountMode.fixedAmount
                              ? AppColors.primary
                              : AppColors.border,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Amount (₹)',
                        style: AppTypography.bodySmall.copyWith(
                          fontWeight: FontWeight.bold,
                          color: _mode == DiscountMode.fixedAmount
                              ? AppColors.primary
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _mode = DiscountMode.percentage),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: _mode == DiscountMode.percentage
                            ? AppColors.primary.withValues(alpha: 0.1)
                            : AppColors.background,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _mode == DiscountMode.percentage
                              ? AppColors.primary
                              : AppColors.border,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Percentage (%)',
                        style: AppTypography.bodySmall.copyWith(
                          fontWeight: FontWeight.bold,
                          color: _mode == DiscountMode.percentage
                              ? AppColors.primary
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            AppTextField(
              controller: _valController,
              label: _mode == DiscountMode.percentage ? 'Discount Percentage (%)' : 'Discount Amount (₹)',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: AppSpacing.sm),

            // Impact preview
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Effective Discount:', style: AppTypography.caption),
                  Text(
                    '−₹${calculatedDiscount.toStringAsFixed(2)}',
                    style: AppTypography.monoBold.copyWith(color: AppColors.success),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            Row(
              children: [
                if (widget.initialValue > 0) ...[
                  Expanded(
                    child: AppButton(
                      text: 'Remove',
                      variant: AppButtonVariant.outline,
                      onPressed: () {
                        widget.onApply(DiscountMode.fixedAmount, 0.0);
                        Navigator.pop(context);
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Expanded(
                  child: AppButton(
                    text: 'Apply Discount',
                    variant: AppButtonVariant.primary,
                    onPressed: () {
                      final raw = double.tryParse(_valController.text.trim()) ?? 0.0;
                      if (raw < 0) return;
                      final val = _mode == DiscountMode.percentage
                          ? raw.clamp(0.0, 100.0)
                          : raw.clamp(0.0, lineTotal);
                      widget.onApply(_mode, val);
                      Navigator.pop(context);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
