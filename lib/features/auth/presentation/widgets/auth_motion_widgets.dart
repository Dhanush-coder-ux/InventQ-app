import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';

/// Static segmented tab bar between Sign In and Create Account.
class AuthModeSwitcher extends StatelessWidget {
  final bool isSignUp;
  final VoidCallback onSignInTap;
  final VoidCallback onSignUpTap;

  const AuthModeSwitcher({
    super.key,
    required this.isSignUp,
    required this.onSignInTap,
    required this.onSignUpTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          _tab('Sign In', !isSignUp, onSignInTap),
          _tab('Create Account', isSignUp, onSignUpTap),
        ],
      ),
    );
  }

  Widget _tab(String label, bool active, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? AppColors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            border: active
                ? Border.all(
                    color: AppColors.primaryLight.withValues(alpha: 0.7),
                  )
                : null,
            boxShadow: active ? AppShadows.subtle : null,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.buttonSmall.copyWith(
              color: active ? AppColors.primaryDark : AppColors.textSecondary,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
