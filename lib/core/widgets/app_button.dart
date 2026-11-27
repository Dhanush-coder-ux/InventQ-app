import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/app_spacing.dart';

enum AppButtonVariant { primary, secondary, outline, ghost, prominent }

typedef ButtonVariant = AppButtonVariant;

class AppButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final Widget? icon;
  final bool isLoading;
  final bool isFullWidth;
  final double height;

  const AppButton({
    super.key,
    required this.text,
    this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.isLoading = false,
    this.isFullWidth = false,
    this.height = 46.0,
  });

  @override
  Widget build(BuildContext context) {
    Widget content;

    if (isLoading) {
      content = SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2.2,
          valueColor: AlwaysStoppedAnimation<Color>(
            variant == AppButtonVariant.outline || variant == AppButtonVariant.ghost
                ? AppColors.primary
                : Colors.white,
          ),
        ),
      );
    } else {
      content = Row(
        mainAxisSize: isFullWidth ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            icon!,
            const SizedBox(width: AppSpacing.sm),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.button.copyWith(
                color: _getTextColor(),
              ),
            ),
          ),
        ],
      );
    }

    final buttonStyle = _getDecoration();

    Widget button = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isLoading ? null : onPressed,
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          constraints: BoxConstraints(minHeight: height),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: buttonStyle,
          child: Center(
            heightFactor: 1.0,
            widthFactor: isFullWidth ? null : 1.0,
            child: content,
          ),
        ),
      ),
    );

    if (isFullWidth) {
      return SizedBox(width: double.infinity, child: button);
    }

    return button;
  }

  Color _getTextColor() {
    if (onPressed == null) return AppColors.textMuted;
    switch (variant) {
      case AppButtonVariant.primary:
      case AppButtonVariant.prominent:
        return Colors.white;
      case AppButtonVariant.secondary:
        return AppColors.primaryDark;
      case AppButtonVariant.outline:
      case AppButtonVariant.ghost:
        return AppColors.primary;
    }
  }

  BoxDecoration _getDecoration() {
    final bool isDisabled = onPressed == null;

    if (isDisabled) {
      return BoxDecoration(
        color: AppColors.borderLight,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.border),
      );
    }

    switch (variant) {
      case AppButtonVariant.primary:
        return BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(AppRadii.md),
          boxShadow: const [
            BoxShadow(
              color: Color.fromRGBO(40, 96, 56, 0.25),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        );

      case AppButtonVariant.prominent:
        return BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppColors.primary, AppColors.primaryDark],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(AppRadii.md),
          boxShadow: const [
            BoxShadow(
              color: Color.fromRGBO(40, 96, 56, 0.35),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        );

      case AppButtonVariant.secondary:
        return BoxDecoration(
          color: AppColors.primaryLight,
          borderRadius: BorderRadius.circular(AppRadii.md),
        );

      case AppButtonVariant.outline:
        return BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: AppColors.border, width: 1.2),
        );

      case AppButtonVariant.ghost:
        return BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadii.md),
        );
    }
  }
}
