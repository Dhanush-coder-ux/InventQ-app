import 'dart:async';
import 'dart:ui' show VoidCallback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/providers/shop_scope_provider.dart';
import '../../data/models/auth_result_models.dart';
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
  final bool sessionExpiredPrompt;

  const AuthState({
    this.user,
    this.currentShop,
    this.availableShops = const [],
    this.isLoading = false,
    this.hasInitialized = false,
    this.error,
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
    bool? sessionExpiredPrompt,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      currentShop: clearShop ? null : (currentShop ?? this.currentShop),
      availableShops: availableShops ?? this.availableShops,
      isLoading: isLoading ?? this.isLoading,
      hasInitialized: hasInitialized ?? this.hasInitialized,
      error: clearError ? null : (error ?? this.error),
      sessionExpiredPrompt: sessionExpiredPrompt ?? this.sessionExpiredPrompt,
    );
  }
}

class AuthController extends StateNotifier<AuthState> {
  final IAuthRepository _repository;
  final VoidCallback? _onShopScopeChanged;

  StreamSubscription<void>? _expiredSub;

  AuthController(
    this._repository, {
    VoidCallback? onShopScopeChanged,
    Stream<void>? sessionExpiredStream,
  }) : _onShopScopeChanged = onShopScopeChanged,
       super(const AuthState()) {
    _expiredSub = sessionExpiredStream?.listen((_) {
      forceSessionExpired();
    });
    initialize();
  }

  @override
  void dispose() {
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
      final updatedCurrent =
          currentId != null && shops.any((s) => s.id == currentId)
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

  /// Removes a shop from auth state and clears active shop selection.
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

  // ── New backend auth flows ─────────────────────────────────────────────────

  Future<AuthActionResult?> _runAuthAction(
    Future<AuthActionResult> Function() action, {
    bool reinitialize = false,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final result = await action();
      if (!mounted) return result;
      if (reinitialize) {
        await initialize();
        if (!mounted) return result;
        state = state.copyWith(isLoading: false);
      } else {
        state = state.copyWith(isLoading: false);
      }
      return result;
    } catch (e) {
      if (!mounted) return null;
      state = state.copyWith(isLoading: false, error: _cleanError(e));
      return null;
    }
  }

  Future<PlatformAuthConfig?> loadPlatformConfig({
    String platform = 'inventq',
  }) async {
    try {
      return await _repository.getPlatformConfig(platform: platform);
    } catch (_) {
      // Fall back to password + OTP modes; login errors still surface.
      return null;
    }
  }

  Future<AuthActionResult?> signIn({
    required String email,
    String? password,
    String? otp,
    String? shopId,
  }) async {
    final result = await _runAuthAction(
      () => _repository.signIn(
        email: email,
        password: password,
        otp: otp,
        shopId: shopId,
      ),
      reinitialize: true,
    );
    if (result != null && state.isAuthenticated) {
      _onShopScopeChanged?.call();
    }
    return result;
  }

  Future<AuthActionResult?> signUp({
    required String email,
    String? password,
    String? otp,
    String? fullName,
    String? phone,
  }) async {
    final result = await _runAuthAction(
      () => _repository.signUp(
        email: email,
        password: password,
        otp: otp,
        fullName: fullName,
        phone: phone,
      ),
      reinitialize: true,
    );
    if (result != null && state.isAuthenticated) {
      _onShopScopeChanged?.call();
    }
    return result;
  }

  Future<AuthActionResult?> sendOtp({
    required String email,
    OtpPurpose purpose = OtpPurpose.signIn,
  }) {
    return _runAuthAction(
      () => _repository.sendOtp(email: email, purpose: purpose),
    );
  }

  Future<AuthActionResult?> forgotPassword({required String email}) {
    return _runAuthAction(() => _repository.forgotPassword(email: email));
  }

  Future<AuthActionResult?> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) {
    return _runAuthAction(
      () => _repository.resetPassword(
        email: email,
        otp: otp,
        newPassword: newPassword,
      ),
    );
  }

  Future<AuthActionResult?> changePassword({required String newPassword}) {
    return _runAuthAction(
      () => _repository.changePassword(newPassword: newPassword),
    );
  }

  Future<void> refreshProfile() async {
    if (!state.isAuthenticated) return;
    try {
      final result = await _repository.fetchMe();
      if (!mounted || result.user == null) return;
      state = state.copyWith(user: result.user);
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(error: _cleanError(e));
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
      final mergedShops = shops.any((s) => s.id == matched.id)
          ? shops
          : [...shops, matched];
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
    await _repository.signOut();
    if (!mounted) return;
    state = const AuthState(hasInitialized: true, sessionExpiredPrompt: false);
    _onShopScopeChanged?.call();
  }

  void forceSessionExpired() {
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
}

final authControllerProvider = StateNotifierProvider<AuthController, AuthState>(
  (ref) {
    final repo = ref.watch(authRepositoryProvider);
    final expiredStream = ref.watch(sessionExpiredStreamProvider);
    return AuthController(
      repo,
      sessionExpiredStream: expiredStream,
      onShopScopeChanged: () {
        ref.read(shopScopeEpochProvider.notifier).state++;
        ref.read(shopInvalidatorCallbackProvider)();
      },
    );
  },
);

final activeShopIdProvider = Provider<String?>((ref) {
  return ref.watch(authControllerProvider.select((s) => s.currentShop?.id));
});
