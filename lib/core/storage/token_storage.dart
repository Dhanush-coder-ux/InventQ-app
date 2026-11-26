import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../constants/app_constants.dart';
import '../network/jwt_helper.dart';

/// Immutable snapshot of persisted authentication and multi-tenant shop state.
@immutable
class AuthSessionTokens {
  final String? accessToken;
  final String? refreshToken;
  final String? sessionId;
  final String? userId;
  final String? userEmail;
  final String? userName;
  final String? userRole;
  final String? shopId;
  final String? shopName;

  const AuthSessionTokens({
    this.accessToken,
    this.refreshToken,
    this.sessionId,
    this.userId,
    this.userEmail,
    this.userName,
    this.userRole,
    this.shopId,
    this.shopName,
  });

  bool get hasTokens =>
      (accessToken != null && accessToken!.isNotEmpty) ||
      (refreshToken != null && refreshToken!.isNotEmpty);

  String? get validShopId =>
      (shopId != null && shopId!.isNotEmpty && shopId != 'string') ? shopId : null;

  AuthSessionTokens copyWith({
    String? accessToken,
    String? refreshToken,
    String? sessionId,
    String? userId,
    String? userEmail,
    String? userName,
    String? userRole,
    String? shopId,
    String? shopName,
    bool clearShop = false,
  }) {
    return AuthSessionTokens(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      sessionId: sessionId ?? this.sessionId,
      userId: userId ?? this.userId,
      userEmail: userEmail ?? this.userEmail,
      userName: userName ?? this.userName,
      userRole: userRole ?? this.userRole,
      shopId: clearShop ? null : (shopId ?? this.shopId),
      shopName: clearShop ? null : (shopName ?? this.shopName),
    );
  }
}

/// Abstract token & shop-context storage so HTTP interceptors and Auth can be
/// unit-tested cleanly without platform channels.
abstract class ITokenStorage {
  Future<AuthSessionTokens> readSession();

  Future<void> saveTokens({
    required String accessToken,
    String? refreshToken,
    String? sessionId,
    String? userId,
    String? email,
    String? name,
    String? role,
  });

  Future<void> saveShopContext({
    required String shopId,
    String? shopName,
    String? role,
  });

  Future<void> clearShopContext();

  Future<void> clearAll();
}

/// Production token storage backed by [FlutterSecureStorage].
class SecureTokenStorage implements ITokenStorage {
  final FlutterSecureStorage _storage;

  SecureTokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<AuthSessionTokens> readSession() async {
    final values = await Future.wait([
      _storage.read(key: AppConstants.keyAuthToken),
      _storage.read(key: AppConstants.keyRefreshToken),
      _storage.read(key: AppConstants.keySessionId),
      _storage.read(key: AppConstants.keyUserId),
      _storage.read(key: AppConstants.keyUserEmail),
      _storage.read(key: AppConstants.keyUserName),
      _storage.read(key: AppConstants.keyUserRole),
      _storage.read(key: AppConstants.keyShopId),
      _storage.read(key: AppConstants.keyShopName),
    ]);

    return AuthSessionTokens(
      accessToken: _clean(values[0]),
      refreshToken: _clean(values[1]),
      sessionId: _clean(values[2]),
      userId: _clean(values[3]),
      userEmail: _clean(values[4]),
      userName: _clean(values[5]),
      userRole: _clean(values[6]),
      shopId: _cleanShopId(values[7]),
      shopName: _clean(values[8]),
    );
  }

  @override
  Future<void> saveTokens({
    required String accessToken,
    String? refreshToken,
    String? sessionId,
    String? userId,
    String? email,
    String? name,
    String? role,
  }) async {
    final resolvedUserId = userId ?? JwtHelper.extractUserId(accessToken);
    final resolvedEmail = email ?? JwtHelper.extractEmail(accessToken);
    final resolvedName = name ?? JwtHelper.extractName(accessToken);
    final resolvedRole = role ?? JwtHelper.extractRole(accessToken);
    final jwtShopId = JwtHelper.extractShopId(accessToken);

    final ops = <Future<void>>[
      _storage.write(key: AppConstants.keyAuthToken, value: accessToken),
      if (refreshToken != null && refreshToken.isNotEmpty)
        _storage.write(key: AppConstants.keyRefreshToken, value: refreshToken),
      if (sessionId != null && sessionId.isNotEmpty)
        _storage.write(key: AppConstants.keySessionId, value: sessionId),
      if (resolvedUserId != null)
        _storage.write(key: AppConstants.keyUserId, value: resolvedUserId),
      if (resolvedEmail != null)
        _storage.write(key: AppConstants.keyUserEmail, value: resolvedEmail),
      if (resolvedName != null)
        _storage.write(key: AppConstants.keyUserName, value: resolvedName),
      if (resolvedRole != null)
        _storage.write(key: AppConstants.keyUserRole, value: resolvedRole),
      if (jwtShopId != null)
        _storage.write(key: AppConstants.keyShopId, value: jwtShopId),
    ];
    await Future.wait(ops);
  }

  @override
  Future<void> saveShopContext({
    required String shopId,
    String? shopName,
    String? role,
  }) async {
    final cleanId = _cleanShopId(shopId);
    if (cleanId == null) return;
    await Future.wait([
      _storage.write(key: AppConstants.keyShopId, value: cleanId),
      if (shopName != null)
        _storage.write(key: AppConstants.keyShopName, value: shopName),
      if (role != null)
        _storage.write(key: AppConstants.keyUserRole, value: role),
    ]);
  }

  @override
  Future<void> clearShopContext() async {
    await Future.wait([
      _storage.delete(key: AppConstants.keyShopId),
      _storage.delete(key: AppConstants.keyShopName),
      _storage.delete(key: AppConstants.keyUserRole),
    ]);
  }

  @override
  Future<void> clearAll() async {
    await Future.wait([
      _storage.delete(key: AppConstants.keyAuthToken),
      _storage.delete(key: AppConstants.keyRefreshToken),
      _storage.delete(key: AppConstants.keySessionId),
      _storage.delete(key: AppConstants.keyUserId),
      _storage.delete(key: AppConstants.keyUserEmail),
      _storage.delete(key: AppConstants.keyUserName),
      _storage.delete(key: AppConstants.keyUserRole),
      _storage.delete(key: AppConstants.keyShopId),
      _storage.delete(key: AppConstants.keyShopName),
    ]);
  }

  static String? _clean(String? val) {
    if (val == null) return null;
    final t = val.trim();
    return t.isEmpty ? null : t;
  }

  static String? _cleanShopId(String? val) {
    final clean = _clean(val);
    return clean == 'string' ? null : clean;
  }
}

/// Deterministic in-memory [ITokenStorage] for unit and widget tests.
class MemoryTokenStorage implements ITokenStorage {
  AuthSessionTokens _session;

  MemoryTokenStorage([AuthSessionTokens initial = const AuthSessionTokens()])
      : _session = initial;

  @override
  Future<AuthSessionTokens> readSession() async => _session;

  @override
  Future<void> saveTokens({
    required String accessToken,
    String? refreshToken,
    String? sessionId,
    String? userId,
    String? email,
    String? name,
    String? role,
  }) async {
    _session = _session.copyWith(
      accessToken: accessToken,
      refreshToken: refreshToken ?? _session.refreshToken,
      sessionId: sessionId ?? _session.sessionId,
      userId: userId ?? JwtHelper.extractUserId(accessToken) ?? _session.userId,
      userEmail: email ?? JwtHelper.extractEmail(accessToken) ?? _session.userEmail,
      userName: name ?? JwtHelper.extractName(accessToken) ?? _session.userName,
      userRole: role ?? JwtHelper.extractRole(accessToken) ?? _session.userRole,
      shopId: JwtHelper.extractShopId(accessToken) ?? _session.shopId,
    );
  }

  @override
  Future<void> saveShopContext({
    required String shopId,
    String? shopName,
    String? role,
  }) async {
    if (shopId.trim().isEmpty || shopId.trim() == 'string') return;
    _session = _session.copyWith(
      shopId: shopId.trim(),
      shopName: shopName ?? _session.shopName,
      userRole: role ?? _session.userRole,
    );
  }

  @override
  Future<void> clearShopContext() async {
    _session = _session.copyWith(clearShop: true);
  }

  @override
  Future<void> clearAll() async {
    _session = const AuthSessionTokens();
  }
}

final tokenStorageProvider = Provider<ITokenStorage>((ref) {
  return SecureTokenStorage();
});
