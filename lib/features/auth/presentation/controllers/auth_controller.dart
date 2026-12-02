import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/providers/shop_scope_provider.dart';
import '../../../../core/utils/browser_launcher.dart';
import '../../data/models/browser_auth_models.dart';
import '../../data/models/shop_model.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/auth_repository.dart';

class AuthState {
  final UserModel? user;
  final ShopModel? currentShop;
  final List<ShopModel> availableShops;
  final bool isLoading;
  final bool hasInitialized;
  final String? error;
  final BrowserAuthTicket? browserTicket;
  final bool isPollingBrowserAuth;
  final String? browserStatusMessage;
  final bool sessionExpiredPrompt;

  const AuthState({
    this.user,
    this.currentShop,
    this.availableShops = const [],
    this.isLoading = false,
    this.hasInitialized = false,
    this.error,
    this.browserTicket,
    this.isPollingBrowserAuth = false,
    this.browserStatusMessage,
    this.sessionExpiredPrompt = false,
  });

  bool get isAuthenticated => user != null;

  AuthState copyWith({
    UserModel? user,
    bool clearUser = false,
    ShopModel? currentShop,
    bool clearShop = false,
    List<ShopModel>? availableShops,
    bool? isLoading,
    bool? hasInitialized,
    String? error,
    bool clearError = false,
    BrowserAuthTicket? browserTicket,
    bool clearBrowserTicket = false,
    bool? isPollingBrowserAuth,
    String? browserStatusMessage,
    bool clearBrowserStatusMessage = false,
    bool? sessionExpiredPrompt,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      currentShop: clearShop ? null : (currentShop ?? this.currentShop),
      availableShops: availableShops ?? this.availableShops,
      isLoading: isLoading ?? this.isLoading,
      hasInitialized: hasInitialized ?? this.hasInitialized,
      error: clearError ? null : (error ?? this.error),
      browserTicket:
          clearBrowserTicket ? null : (browserTicket ?? this.browserTicket),
      isPollingBrowserAuth: isPollingBrowserAuth ?? this.isPollingBrowserAuth,
      browserStatusMessage: clearBrowserStatusMessage
          ? null
          : (browserStatusMessage ?? this.browserStatusMessage),
      sessionExpiredPrompt: sessionExpiredPrompt ?? this.sessionExpiredPrompt,
    );
  }
}

class AuthController extends StateNotifier<AuthState> {
  final IAuthRepository _repository;
  final IBrowserLauncher? _browserLauncher;
  final VoidCallback? _onShopScopeChanged;
  final Duration _pollInterval;

  Timer? _pollTimer;
  DateTime? _pollExpiresAt;
  StreamSubscription<void>? _expiredSub;
  bool _isPollingRequestInFlight = false;

  AuthController(
    this._repository, {
    IBrowserLauncher? browserLauncher,
    VoidCallback? onShopScopeChanged,
    Stream<void>? sessionExpiredStream,
    Duration pollInterval = const Duration(seconds: 2),
  })  : _browserLauncher = browserLauncher,
        _onShopScopeChanged = onShopScopeChanged,
        _pollInterval = pollInterval,
        super(const AuthState()) {
    _expiredSub = sessionExpiredStream?.listen((_) {
      forceSessionExpired();
    });
    initialize();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _expiredSub?.cancel();
    super.dispose();
  }

  String _cleanError(Object e) {
    return e
        .toString()
        .replaceFirst('Invalid argument(s): ', '')
        .replaceFirst('Bad state: ', '')
        .replaceFirst(RegExp(r'^ApiException\([^)]+\):\s*'), '');
  }

  Future<void> initialize() async {
    if (!mounted) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final user = await _repository.getCurrentUser();
      if (!mounted) return;
      if (user == null) {
        state = state.copyWith(
          clearUser: true,
          clearShop: true,
          availableShops: const [],
          isLoading: false,
          hasInitialized: true,
        );
        return;
      }

      final shops = await _repository.getUserShops();
      if (!mounted) return;
      final savedShopId = await _repository.getSavedShopId();
      if (!mounted) return;

      ShopModel? activeShop;
      final desiredId = state.currentShop?.id ?? savedShopId;
      if (desiredId != null && shops.any((s) => s.id == desiredId)) {
        activeShop = shops.firstWhere((s) => s.id == desiredId);
      } else if (shops.isNotEmpty) {
        activeShop = shops.first;
      }

      if (activeShop != null && savedShopId != activeShop.id) {
        await _repository.selectShop(activeShop);
        if (!mounted) return;
      } else if (activeShop == null) {
        await _repository.clearSelectedShop();
        if (!mounted) return;
      }

      state = state.copyWith(
        user: user,
        availableShops: shops,
        currentShop: activeShop,
        clearShop: activeShop == null,
        isLoading: false,
        hasInitialized: true,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        hasInitialized: true,
        error: _cleanError(e),
      );
    }
  }

  Future<void> switchShop(ShopModel shop) async {
    await _repository.selectShop(shop);
    if (!mounted) return;
    state = state.copyWith(currentShop: shop, clearError: true);
    _onShopScopeChanged?.call();
  }

  Future<void> refreshShops() async {
    if (!state.isAuthenticated) return;
    try {
      final shops = await _repository.getUserShops();
      if (!mounted) return;
      final currentId = state.currentShop?.id;
      final updatedCurrent = currentId != null &&
              shops.any((s) => s.id == currentId)
          ? shops.firstWhere((s) => s.id == currentId)
          : (shops.isNotEmpty ? shops.first : null);
      if (updatedCurrent == null) {
        await _repository.clearSelectedShop();
      } else if (updatedCurrent.id != currentId) {
        await _repository.selectShop(updatedCurrent);
        _onShopScopeChanged?.call();
      }
      state = state.copyWith(
        availableShops: shops,
        currentShop: updatedCurrent,
        clearShop: updatedCurrent == null,
        clearError: true,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(error: _cleanError(e));
    }
  }

  /// Refreshes the in-memory active shop metadata after saving profile/GST edits.
  void updateCurrentShopInMemory(ShopModel updated) {
    final updatedList = state.availableShops
        .map((s) => s.id == updated.id ? updated : s)
        .toList();
    if (!updatedList.any((s) => s.id == updated.id)) {
      updatedList.add(updated);
    }
    state = state.copyWith(
      currentShop: state.currentShop?.id == updated.id
          ? updated
          : state.currentShop,
      availableShops: updatedList,
      clearError: true,
    );
  }

  /// Removes a deleted shop from auth state and clears active shop selection.
  Future<void> handleShopDeleted(String deletedShopId) async {
    final remaining = state.availableShops
        .where((s) => s.id != deletedShopId)
        .toList();
    final isCurrent = state.currentShop?.id == deletedShopId;
    if (!isCurrent) {
      state = state.copyWith(availableShops: remaining);
      return;
    }
    await _repository.clearSelectedShop();
    if (!mounted) return;
    state = state.copyWith(
      availableShops: remaining,
      clearShop: true,
      clearError: true,
    );
    _onShopScopeChanged?.call();
  }

  void clearError() {
    if (state.error != null) {
      state = state.copyWith(clearError: true);
    }
  }

  // ── Option B: Browser DAuth OAuth + ShopiQ Polling ─────────────────────────

  Future<bool> startBrowserAuth({bool isSignUp = false}) async {
    _stopPolling();
    state = state.copyWith(
      isLoading: true,
      clearError: true,
      clearBrowserTicket: true,
      clearBrowserStatusMessage: true,
      isPollingBrowserAuth: false,
    );

    try {
      final ticket = await _repository.startBrowserAuth(isSignUp: isSignUp);
      if (!mounted) return false;
      _pollExpiresAt =
          DateTime.now().add(Duration(seconds: ticket.expiresInSeconds));

      bool launched = true;
      if (_browserLauncher != null) {
        launched = await _browserLauncher.launchExternalUrl(Uri.parse(ticket.authUrl));
        if (!mounted) return false;
      }

      state = state.copyWith(
        isLoading: false,
        browserTicket: ticket,
        isPollingBrowserAuth: true,
        browserStatusMessage: launched
            ? 'Complete verification in your browser. Returning automatically once signed in.'
            : 'Open the verification link below in your browser to finish signing in.',
      );

      _pollTimer = Timer.periodic(_pollInterval, (_) {
        pollBrowserAuthOnce();
      });
      return true;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        isPollingBrowserAuth: false,
        error: _cleanError(e),
      );
      return false;
    }
  }

  Future<bool> reopenBrowserAuthUrl() async {
    final ticket = state.browserTicket;
    if (ticket == null || _browserLauncher == null) return false;
    return _browserLauncher.launchExternalUrl(Uri.parse(ticket.authUrl));
  }

  Future<bool> pollBrowserAuthOnce() async {
    final ticket = state.browserTicket;
    if (ticket == null || _isPollingRequestInFlight) return false;

    if (_pollExpiresAt != null && DateTime.now().isAfter(_pollExpiresAt!)) {
      _stopPolling();
      state = state.copyWith(
        clearBrowserTicket: true,
        isPollingBrowserAuth: false,
        error: 'Verification timed out. Please launch browser sign-in again.',
      );
      return false;
    }

    _isPollingRequestInFlight = true;
    try {
      final result = await _repository.pollBrowserAuthStatus(ticket.tempId);
      if (!mounted) return false;
      if (result.status == BrowserAuthPollStatus.authenticated) {
        _stopPolling();
        await initialize();
        if (!mounted) return false;
        state = state.copyWith(
          clearBrowserTicket: true,
          isPollingBrowserAuth: false,
          clearBrowserStatusMessage: true,
        );
        _onShopScopeChanged?.call();
        return state.isAuthenticated;
      }

      if (result.status == BrowserAuthPollStatus.expired) {
        _stopPolling();
        state = state.copyWith(
          clearBrowserTicket: true,
          isPollingBrowserAuth: false,
          error: result.message ??
              'Authentication session expired. Please try again.',
        );
        return false;
      }

      return false;
    } catch (e) {
      // Surface non-transient errors if polling itself cannot continue; keep retrying
      // silently unless the ticket has expired.
      if (!mounted) return false;
      state = state.copyWith(
        browserStatusMessage: 'Waiting for browser verification... (${_cleanError(e)})',
      );
      return false;
    } finally {
      _isPollingRequestInFlight = false;
    }
  }

  void cancelBrowserAuth() {
    _stopPolling();
    state = state.copyWith(
      clearBrowserTicket: true,
      isPollingBrowserAuth: false,
      clearBrowserStatusMessage: true,
    );
  }

  Future<bool> handleDeepLinkCallback({
    String? tokenId,
    String? accessToken,
    String? refreshToken,
    String? sessionId,
    String? errorMessage,
  }) async {
    _stopPolling();
    if (errorMessage != null && errorMessage.trim().isNotEmpty) {
      state = state.copyWith(
        isLoading: false,
        clearBrowserTicket: true,
        isPollingBrowserAuth: false,
        error: errorMessage.trim(),
      );
      return false;
    }

    final hasTokenId = tokenId != null && tokenId.trim().isNotEmpty;
    final hasAccessToken = accessToken != null && accessToken.trim().isNotEmpty;
    if (!hasTokenId && !hasAccessToken) {
      return state.isAuthenticated;
    }

    state = state.copyWith(
      isLoading: true,
      clearError: true,
      sessionExpiredPrompt: false,
    );
    try {
      if (hasAccessToken) {
        await _repository.completeDirectTokens(
          accessToken: accessToken.trim(),
          refreshToken: refreshToken?.trim(),
          sessionId: sessionId?.trim(),
        );
      } else {
        await _repository.completeBrowserCallback(tokenId: (tokenId ?? '').trim());
      }
      if (!mounted) return false;
      await initialize();
      if (!mounted) return false;
      state = state.copyWith(
        clearBrowserTicket: true,
        isPollingBrowserAuth: false,
        clearBrowserStatusMessage: true,
        sessionExpiredPrompt: false,
      );
      _onShopScopeChanged?.call();
      return state.isAuthenticated;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(
        isLoading: false,
        clearBrowserTicket: true,
        isPollingBrowserAuth: false,
        error: _cleanError(e),
      );
      return false;
    }
  }

  // ── Demo / Mock OTP Flows ──────────────────────────────────────────────────

  Future<bool> requestOtp(String identifier, {bool isSignUp = false}) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _repository.requestOtp(identifier, isSignUp: isSignUp);
      if (!mounted) return true;
      state = state.copyWith(isLoading: false);
      return true;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(isLoading: false, error: _cleanError(e));
      return false;
    }
  }

  Future<bool> login(String phone, String otp) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _repository.signInWithPhone(phone, otp);
      if (!mounted) return false;
      await initialize();
      return mounted && state.isAuthenticated;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(isLoading: false, error: _cleanError(e));
      return false;
    }
  }

  Future<bool> signUp({
    required String name,
    required String phone,
    String? email,
    required String otp,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _repository.signUpWithOtp(
        name: name,
        phone: phone,
        email: email,
        otp: otp,
      );
      if (!mounted) return false;
      await initialize();
      return mounted && state.isAuthenticated;
    } catch (e) {
      if (!mounted) return false;
      state = state.copyWith(isLoading: false, error: _cleanError(e));
      return false;
    }
  }

  Future<ShopModel?> createShop(ShopModel shop) async {
    if (state.isLoading) return null;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final created = await _repository.createShop(shop);
      if (!mounted) return created;
      await _repository.selectShop(created);
      if (!mounted) return created;
      final shops = await _repository.getUserShops();
      if (!mounted) return created;
      final matched = shops.any((s) => s.id == created.id)
          ? shops.firstWhere((s) => s.id == created.id)
          : created;
      final mergedShops =
          shops.any((s) => s.id == matched.id) ? shops : [...shops, matched];
      state = state.copyWith(
        availableShops: mergedShops,
        currentShop: matched,
        isLoading: false,
      );
      _onShopScopeChanged?.call();
      return matched;
    } catch (e) {
      if (!mounted) return null;
      state = state.copyWith(isLoading: false, error: _cleanError(e));
      return null;
    }
  }

  Future<void> logout() async {
    _stopPolling();
    await _repository.signOut();
    if (!mounted) return;
    state = const AuthState(hasInitialized: true, sessionExpiredPrompt: false);
    _onShopScopeChanged?.call();
  }

  void forceSessionExpired() {
    _stopPolling();
    if (state.isAuthenticated) {
      state = state.copyWith(
        sessionExpiredPrompt: true,
        error: 'Your session expired. Please sign in again.',
      );
      return;
    }
    state = const AuthState(
      hasInitialized: true,
      sessionExpiredPrompt: true,
      error: 'Your session expired. Please sign in again.',
    );
    _onShopScopeChanged?.call();
  }

  Future<void> restartExpiredSession() async {
    await logout();
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _pollExpiresAt = null;
  }
}

final authControllerProvider = StateNotifierProvider<AuthController, AuthState>((ref) {
  final repo = ref.watch(authRepositoryProvider);
  final launcher = ref.watch(browserLauncherProvider);
  final expiredStream = ref.watch(sessionExpiredStreamProvider);
  return AuthController(
    repo,
    browserLauncher: launcher,
    sessionExpiredStream: expiredStream,
    onShopScopeChanged: () {
      ref.read(shopScopeEpochProvider.notifier).state++;
      ref.read(shopInvalidatorCallbackProvider)();
    },
  );
});

final activeShopIdProvider = Provider<String?>((ref) {
  return ref.watch(authControllerProvider.select((s) => s.currentShop?.id));
});
