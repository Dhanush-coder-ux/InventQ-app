import '../../../../core/config/api_config.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_response_parser.dart';
import '../../../../core/network/jwt_helper.dart';
import '../../../../core/storage/token_storage.dart';
import '../models/browser_auth_models.dart';
import '../models/shop_model.dart';
import '../models/user_model.dart';
import 'auth_repository.dart';

/// Live HTTP implementation of [IAuthRepository] wired to
/// `Hyperlocal-Authentication-Service` (Option B Browser DAuth + `/poll-status`)
/// and `Hyperlocal-ShopEmp-Service` (`/shops/by/user/{user_id}`, `POST /shops`).
class ApiAuthRepository implements IAuthRepository {
  final ApiClient _apiClient;
  final ITokenStorage _storage;
  final ApiConfig _config;

  static const String appRedirectUri = 'inventq://auth/callback';

  ApiAuthRepository({
    required ApiClient apiClient,
    required ITokenStorage storage,
    required ApiConfig config,
  })  : _apiClient = apiClient,
        _storage = storage,
        _config = config;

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

    final userId = session.userId ?? JwtHelper.extractUserId(token) ?? '';
    final email = session.userEmail ?? JwtHelper.extractEmail(token) ?? '';
    final name = session.userName ?? JwtHelper.extractName(token) ?? 'Merchant';
    final role = session.userRole ?? JwtHelper.extractRole(token) ?? 'owner';

    if (userId.isEmpty && email.isEmpty) {
      return null;
    }

    return UserModel(
      id: userId,
      email: email,
      name: name,
      role: role,
    );
  }

  @override
  Future<String?> getSavedShopId() async {
    final session = await _storage.readSession();
    return session.validShopId;
  }

  @override
  Future<BrowserAuthTicket> startBrowserAuth({bool isSignUp = false}) async {
    final endpoint =
        isSignUp ? ApiEndpoints.authSignupUrl : ApiEndpoints.authLoginUrl;

    // Match React `market-place/src/services/api/auth.ts` parameters and omit
    // `is_app`/`client_type`/`entity_type`/`redirect_url=inventq://...` so
    // `Hyperlocal-Authentication-Service` routes to InventQ's DAuth client
    // (`DEB_APIKEY`) instead of ShopiQ's app client (`APP_DEB_APIKEY`). Auth
    // completes reliably via `temp_id` polling (`/auth/poll-status`).
    final raw = await _apiClient.get(
      endpoint,
      queryParameters: {
        'service': _config.authServiceName,
        'version': _config.authKeyVersion,
        if (!isSignUp) 'flow_type': 'signin',
      },
    );

    final map = ApiResponseParser.extractMap(raw) ??
        (raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{});

    final authUrl = (isSignUp
                ? (map['signup_url'] ?? map['url'] ?? map['signin_url'])
                : (map['signin_url'] ?? map['url'] ?? map['signup_url']))
            ?.toString()
            .trim() ??
        '';
    final tempId = map['temp_id']?.toString().trim() ?? '';

    if (authUrl.isEmpty || tempId.isEmpty) {
      throw const ApiException(
        statusCode: 502,
        title: 'Authentication Error',
        message: 'Backend did not return a valid browser authentication URL.',
      );
    }

    final expiresRaw = map['expires_in'];
    final expiresIn = expiresRaw is int
        ? expiresRaw
        : (int.tryParse(expiresRaw?.toString() ?? '') ?? 300);

    return BrowserAuthTicket(
      authUrl: authUrl,
      tempId: tempId,
      expiresInSeconds: expiresIn,
      isSignUp: isSignUp,
    );
  }

  @override
  Future<BrowserAuthPollResult> pollBrowserAuthStatus(String tempId) async {
    final raw = await _apiClient.get(
      ApiEndpoints.authPollStatus,
      queryParameters: {'temp_id': tempId},
    );

    final map = ApiResponseParser.extractMap(raw) ??
        (raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{});

    final statusStr = (map['status']?.toString() ?? 'pending').toLowerCase();
    final message = map['message']?.toString();

    if (statusStr == 'expired') {
      return BrowserAuthPollResult(
        status: BrowserAuthPollStatus.expired,
        message: message ?? 'Authentication session expired. Please try again.',
      );
    }

    if (statusStr == 'authenticated') {
      final accessToken = map['access_token']?.toString();
      final refreshToken = map['refresh_token']?.toString();
      if (accessToken == null || accessToken.isEmpty) {
        return const BrowserAuthPollResult(
          status: BrowserAuthPollStatus.expired,
          message: 'Authentication succeeded without an access token.',
        );
      }

      await _storage.saveTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
        userId: map['user_id']?.toString(),
        email: map['email']?.toString(),
      );

      final user = await getCurrentUser();
      return BrowserAuthPollResult(
        status: BrowserAuthPollStatus.authenticated,
        user: user,
      );
    }

    return BrowserAuthPollResult(
      status: BrowserAuthPollStatus.pending,
      message: message,
    );
  }

  @override
  Future<UserModel> completeBrowserCallback({required String tokenId}) async {
    final raw = await _apiClient.get(
      ApiEndpoints.authCallback,
      queryParameters: {
        'token_id': tokenId,
        'service': _config.authServiceName,
        'version': _config.authKeyVersion,
      },
    );

    final map = ApiResponseParser.extractMap(raw) ??
        (raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{});

    final accessToken = map['access_token']?.toString();
    final refreshToken = map['refresh_token']?.toString();
    if (accessToken == null || accessToken.isEmpty) {
      throw const UnauthorizedException(
        message: 'Callback token exchange failed. Please sign in again.',
      );
    }

    await _storage.saveTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
      sessionId: map['session_id']?.toString(),
      userId: map['user_id']?.toString(),
      email: map['email']?.toString(),
      name: map['name']?.toString(),
      role: map['role']?.toString(),
    );

    final user = await getCurrentUser();
    if (user == null) {
      throw const UnauthorizedException(
        message: 'Unable to read merchant identity from access token.',
      );
    }
    return user;
  }

  @override
  Future<UserModel> completeDirectTokens({
    required String accessToken,
    String? refreshToken,
    String? sessionId,
  }) async {
    if (accessToken.trim().isEmpty) {
      throw const UnauthorizedException(
        message: 'Callback access token is missing. Please sign in again.',
      );
    }
    await _storage.saveTokens(
      accessToken: accessToken.trim(),
      refreshToken: refreshToken?.trim(),
      sessionId: sessionId?.trim(),
    );
    final user = await getCurrentUser();
    if (user == null) {
      throw const UnauthorizedException(
        message: 'Unable to read merchant identity from callback token.',
      );
    }
    return user;
  }

  @override
  Future<List<ShopModel>> getUserShops() async {
    final session = await _storage.readSession();
    final userId = session.userId ??
        (session.accessToken != null
            ? JwtHelper.extractUserId(session.accessToken!)
            : null);

    if (userId == null || userId.isEmpty) {
      return const [];
    }

    final raw = await _apiClient.get(ApiEndpoints.shopsByUser(userId));
    final list = ApiResponseParser.extractList(raw);
    return list
        .where((s) => s['is_deleted'] != true)
        .map(ShopModel.fromJson)
        .where((s) => s.id.isNotEmpty)
        .toList();
  }

  @override
  Future<void> selectShop(ShopModel shop) async {
    await _storage.saveShopContext(
      shopId: shop.id,
      shopName: shop.name,
    );
  }

  @override
  Future<ShopModel> createShop(ShopModel shop) async {
    if (shop.name.trim().isEmpty) {
      throw ArgumentError('Shop name is required.');
    }
    final resolvedCategories = shop.categories.isNotEmpty
        ? shop.categories
        : [
            if ((shop.category ?? '').trim().isNotEmpty) shop.category!.trim(),
          ];
    if (resolvedCategories.isEmpty) {
      throw ArgumentError('At least one business category is required.');
    }

    final session = await _storage.readSession();
    final userId = session.userId ??
        (session.accessToken != null
            ? JwtHelper.extractUserId(session.accessToken!)
            : null);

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

    await _storage.saveShopContext(
      shopId: created.id,
      shopName: created.name,
    );

    try {
      await _apiClient.post(
        ApiEndpoints.shopCategoriesSync(created.id),
        data: <String, dynamic>{'categories': resolvedCategories},
      );
    } catch (_) {
      // Non-fatal category sync per React ProfileForm.tsx.
    }

    return created;
  }

  @override
  Future<void> clearSelectedShop() async {
    await _storage.clearShopContext();
  }

  @override
  Future<void> signOut() async {
    final session = await _storage.readSession();
    final token = session.accessToken;
    if (token != null && token.isNotEmpty) {
      try {
        await _apiClient.post(
          ApiEndpoints.authRevoke,
          data: {'token': token},
        );
      } catch (_) {
        // Always wipe local credentials even if revoke endpoint is unreachable.
      }
    }
    await _storage.clearAll();
  }

  @override
  Future<void> requestOtp(String identifier, {bool isSignUp = false}) {
    throw UnsupportedError('Use browser DAuth authentication in live mode.');
  }

  @override
  Future<void> signInWithPhone(String phone, String otp) {
    throw UnsupportedError('Use browser DAuth authentication in live mode.');
  }

  @override
  Future<void> signUpWithOtp({
    required String name,
    required String phone,
    String? email,
    required String otp,
  }) {
    throw UnsupportedError('Use browser DAuth authentication in live mode.');
  }
}
