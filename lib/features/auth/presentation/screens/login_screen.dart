import 'package:mobile_app/core/notifications/toast_service.dart';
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
import '../../data/models/auth_result_models.dart';
import '../controllers/auth_controller.dart';
import '../widgets/auth_curved_hero.dart';
import '../widgets/auth_motion_widgets.dart';

class LoginScreen extends ConsumerStatefulWidget {
  final bool initialSignUp;

  const LoginScreen({super.key, this.initialSignUp = false});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();

  late bool _isSignUp = widget.initialSignUp;
  bool _useOtpSignIn = false;
  bool _forgotMode = false;
  bool _forgotOtpSent = false;
  bool _otpRequested = false;
  bool _loadingSignupRules = false;
  PlatformAuthConfig? _signupRules;
  String? _signupOtpEmail;
  bool get _signupPasswordRequired => const {
    'EMAIL_AND_PASSWORD',
    'PASSWORD_ONLY',
  }.contains(_signupRules?.signupMode);
  int _resendSeconds = 0;
  String? _devOtpHint;
  Timer? _resendTimer;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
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

  void _showSnack(String message, {bool error = false}) {
    if (!mounted) return;
    ToastService.show(
      message,
      type: error ? ToastType.error : ToastType.success,
    );
  }

  String? _validateEmail(String? val) {
    final email = (val ?? '').trim();
    if (email.isEmpty) return 'Email is required';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  String? _validateOtp(String? val) {
    if (!RegExp(r'^\d{6}$').hasMatch((val ?? '').trim())) {
      return 'Enter valid 6-digit OTP';
    }
    return null;
  }

  String? _validatePassword(String? val, {required bool required}) {
    final password = val ?? '';
    if (password.isEmpty) {
      return required ? 'Password is required' : null;
    }
    if (password.length < 4) {
      return 'Password must be at least 4 characters';
    }
    return null;
  }

  Future<void> _handleSendSignInOtp() async {
    final email = _emailController.text.trim();
    if (_validateEmail(email) != null) {
      _formKey.currentState?.validate();
      return;
    }
    final result = await ref
        .read(authControllerProvider.notifier)
        .sendOtp(email: email, purpose: OtpPurpose.signIn);
    if (result == null || !mounted) return;
    _startResendCooldown();
    setState(() => _devOtpHint = result.devOtp);
    _showSnack(
      result.devOtp != null
          ? 'Verification OTP sent to $email (dev OTP: ${result.devOtp}).'
          : 'Verification OTP sent to $email.',
    );
  }

  Future<void> _handleSignIn() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final notifier = ref.read(authControllerProvider.notifier);
    final email = _emailController.text.trim();
    final result = _useOtpSignIn
        ? await notifier.signIn(email: email, otp: _otpController.text.trim())
        : await notifier.signIn(
            email: email,
            password: _passwordController.text,
          );
    if (result != null && mounted) {
      _navigateAfterAuth();
    }
  }

  Future<void> _handleSignUp() async {
    if (_loadingSignupRules || ref.read(authControllerProvider).isLoading) {
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final notifier = ref.read(authControllerProvider.notifier);
    final email = _emailController.text.trim();
    var rules = _signupRules;
    if (rules == null) {
      setState(() => _loadingSignupRules = true);
      rules = await notifier.loadPlatformConfig();
      if (!mounted) return;
      setState(() {
        _signupRules = rules;
        _loadingSignupRules = false;
      });
      if (rules == null) {
        _showSnack(
          'Unable to load signup requirements. Try again.',
          error: true,
        );
        return;
      }
      if (_emailController.text.trim() != email ||
          !(_formKey.currentState?.validate() ?? false)) {
        return;
      }
    }
    if (!rules.allowSignup) {
      _showSnack(
        'Merchant signup is unavailable for this platform.',
        error: true,
      );
      return;
    }
    if (_signupPasswordRequired && _passwordController.text.isEmpty) {
      _showSnack('Enter a password to create your account.', error: true);
      return;
    }
    if (rules.requireSignupOtp && _signupOtpEmail != email) {
      await _handleSendSignupOtp(email);
      return;
    }
    final password = _passwordController.text;
    final phone = _phoneController.text.trim();
    final result = await notifier.signUp(
      email: email,
      password: password.isEmpty ? null : password,
      otp: rules.requireSignupOtp ? _otpController.text.trim() : null,
      fullName: _nameController.text.trim(),
      phone: phone.isEmpty ? null : phone,
    );
    if (result == null || !mounted) return;
    if (result.devGeneratedPassword != null &&
        result.devGeneratedPassword!.isNotEmpty) {
      _showSnack(
        'Account created. Temporary password: ${result.devGeneratedPassword}',
      );
    }
    _navigateAfterAuth();
  }

  Future<void> _handleSendSignupOtp(String email) async {
    final result = await ref
        .read(authControllerProvider.notifier)
        .sendOtp(email: email, purpose: OtpPurpose.signUp);
    if (!mounted ||
        !_isSignUp ||
        result == null ||
        _emailController.text.trim() != email) {
      return;
    }
    _otpController.clear();
    setState(() {
      _signupOtpEmail = email;
      _devOtpHint = result.devOtp;
    });
    _startResendCooldown();
    _showSnack('Verification code sent to $email.');
  }

  void _clearSignupChallenge() {
    _resendTimer?.cancel();
    _signupOtpEmail = null;
    _otpRequested = false;
    _resendSeconds = 0;
    _devOtpHint = null;
    _otpController.clear();
  }

  Future<void> _handleForgotSendOtp() async {
    final email = _emailController.text.trim();
    final error = _validateEmail(email);
    if (error != null) {
      _showSnack(error, error: true);
      return;
    }
    final result = await ref
        .read(authControllerProvider.notifier)
        .forgotPassword(email: email);
    if (result == null || !mounted) return;
    setState(() {
      _forgotOtpSent = true;
      _devOtpHint = result.devOtp;
    });
    _showSnack(
      result.devOtp != null
          ? 'Password reset OTP sent to $email (dev OTP: ${result.devOtp}).'
          : 'Password reset OTP sent to $email.',
    );
  }

  Future<void> _handleResetPassword() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final result = await ref
        .read(authControllerProvider.notifier)
        .resetPassword(
          email: _emailController.text.trim(),
          otp: _otpController.text.trim(),
          newPassword: _newPasswordController.text,
        );
    if (result == null || !mounted) return;
    _showSnack(result.message ?? 'Password updated successfully.');
    setState(() {
      _forgotMode = false;
      _forgotOtpSent = false;
      _useOtpSignIn = false;
      _devOtpHint = null;
      _otpController.clear();
      _newPasswordController.clear();
    });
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
                                  child: Text(
                                    phoneNumber,
                                    style: AppTypography.monoBold,
                                  ),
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
                                      ToastService.info(
                                        'Dial $phoneNumber manually.',
                                      );
                                    }
                                  },
                                ),
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  icon: const Icon(
                                    Icons.copy_rounded,
                                    size: 14,
                                  ),
                                  label: const Text('Copy'),
                                  onPressed: () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: phoneNumber),
                                    );
                                    if (!mounted) return;
                                    ToastService.success(
                                      '$phoneNumber copied to clipboard.',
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
      final error = next.error;
      if (error != null && error != previous?.error) ToastService.error(error);
      if (!(previous?.isAuthenticated ?? false) && next.isAuthenticated) {
        _navigateAfterAuth();
      }
    });

    final media = MediaQuery.of(context);
    final compactHero =
        media.viewInsets.bottom > 0 || media.size.height < 680;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            children: [
              // Static curved forest-green hero extending behind status bar
              AuthCurvedHero(compact: compactHero),

              // Overlapping rounded white authentication card + footer
              Transform.translate(
                offset: const Offset(0, -34),
                child: SafeArea(
                  top: false,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                        child: Column(
                          children: [
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                20,
                                20,
                                22,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: AppColors.border,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color.fromRGBO(16, 48, 32, 0.08),
                                    blurRadius: 28,
                                    offset: Offset(0, 12),
                                  ),
                                  BoxShadow(
                                    color: Color.fromRGBO(16, 48, 32, 0.04),
                                    blurRadius: 6,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (!_forgotMode) ...[
                                      AuthModeSwitcher(
                                        isSignUp: _isSignUp,
                                        onSignInTap: () {
                                          if (authState.isLoading ||
                                              _loadingSignupRules) {
                                            return;
                                          }
                                          ref
                                              .read(
                                                authControllerProvider
                                                    .notifier,
                                              )
                                              .clearError();
                                          setState(() {
                                            _clearSignupChallenge();
                                            _isSignUp = false;
                                            _useOtpSignIn = false;
                                            _devOtpHint = null;
                                          });
                                        },
                                        onSignUpTap: () {
                                          if (authState.isLoading ||
                                              _loadingSignupRules) {
                                            return;
                                          }
                                          ref
                                              .read(
                                                authControllerProvider
                                                    .notifier,
                                              )
                                              .clearError();
                                          setState(() {
                                            _clearSignupChallenge();
                                            _isSignUp = true;
                                            _useOtpSignIn = false;
                                            _devOtpHint = null;
                                          });
                                        },
                                      ),
                                      const SizedBox(height: 18),
                                    ],

                                    if (_forgotMode || _isSignUp) ...[
                                      Row(
                                        children: [
                                          Container(
                                            width: 4,
                                            height: 18,
                                            decoration: BoxDecoration(
                                              color: AppColors.accentGold,
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              _forgotMode
                                                  ? 'Reset Password'
                                                  : 'Create Merchant Account',
                                              style: AppTypography.h2.copyWith(
                                                color: AppColors.primaryDark,
                                                fontSize: 19,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                    ],
                                    if (_forgotMode)
                                      Text(
                                        'Enter your email to receive a reset OTP.',
                                        style: AppTypography.bodySmall,
                                      )
                                    else if (!isLiveMode && !_isSignUp)
                                      Text(
                                        _useOtpSignIn
                                            ? 'Demo mode: sign in with email OTP.'
                                            : 'Demo mode: sign in with email and password.',
                                        style: AppTypography.bodySmall,
                                      ),

                                    if (_forgotMode)
                                      ..._buildForgotPasswordSection(authState)
                                    else if (_isSignUp)
                                      ..._buildSignUpSection(authState)
                                    else
                                      ..._buildSignInSection(authState),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.primary,
                              ),
                              icon: const Icon(
                                Icons.support_agent_outlined,
                                size: 17,
                              ),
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
                                  child: const Text(
                                    'Terms',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => context.push('/privacy'),
                                  child: const Text(
                                    'Privacy',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => context.push('/security'),
                                  child: const Text(
                                    'Security',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      context.push('/deletion-policy'),
                                  child: const Text(
                                    'Data Deletion',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emailField({
    String label = 'Email *',
    String hint = 'owner@yourstore.com',
    bool enabled = true,
  }) {
    return AppTextField(
      label: label,
      hint: hint,
      controller: _emailController,
      enabled: enabled,
      keyboardType: TextInputType.emailAddress,
      prefixIcon: const Icon(
        Icons.mail_outline_rounded,
        size: 20,
        color: AppColors.textSecondary,
      ),
      validator: _validateEmail,
    );
  }

  Widget _passwordField({
    required TextEditingController controller,
    String label = 'Password *',
    bool required = true,
    String hint = 'Enter your password',
  }) {
    return AppTextField(
      label: label,
      hint: hint,
      controller: controller,
      isPassword: true,
      prefixIcon: const Icon(
        Icons.lock_outline,
        size: 20,
        color: AppColors.textSecondary,
      ),
      validator: (val) => _validatePassword(val, required: required),
    );
  }

  List<Widget> _buildSignInSection(AuthState authState) {
    return [
      const SizedBox(height: AppSpacing.md),
      _emailField(),
      if (!_useOtpSignIn) ...[
        const SizedBox(height: AppSpacing.md),
        _passwordField(controller: _passwordController),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () {
              ref.read(authControllerProvider.notifier).clearError();
              setState(() {
                _forgotMode = true;
                _forgotOtpSent = false;
                _devOtpHint = null;
                _otpController.clear();
                _newPasswordController.clear();
              });
            },
            child: const Text('Forgot password?'),
          ),
        ),
      ] else ...[
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          label: 'Verification OTP *',
          hint: 'Enter 6-digit code',
          controller: _otpController,
          keyboardType: TextInputType.number,
          isPassword: true,
          prefixIcon: const Icon(
            Icons.lock_outline,
            size: 20,
            color: AppColors.textSecondary,
          ),
          validator: _validateOtp,
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _resendSeconds > 0 ? null : _handleSendSignInOtp,
            child: Text(
              _resendSeconds > 0
                  ? 'Resend OTP in ${_resendSeconds}s'
                  : (_otpRequested ? 'Resend OTP' : 'Send OTP'),
            ),
          ),
        ),
        if (_devOtpHint != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Text(
              'Development OTP: $_devOtpHint',
              style: AppTypography.captionBold.copyWith(
                color: AppColors.primaryDark,
              ),
            ),
          ),
      ],
      const SizedBox(height: AppSpacing.sm),
      AppButton(
        text: 'Sign In to Store',
        isFullWidth: true,
        variant: AppButtonVariant.prominent,
        isLoading: authState.isLoading,
        onPressed: _handleSignIn,
      ),
      const SizedBox(height: AppSpacing.xs),
      TextButton(
        onPressed: () {
          ref.read(authControllerProvider.notifier).clearError();
          setState(() {
            _useOtpSignIn = !_useOtpSignIn;
            _otpRequested = false;
            _devOtpHint = null;
            _otpController.clear();
          });
        },
        child: Text(
          _useOtpSignIn ? 'Use password instead' : 'Sign in with Email OTP',
        ),
      ),
    ];
  }

  List<Widget> _buildSignUpSection(AuthState authState) {
    final passwordRequired = _signupPasswordRequired;
    final signupOtpEmail = _signupOtpEmail;
    return [
      const SizedBox(height: AppSpacing.md),
      AppTextField(
        label: 'Full Name *',
        hint: 'e.g. Rajesh Sharma',
        controller: _nameController,
        prefixIcon: const Icon(
          Icons.person_outline_rounded,
          size: 20,
          color: AppColors.textSecondary,
        ),
        validator: (val) {
          return (val == null || val.trim().isEmpty)
              ? 'Full name is required'
              : null;
        },
      ),
      const SizedBox(height: AppSpacing.md),
      _emailField(
        enabled:
            signupOtpEmail == null &&
            !authState.isLoading &&
            !_loadingSignupRules,
      ),
      const SizedBox(height: AppSpacing.md),
      AppTextField(
        label: 'Phone (Optional)',
        hint: '+91 98765 43210',
        controller: _phoneController,
        keyboardType: TextInputType.phone,
        prefixIcon: const Icon(
          Icons.phone_outlined,
          size: 20,
          color: AppColors.textSecondary,
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      _passwordField(
        controller: _passwordController,
        label: passwordRequired ? 'Password *' : 'Password (Optional)',
        required: passwordRequired,
        hint: passwordRequired
            ? 'Enter your password'
            : 'Leave blank to receive a generated password',
      ),
      if (signupOtpEmail != null) ...[
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          label: 'Signup verification code *',
          hint: 'Enter the 6-digit code from your email',
          controller: _otpController,
          keyboardType: TextInputType.number,
          isPassword: true,
          validator: _validateOtp,
        ),
        Wrap(
          children: [
            TextButton(
              onPressed: authState.isLoading || _resendSeconds > 0
                  ? null
                  : () => _handleSendSignupOtp(signupOtpEmail),
              child: Text(
                _resendSeconds > 0
                    ? 'Resend OTP in ${_resendSeconds}s'
                    : 'Resend OTP',
              ),
            ),
            TextButton(
              onPressed: authState.isLoading
                  ? null
                  : () => setState(_clearSignupChallenge),
              child: const Text('Change email'),
            ),
          ],
        ),
        if (_devOtpHint != null)
          Text(
            'Development OTP: $_devOtpHint',
            style: AppTypography.captionBold,
          ),
      ],
      const SizedBox(height: AppSpacing.sm),
      AppButton(
        text: 'Create Account & Continue',
        isFullWidth: true,
        variant: AppButtonVariant.prominent,
        isLoading: authState.isLoading || _loadingSignupRules,
        onPressed: _handleSignUp,
      ),
    ];
  }

  List<Widget> _buildForgotPasswordSection(AuthState authState) {
    return [
      const SizedBox(height: AppSpacing.md),
      _emailField(),
      if (!_forgotOtpSent) ...[
        const SizedBox(height: AppSpacing.md),
        AppButton(
          text: 'Send Reset OTP',
          isFullWidth: true,
          variant: AppButtonVariant.prominent,
          isLoading: authState.isLoading,
          onPressed: _handleForgotSendOtp,
        ),
      ] else ...[
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          label: 'Reset OTP *',
          hint: 'Enter 6-digit code',
          controller: _otpController,
          keyboardType: TextInputType.number,
          isPassword: true,
          prefixIcon: const Icon(
            Icons.lock_outline,
            size: 20,
            color: AppColors.textSecondary,
          ),
          validator: _validateOtp,
        ),
        const SizedBox(height: AppSpacing.md),
        _passwordField(
          controller: _newPasswordController,
          label: 'New Password *',
          hint: 'Minimum 4 characters',
        ),
        const SizedBox(height: AppSpacing.sm),
        AppButton(
          text: 'Reset Password',
          isFullWidth: true,
          variant: AppButtonVariant.prominent,
          isLoading: authState.isLoading,
          onPressed: _handleResetPassword,
        ),
      ],
      const SizedBox(height: AppSpacing.xs),
      TextButton(
        onPressed: () {
          ref.read(authControllerProvider.notifier).clearError();
          setState(() {
            _forgotMode = false;
            _forgotOtpSent = false;
            _devOtpHint = null;
            _otpController.clear();
            _newPasswordController.clear();
          });
        },
        child: const Text('Back to Sign In'),
      ),
    ];
  }
}
