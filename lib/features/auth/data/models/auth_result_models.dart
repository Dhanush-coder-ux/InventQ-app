import 'user_model.dart';

/// New backend OTP purposes (`OtpSendRequest.purpose`).
enum OtpPurpose {
  signUp('SIGNUP'),
  signIn('SIGNIN'),
  forgotPassword('FORGOT_PASSWORD');

  final String wireValue;
  const OtpPurpose(this.wireValue);
}

/// Dynamic authentication rules returned by
/// `GET /auth/platforms/{platform}/config`.
class PlatformAuthConfig {
  final String platform;
  final bool allowSignup;
  final bool allowSignin;
  final bool requireSignupOtp;
  final bool autoCreateOnSignin;
  final String signupMode;
  final String signinMode;

  const PlatformAuthConfig({
    required this.platform,
    this.allowSignup = true,
    this.allowSignin = true,
    this.requireSignupOtp = false,
    this.autoCreateOnSignin = false,
    this.signupMode = 'EMAIL_ONLY',
    this.signinMode = 'EMAIL_AND_PASSWORD',
  });

  factory PlatformAuthConfig.fromJson(Map<String, dynamic> json) {
    return PlatformAuthConfig(
      platform: json['platform']?.toString() ?? 'inventq',
      allowSignup: json['allow_signup'] as bool? ?? true,
      allowSignin: json['allow_signin'] as bool? ?? true,
      requireSignupOtp: json['require_signup_otp'] as bool? ?? true,
      autoCreateOnSignin: json['auto_create_on_signin'] as bool? ?? false,
      signupMode: json['signup_mode']?.toString() ?? 'EMAIL_ONLY',
      signinMode: json['signin_mode']?.toString() ?? 'EMAIL_AND_PASSWORD',
    );
  }
}

/// Result of an auth flow request. Carries development-only hints
/// (`dev_otp`, `dev_generated_password`) returned by the new backend when
/// `APP_ENV=development`.
class AuthActionResult {
  final UserModel? user;
  final String? devOtp;
  final String? devGeneratedPassword;
  final String? message;

  const AuthActionResult({
    this.user,
    this.devOtp,
    this.devGeneratedPassword,
    this.message,
  });
}
