import 'user_model.dart';

/// Ticket returned by `/auth/login-url` or `/auth/signup-url` for Option B
/// browser OAuth + ShopiQ `/auth/poll-status` flow.
class BrowserAuthTicket {
  final String authUrl;
  final String tempId;
  final int expiresInSeconds;
  final bool isSignUp;

  const BrowserAuthTicket({
    required this.authUrl,
    required this.tempId,
    this.expiresInSeconds = 300,
    this.isSignUp = false,
  });
}

enum BrowserAuthPollStatus { pending, authenticated, expired }

class BrowserAuthPollResult {
  final BrowserAuthPollStatus status;
  final UserModel? user;
  final String? message;

  const BrowserAuthPollResult({
    required this.status,
    this.user,
    this.message,
  });
}
