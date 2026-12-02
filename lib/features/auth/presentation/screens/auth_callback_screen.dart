import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../controllers/auth_controller.dart';

/// Handles `inventq://auth/callback?token_id=...` redirects returned by the
/// external browser after DAuth verification completes.
class AuthCallbackScreen extends ConsumerStatefulWidget {
  final String? tokenId;
  final String? accessToken;
  final String? refreshToken;
  final String? sessionId;
  final String? error;

  const AuthCallbackScreen({
    super.key,
    this.tokenId,
    this.accessToken,
    this.refreshToken,
    this.sessionId,
    this.error,
  });

  @override
  ConsumerState<AuthCallbackScreen> createState() => _AuthCallbackScreenState();
}

class _AuthCallbackScreenState extends ConsumerState<AuthCallbackScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _processCallback());
  }

  Future<void> _processCallback() async {
    final notifier = ref.read(authControllerProvider.notifier);
    final success = await notifier.handleDeepLinkCallback(
      tokenId: widget.tokenId,
      accessToken: widget.accessToken,
      refreshToken: widget.refreshToken,
      sessionId: widget.sessionId,
      errorMessage: widget.error,
    );
    if (!mounted) return;

    if (!success) {
      context.go('/login');
      return;
    }

    final shops = ref.read(authControllerProvider).availableShops;
    if (shops.isEmpty) {
      context.go('/create-shop');
    } else if (shops.length > 1) {
      context.go('/shop-select');
    } else {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppLoadingIndicator(),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Completing merchant verification...',
                style: AppTypography.h4,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Syncing your stores and workspace permissions',
                style: AppTypography.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
