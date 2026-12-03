import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/models/settings_model.dart';
import '../../data/providers/settings_providers.dart';

/// Top warning banner matching `SubscriptionAlertBanner.tsx` in React.
class SubscriptionAlertBanner extends ConsumerWidget {
  final String currentPath;

  const SubscriptionAlertBanner({
    super.key,
    this.currentPath = '/',
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (currentPath == '/pricing' || currentPath == '/settings/subscription') {
      return const SizedBox.shrink();
    }

    final sub = ref.watch(subscriptionStateProvider).valueOrNull;
    if (sub == null) return const SizedBox.shrink();

    if (sub.status != SubscriptionStatus.expired &&
        sub.status != SubscriptionStatus.pastDue &&
        sub.status != SubscriptionStatus.pending) {
      return const SizedBox.shrink();
    }

    final isExpired = sub.status == SubscriptionStatus.expired;
    final isPending = sub.status == SubscriptionStatus.pending;
    final bgColor = isExpired
        ? AppColors.errorBg
        : (isPending ? AppColors.infoBg : AppColors.warningBg);
    final fgColor = isExpired
        ? AppColors.error
        : (isPending ? AppColors.info : AppColors.warning);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(
          bottom: BorderSide(color: fgColor.withValues(alpha: 0.35)),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isExpired
                ? Icons.lock_clock_outlined
                : (isPending
                      ? Icons.hourglass_top_rounded
                      : Icons.warning_amber_rounded),
            size: 18,
            color: fgColor,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              isExpired
                  ? 'Plan Expired — POS billing, product creation, employee invites, and digital store listings are paused.'
                  : (isPending
                        ? 'Payment Pending — Complete Razorpay checkout to activate your selected subscription.'
                        : 'Payment Past Due — Renew soon to prevent workspace lock.'),
              style: AppTypography.captionBold.copyWith(color: fgColor),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: fgColor,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => context.push('/settings/subscription'),
            child: Text(
              isExpired ? 'Renew Now' : (isPending ? 'Complete Payment' : 'Pay Now'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-workspace lock overlay matching `SubscriptionExpiredLockScreen.tsx`.
/// Billing (`/settings/subscription`, `/pricing`), shop switching (`/shop-select`,
/// `/create-shop`), and account recovery (`/login`) remain accessible.
class SubscriptionExpiredLockScreen extends ConsumerWidget {
  final String planName;

  const SubscriptionExpiredLockScreen({
    super.key,
    required this.planName,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      color: AppColors.background,
      alignment: Alignment.center,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: AppCard(
            borderColor: AppColors.error.withValues(alpha: 0.35),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: const BoxDecoration(
                    color: AppColors.errorBg,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.lock_outline_rounded,
                    size: 30,
                    color: AppColors.error,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Your Workspace is Locked',
                  style: AppTypography.h2,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  'Your $planName subscription has expired. Renew your plan to resume store operations.',
                  style: AppTypography.bodySmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.md),
                const _LockedStatusTile(
                  icon: Icons.point_of_sale_rounded,
                  label: 'POS & Billing',
                  status: 'Locked',
                ),
                const SizedBox(height: 6),
                const _LockedStatusTile(
                  icon: Icons.inventory_2_outlined,
                  label: 'Stock & Catalogue',
                  status: 'Locked',
                ),
                const SizedBox(height: 6),
                const _LockedStatusTile(
                  icon: Icons.storefront_outlined,
                  label: 'Digital Store',
                  status: 'Offline',
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'All store records, customer ledgers, and GST invoices remain safely preserved.',
                  style: AppTypography.caption,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  text: 'View Plans & Renew',
                  isFullWidth: true,
                  icon: const Icon(
                    Icons.workspace_premium_outlined,
                    size: 18,
                    color: Colors.white,
                  ),
                  onPressed: () => context.push('/settings/subscription'),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        text: 'Switch Store',
                        variant: AppButtonVariant.outline,
                        onPressed: () => context.go('/shop-select'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: AppButton(
                        text: 'Sign Out',
                        variant: AppButtonVariant.ghost,
                        onPressed: () async {
                          await ref
                              .read(authControllerProvider.notifier)
                              .logout();
                          if (context.mounted) context.go('/login');
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LockedStatusTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String status;

  const _LockedStatusTile({
    required this.icon,
    required this.label,
    required this.status,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: AppColors.textSecondary),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: AppTypography.bodyMedium)),
          Text(
            status,
            style: AppTypography.captionBold.copyWith(color: AppColors.error),
          ),
        ],
      ),
    );
  }
}
