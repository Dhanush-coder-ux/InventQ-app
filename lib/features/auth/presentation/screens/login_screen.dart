import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../controllers/auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  final bool initialSignUp;

  const LoginScreen({super.key, this.initialSignUp = false});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController(text: '+91 98765 43210');
  final _emailController = TextEditingController();
  final _otpController = TextEditingController(text: '123456');

  late bool _isSignUp = widget.initialSignUp;
  bool _otpRequested = false;
  int _resendSeconds = 0;
  Timer? _resendTimer;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  void _navigateAfterAuth() {
    if (!mounted) return;
    final shops = ref.read(authControllerProvider).availableShops;
    if (shops.isEmpty) {
      context.go('/create-shop');
    } else if (shops.length > 1) {
      context.go('/shop-select');
    } else {
      context.go('/');
    }
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(() {
      _otpRequested = true;
      _resendSeconds = 30;
    });
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds--);
      }
    });
  }

  Future<void> _handleRequestOtp() async {
    final phone = _phoneController.text.trim();
    final ok = await ref
        .read(authControllerProvider.notifier)
        .requestOtp(phone, isSignUp: _isSignUp);
    if (!ok || !mounted) return;
    _startResendCooldown();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Verification OTP sent to $phone (demo code: 123456).'),
        backgroundColor: AppColors.success,
      ),
    );
  }

  Future<void> _handleMockSubmit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final notifier = ref.read(authControllerProvider.notifier);
    final phone = _phoneController.text.trim();
    final otp = _otpController.text.trim();

    final success = _isSignUp
        ? await notifier.signUp(
            name: _nameController.text.trim(),
            phone: phone,
            email: _emailController.text.trim(),
            otp: otp,
          )
        : await notifier.login(phone, otp);

    if (success) {
      _navigateAfterAuth();
    }
  }

  Future<void> _handleBrowserAuth() async {
    await ref
        .read(authControllerProvider.notifier)
        .startBrowserAuth(isSignUp: _isSignUp);
  }

  Future<void> _openSupportSheet() {
    const sections = [
      (
        title: 'Technical Support',
        desc: 'Billing, counter checkout, live sync & account assistance',
        numbers: ['+91 8248692839', '+91 8825773207'],
      ),
      (
        title: 'Sales & Onboarding',
        desc: 'New store setup, catalog import & retail demos',
        numbers: ['+91 9344972468'],
      ),
    ];

    return AppBottomSheet.show(
      context: context,
      title: 'Merchant Support Helpline',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: sections
              .map(
                (s) => Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.title, style: AppTypography.h4),
                        const SizedBox(height: 2),
                        Text(s.desc, style: AppTypography.caption),
                        const SizedBox(height: AppSpacing.sm),
                        ...s.numbers.map(
                          (phoneNumber) => Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.phone_in_talk_outlined,
                                  size: 16,
                                  color: AppColors.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(phoneNumber, style: AppTypography.monoBold),
                                ),
                                IconButton(
                                  tooltip: 'Call $phoneNumber',
                                  icon: const Icon(
                                    Icons.call_rounded,
                                    size: 18,
                                    color: AppColors.primary,
                                  ),
                                  onPressed: () async {
                                    final clean = phoneNumber.replaceAll(
                                      RegExp(r'[^\d+]'),
                                      '',
                                    );
                                    final uri = Uri(scheme: 'tel', path: clean);
                                    final ok = await launchUrl(uri);
                                    if (!ok && mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text('Dial $phoneNumber manually.'),
                                        ),
                                      );
                                    }
                                  },
                                ),
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  icon: const Icon(Icons.copy_rounded, size: 14),
                                  label: const Text('Copy'),
                                  onPressed: () async {
                                    await Clipboard.setData(ClipboardData(text: phoneNumber));
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('$phoneNumber copied to clipboard.')),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final dataMode = ref.watch(appDataModeProvider);
    final isLiveMode = dataMode == DataSourceMode.live;

    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (isLiveMode &&
          !(previous?.isAuthenticated ?? false) &&
          next.isAuthenticated) {
        _navigateAfterAuth();
      }
    });

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(AppRadii.container),
                        boxShadow: const [
                          BoxShadow(
                            color: Color.fromRGBO(40, 96, 56, 0.25),
                            blurRadius: 16,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.storefront_rounded,
                        color: Colors.white,
                        size: 34,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text('inventQ', style: AppTypography.h1),
                    Text('Hyperlocal Retail ERP & Billing', style: AppTypography.bodySmall),
                    const SizedBox(height: AppSpacing.lg),

                    AppCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Mode Toggle: Sign In | Create Account
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceMuted,
                              borderRadius: BorderRadius.circular(AppRadii.md),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              children: [
                                _modeTab('Sign In', !_isSignUp, () {
                                  ref.read(authControllerProvider.notifier).clearError();
                                  setState(() => _isSignUp = false);
                                }),
                                _modeTab('Create Account', _isSignUp, () {
                                  ref.read(authControllerProvider.notifier).clearError();
                                  setState(() => _isSignUp = true);
                                }),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),

                          Text(
                            _isSignUp ? 'Create Merchant Account' : 'Merchant Sign In',
                            style: AppTypography.h3,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            isLiveMode
                                ? (_isSignUp
                                    ? 'Register securely via inventQ Browser Verification.'
                                    : 'Sign in securely through inventQ Browser OAuth & OTP.')
                                : (_isSignUp
                                    ? 'Register your store profile with mobile OTP verification.'
                                    : 'Enter your registered phone number and 6-digit OTP.'),
                            style: AppTypography.bodySmall,
                          ),

                          if (authState.error != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.errorBg,
                                borderRadius: BorderRadius.circular(AppRadii.md),
                                border: Border.all(
                                  color: AppColors.error.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.error_outline_rounded,
                                      size: 16, color: AppColors.error),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      authState.error!,
                                      style: AppTypography.captionBold.copyWith(
                                        color: AppColors.error,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          if (isLiveMode)
                            ..._buildLiveBrowserAuthSection(authState)
                          else
                            ..._buildMockOtpSection(authState),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextButton.icon(
                      icon: const Icon(Icons.support_agent_outlined, size: 17),
                      label: const Text('Need help? Support Contacts'),
                      onPressed: _openSupportSheet,
                    ),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 4,
                      runSpacing: 0,
                      children: [
                        TextButton(
                          onPressed: () => context.push('/terms'),
                          child: const Text('Terms', style: TextStyle(fontSize: 12)),
                        ),
                        TextButton(
                          onPressed: () => context.push('/privacy'),
                          child: const Text('Privacy', style: TextStyle(fontSize: 12)),
                        ),
                        TextButton(
                          onPressed: () => context.push('/security'),
                          child: const Text('Security', style: TextStyle(fontSize: 12)),
                        ),
                        TextButton(
                          onPressed: () => context.push('/deletion-policy'),
                          child: const Text(
                            'Data Deletion',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Protected by 256-bit Retail Encryption',
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildLiveBrowserAuthSection(AuthState authState) {
    final ticket = authState.browserTicket;
    if (authState.isPollingBrowserAuth && ticket != null) {
      return [
        const SizedBox(height: AppSpacing.lg),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.primaryLighter,
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(color: AppColors.primaryLight),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Waiting for browser verification...',
                      style: AppTypography.bodyMedium.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                ],
              ),
              if (authState.browserStatusMessage != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  authState.browserStatusMessage!,
                  style: AppTypography.caption,
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: AppButton(
                      text: 'Reopen Browser',
                      variant: AppButtonVariant.outline,
                      height: 38,
                      icon: const Icon(Icons.open_in_new_rounded, size: 15),
                      onPressed: () => ref
                          .read(authControllerProvider.notifier)
                          .reopenBrowserAuthUrl(),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    flex: 2,
                    child: AppButton(
                      text: 'Copy Link',
                      variant: AppButtonVariant.ghost,
                      height: 38,
                      icon: const Icon(Icons.copy_rounded, size: 15, color: AppColors.primary),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: ticket.authUrl));
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Verification link copied.')),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: AppButton(
                text: 'Check Status Now',
                variant: AppButtonVariant.secondary,
                onPressed: () => ref
                    .read(authControllerProvider.notifier)
                    .pollBrowserAuthOnce(),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            TextButton(
              onPressed: () =>
                  ref.read(authControllerProvider.notifier).cancelBrowserAuth(),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ];
    }

    return [
      const SizedBox(height: AppSpacing.lg),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            const Icon(Icons.verified_user_outlined, size: 20, color: AppColors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'You will be securely redirected to Debugger Auth in your browser to verify email or mobile.',
                style: AppTypography.caption,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
      AppButton(
        text: _isSignUp ? 'Create Account via Browser' : 'Sign In via Browser',
        isFullWidth: true,
        variant: AppButtonVariant.prominent,
        icon: const Icon(Icons.open_in_browser_rounded, size: 18, color: Colors.white),
        isLoading: authState.isLoading,
        onPressed: _handleBrowserAuth,
      ),
    ];
  }

  List<Widget> _buildMockOtpSection(AuthState authState) {
    return [
      if (_isSignUp) ...[
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          label: 'Full Name *',
          hint: 'e.g. Rajesh Sharma',
          controller: _nameController,
          prefixIcon: const Icon(Icons.person_outline_rounded,
              size: 20, color: AppColors.textSecondary),
          validator: (val) {
            if (!_isSignUp) return null;
            return (val == null || val.trim().isEmpty)
                ? 'Full name is required'
                : null;
          },
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          label: 'Business Email (Optional)',
          hint: 'owner@yourstore.com',
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          prefixIcon: const Icon(Icons.mail_outline_rounded,
              size: 20, color: AppColors.textSecondary),
        ),
      ],

      const SizedBox(height: AppSpacing.md),
      AppTextField(
        label: 'Mobile Number *',
        hint: '+91 98765 43210',
        controller: _phoneController,
        keyboardType: TextInputType.phone,
        prefixIcon: const Icon(Icons.phone_outlined,
            size: 20, color: AppColors.textSecondary),
        validator: (val) {
          final digits = (val ?? '').replaceAll(RegExp(r'\D'), '');
          if (digits.length < 10) return 'Enter a valid 10-digit mobile number';
          return null;
        },
      ),
      const SizedBox(height: AppSpacing.md),
      AppTextField(
        label: 'Verification OTP / PIN *',
        hint: 'Enter 6-digit code',
        controller: _otpController,
        keyboardType: TextInputType.number,
        isPassword: true,
        prefixIcon: const Icon(Icons.lock_outline,
            size: 20, color: AppColors.textSecondary),
        validator: (val) {
          if (!RegExp(r'^\d{6}$').hasMatch((val ?? '').trim())) {
            return 'Enter valid 6-digit OTP';
          }
          return null;
        },
      ),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: _resendSeconds > 0 ? null : _handleRequestOtp,
          child: Text(
            _resendSeconds > 0
                ? 'Resend OTP in ${_resendSeconds}s'
                : (_otpRequested ? 'Resend OTP' : 'Send OTP'),
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      AppButton(
        text: _isSignUp ? 'Create Account & Continue' : 'Sign In to Store',
        isFullWidth: true,
        variant: AppButtonVariant.prominent,
        isLoading: authState.isLoading,
        onPressed: _handleMockSubmit,
      ),
    ];
  }

  Widget _modeTab(String label, bool active, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            boxShadow: active ? AppShadows.subtle : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.buttonSmall.copyWith(
              color: active ? AppColors.primaryDark : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
