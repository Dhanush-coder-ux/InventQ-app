import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../../core/network/jwt_helper.dart';
import '../../../../core/storage/token_storage.dart';
import '../models/auth_result_models.dart';
import '../models/shop_model.dart';
import '../models/user_model.dart';
import 'auth_repository.dart';

/// Live HTTP implementation of [IAuthRepository] wired to
/// `inventq-authentication-service` (`/auth/*`) and `inventq-shop-service`
/// (`/shops/*`).
class ApiAuthRepository implements IAuthRepository {
  static const String defaultPlatform = 'inventq';

  final ApiClient _apiClient;
  final ITokenStorage _storage;

  ApiAuthRepository({
    required ApiClient apiClient,
    required ITokenStorage storage,
  }) : _apiClient = apiClient,
       _storage = storage;

  Map<String, dynamic> _asMap(dynamic raw) =>
      ApiResponseParser.extractMap(raw) ?? const <String, dynamic>{};

  @override
  Future<UserModel?> getCurrentUser() async {
    final session = await _storage.readSession();
    final token = session.accessToken;
    if (token == null || token.isEmpty) {
      return null;
    }

    // If access token expired without refresh token, treat session as signed out.
    if (JwtHelper.isExpired(token) &&
        (session.refreshToken == null || session.refreshToken!.isEmpty)) {
      await _storage.clearAll();
      return null;
    }

    final userId = JwtHelper.extractUserId(token) ?? session.userId ?? '';
    final email = JwtHelper.extractEmail(token) ?? session.userEmail ?? '';
    final name = JwtHelper.extractName(token) ?? session.userName ?? 'Merchant';
    final role =
        JwtHelper.extractRole(token) ?? session.userRole ?? 'SUPER_ADMIN';

    if (userId.isEmpty && email.isEmpty) {
      return null;
    }

    return UserModel(id: userId, email: email, name: name, role: role);
  }

  @override
  Future<String?> getSavedShopId() async {
    final session = await _storage.readSession();
    return session.validShopId;
  }

  Future<AuthActionResult> _persistAuthResponse(
    Map<String, dynamic> map,
  ) async {
    final accessToken = map['access_token']?.toString() ?? '';
    final refreshToken = map['refresh_token']?.toString();
    if (accessToken.isEmpty) {
      throw const UnauthorizedException(
        message: 'Authentication response did not include an access token.',
      );
    }

    final userMap = map['user'] is Map
        ? Map<String, dynamic>.from(map['user'] as Map)
        : const <String, dynamic>{};
    final claims = JwtHelper.decodePayload(accessToken) ?? const {};

    final userId =
        userMap['id']?.toString() ??
        claims['sub']?.toString() ??
        claims['user_id']?.toString();
    final email = userMap['email']?.toString() ?? claims['email']?.toString();
    final fullName =
        userMap['full_name']?.toString() ??
        claims['full_name']?.toString() ??
        claims['name']?.toString();
    final role = userMap['role']?.toString() ?? claims['role']?.toString();
    final phone = userMap['phone']?.toString();

    await _storage.saveTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
      userId: userId,
      email: email,
      name: fullName,
      role: role,
    );

    final resolvedUser = UserModel(
      id: userId ?? '',
      email: email ?? '',
      name: fullName?.trim().isNotEmpty == true
          ? fullName!.trim()
          : ((email ?? '').contains('@')
                ? email!.split('@').first
                : 'Merchant'),
      mobileNumber: phone,
      role: role ?? 'SUPER_ADMIN',
    );

    final devPassword = map['dev_generated_password']?.toString();
    final devOtp = map['dev_otp']?.toString();
    return AuthActionResult(
      user: resolvedUser,
      devOtp: devOtp,
      devGeneratedPassword: devPassword,
    );
  }

  @override
  Future<PlatformAuthConfig> getPlatformConfig({
    String platform = defaultPlatform,
  }) async {
    final raw = await _apiClient.get(ApiEndpoints.authPlatformConfig(platform));
    return PlatformAuthConfig.fromJson(_asMap(raw));
  }

  @override
  Future<AuthActionResult> signUp({
    required String email,
    String? password,
    String? otp,
    String? fullName,
    String? phone,
  }) async {
    final trimmedEmail = email.trim();
    final raw = await _apiClient.post(
      ApiEndpoints.authSignup,
      data: {
        'platform': defaultPlatform,
        'email': trimmedEmail,
        if (otp != null && otp.trim().isNotEmpty) 'otp': otp.trim(),
        if (password != null && password.isNotEmpty) 'password': password,
        if (fullName != null && fullName.trim().isNotEmpty)
          'full_name': fullName.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
      },
    );
    return _persistAuthResponse(_asMap(raw));
  }

  @override
  Future<AuthActionResult> signIn({
    required String email,
    String? password,
    String? otp,
    String? shopId,
  }) async {
    final raw = await _apiClient.post(
      ApiEndpoints.authSignin,
      data: {
        'platform': defaultPlatform,
        'email': email.trim(),
        if (password != null && password.isNotEmpty) 'password': password,
        if (otp != null && otp.trim().isNotEmpty) 'otp': otp.trim(),
        if (shopId != null && shopId.trim().isNotEmpty)
          'shop_id': shopId.trim(),
      },
    );
    return _persistAuthResponse(_asMap(raw));
  }

  @override
  Future<AuthActionResult> sendOtp({
    required String email,
    required OtpPurpose purpose,
  }) async {
    final raw = await _apiClient.post(
      ApiEndpoints.authOtpSend,
      data: {
        'platform': defaultPlatform,
        'email': email.trim(),
        'purpose': purpose.wireValue,
      },
    );
    final map = _asMap(raw);
    return AuthActionResult(
      devOtp: map['dev_otp']?.toString(),
      message: map['sent'] == true
          ? 'OTP sent to ${map['email'] ?? email}'
          : null,
    );
  }

  @override
  Future<AuthActionResult> forgotPassword({required String email}) async {
    final raw = await _apiClient.post(
      ApiEndpoints.authForgotPassword,
      data: {'platform': defaultPlatform, 'email': email.trim()},
    );
    final map = _asMap(raw);
    return AuthActionResult(
      devOtp: map['dev_otp']?.toString(),
      message: map['sent'] == true
          ? 'Password reset OTP sent to ${map['email'] ?? email}'
          : null,
    );
  }

  @override
  Future<AuthActionResult> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    final raw = await _apiClient.post(
      ApiEndpoints.authResetPassword,
      data: {
        'platform': defaultPlatform,
        'email': email.trim(),
        'otp': otp.trim(),
        'new_password': newPassword,
      },
    );
    final map = _asMap(raw);
    return AuthActionResult(
      message: map['reset'] == true
          ? 'Password updated successfully. Please sign in.'
          : 'Password updated.',
    );
  }

  @override
  Future<AuthActionResult> changePassword({required String newPassword}) async {
    final raw = await _apiClient.post(
      ApiEndpoints.authChangePassword,
      data: {'platform': defaultPlatform, 'new_password': newPassword},
    );
    final map = _asMap(raw);
    return AuthActionResult(
      message: map['updated'] == true
          ? 'Password updated successfully.'
          : 'Password updated.',
    );
  }

  @override
  Future<AuthActionResult> fetchMe() async {
    final raw = await _apiClient.get(ApiEndpoints.authMe);
    final map = _asMap(raw);
    final user = UserModel.fromJson(map);
    final session = await _storage.readSession();
    if (session.accessToken != null && session.accessToken!.isNotEmpty) {
      await _storage.saveTokens(
        accessToken: session.accessToken!,
        refreshToken: session.refreshToken,
        userId: user.id,
        email: user.email,
        name: user.name,
        role: user.role,
      );
    }
    return AuthActionResult(user: user);
  }

  @override
  Future<List<ShopModel>> getUserShops() async {
    final session = await _storage.readSession();
    final userId =
        session.userId ??
        (session.accessToken != null
            ? JwtHelper.extractUserId(session.accessToken!)
            : null);

    if (userId == null || userId.isEmpty) {
      return const [];
    }

    final raw = await _apiClient.get(
      ApiEndpoints.shopsByUser(userId),
      queryParameters: {'limit': 100, 'offset': 0},
    );
    final list = ApiResponseParser.extractList(raw);
    return list
        .where((s) => s['is_deleted'] != true)
        .map(ShopModel.fromJson)
        .where((s) => s.id.isNotEmpty)
        .toList();
  }

  @override
  Future<void> selectShop(ShopModel shop) async {
    await _storage.saveShopContext(shopId: shop.id, shopName: shop.name);
  }

  @override
  Future<ShopModel> createShop(ShopModel shop) async {
    if (shop.name.trim().isEmpty) {
      throw ArgumentError('Shop name is required.');
    }
    final resolvedCategories = shop.categories.isNotEmpty
        ? shop.categories
        : [if ((shop.category ?? '').trim().isNotEmpty) shop.category!.trim()];
    if (resolvedCategories.isEmpty) {
      throw ArgumentError('At least one business category is required.');
    }

    final session = await _storage.readSession();
    final userId =
        session.userId ??
        (session.accessToken != null
            ? JwtHelper.extractUserId(session.accessToken!)
            : null);
    if (userId == null || userId.isEmpty) {
      throw const UnauthorizedException(
        message: 'Sign in again before creating a store.',
      );
    }

    final raw = await _apiClient.post(
      ApiEndpoints.shops,
      data: shop.toCreatePayload(userId: userId),
    );

    final map = ApiResponseParser.extractMap(raw);
    final created = map != null ? ShopModel.fromJson(map) : null;
    if (created == null || created.id.isEmpty) {
      throw StateError(
        'Server did not return a created shop record. Please try again.',
      );
    }

    await _storage.saveShopContext(shopId: created.id, shopName: created.name);

    return created;
  }

  @override
  Future<void> clearSelectedShop() async {
    await _storage.clearShopContext();
  }

  @override
  Future<void> signOut() async {
    // The new authentication service has no token revocation endpoint;
    // React `authApi.signOut` only clears local auth storage.
    await _storage.clearAll();
  }
}
