import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/storage/token_storage.dart';
import '../models/auth_result_models.dart';
import '../models/shop_model.dart';
import '../models/user_model.dart';
import 'api_auth_repository.dart';

/// Authentication & shop-context contract matching the new inventq backend.
abstract class IAuthRepository {
  Future<UserModel?> getCurrentUser();
  Future<String?> getSavedShopId();
  Future<List<ShopModel>> getUserShops();
  Future<void> selectShop(ShopModel shop);

  Future<PlatformAuthConfig> getPlatformConfig({String platform});
  Future<AuthActionResult> signUp({
    required String email,
    String? password,
    String? otp,
    String? fullName,
    String? phone,
  });
  Future<AuthActionResult> signIn({
    required String email,
    String? password,
    String? otp,
    String? shopId,
  });
  Future<AuthActionResult> sendOtp({
    required String email,
    required OtpPurpose purpose,
  });
  Future<AuthActionResult> forgotPassword({required String email});
  Future<AuthActionResult> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  });
  Future<AuthActionResult> changePassword({required String newPassword});
  Future<AuthActionResult> fetchMe();

  Future<ShopModel> createShop(ShopModel shop);
  Future<void> clearSelectedShop();
  Future<void> signOut();
}

class MockAuthRepository implements IAuthRepository {
  UserModel? _currentUser = const UserModel(
    id: 'usr_admin_001',
    email: 'retailer@inventq.io',
    name: 'Rajesh Sharma',
    mobileNumber: '+91 98765 43210',
    role: 'SUPER_ADMIN',
  );

  String? _selectedShopId = 'shop_001';

  final List<ShopModel> _mockShops = [
    const ShopModel(
      id: 'shop_001',
      name: 'Sharma Retail & Electronics',
      category: 'Electronics & Mobiles',
      city: 'Indiranagar, Bangalore',
      state: 'Karnataka',
      gstin: '29ABCDE1234F1Z5',
      visibleOnline: true,
    ),
    const ShopModel(
      id: 'shop_002',
      name: 'Sharma Mart (Branch 2)',
      category: 'Groceries & Daily Needs',
      city: 'Koramangala, Bangalore',
      state: 'Karnataka',
      gstin: '29ABCDE1234F1Z5',
      visibleOnline: false,
    ),
  ];

  int _nextShopSeq = 3;

  static String? _validateEmail(String email, {bool required = true}) {
    final trimmed = email.trim().toLowerCase();
    if (trimmed.isEmpty) {
      return required ? 'Email is required.' : null;
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  @override
  Future<UserModel?> getCurrentUser() async => _currentUser;

  @override
  Future<String?> getSavedShopId() async => _selectedShopId;

  @override
  Future<List<ShopModel>> getUserShops() async {
    return List<ShopModel>.unmodifiable(_mockShops);
  }

  @override
  Future<void> selectShop(ShopModel shop) async {
    _selectedShopId = shop.id;
  }

  @override
  Future<PlatformAuthConfig> getPlatformConfig({
    String platform = 'inventq',
  }) async {
    return PlatformAuthConfig(platform: platform);
  }

  @override
  Future<AuthActionResult> signUp({
    required String email,
    String? password,
    String? otp,
    String? fullName,
    String? phone,
  }) async {
    final emailError = _validateEmail(email);
    if (emailError != null) throw ArgumentError(emailError);
    if ((fullName ?? '').trim().isEmpty) {
      throw ArgumentError(
        'Full name is required to create your merchant account.',
      );
    }
    if (password != null && password.isNotEmpty && password.length < 4) {
      throw ArgumentError('Password must be at least 4 characters.');
    }
    final normalizedEmail = email.trim().toLowerCase();
    final user = UserModel(
      id: 'usr_${DateTime.now().microsecondsSinceEpoch}',
      email: normalizedEmail,
      name: fullName!.trim(),
      mobileNumber: (phone ?? '').trim().isEmpty ? null : phone!.trim(),
      role: 'SUPER_ADMIN',
    );
    _currentUser = user;
    return AuthActionResult(
      user: user,
      devGeneratedPassword: (password == null || password.isEmpty)
          ? '123456'
          : null,
    );
  }

  @override
  Future<AuthActionResult> signIn({
    required String email,
    String? password,
    String? otp,
    String? shopId,
  }) async {
    final emailError = _validateEmail(email);
    if (emailError != null) throw ArgumentError(emailError);
    if (otp != null && otp.trim().isNotEmpty) {
      if (!RegExp(r'^\d{6}$').hasMatch(otp.trim())) {
        throw ArgumentError('Enter a valid 6-digit verification OTP.');
      }
    } else {
      if (password == null || password.length < 4) {
        throw ArgumentError('Enter a valid password (minimum 4 characters).');
      }
    }
    final normalizedEmail = email.trim().toLowerCase();
    final existing = _currentUser;
    final user = UserModel(
      id: existing?.id ?? 'usr_admin_001',
      email: normalizedEmail,
      name: existing?.name ?? normalizedEmail.split('@').first,
      mobileNumber: existing?.mobileNumber,
      role: existing?.role ?? 'SUPER_ADMIN',
    );
    _currentUser = user;
    return AuthActionResult(user: user);
  }

  @override
  Future<AuthActionResult> sendOtp({
    required String email,
    required OtpPurpose purpose,
  }) async {
    final emailError = _validateEmail(email);
    if (emailError != null) throw ArgumentError(emailError);
    return const AuthActionResult(devOtp: '123456');
  }

  @override
  Future<AuthActionResult> forgotPassword({required String email}) async {
    final emailError = _validateEmail(email);
    if (emailError != null) throw ArgumentError(emailError);
    return const AuthActionResult(devOtp: '123456');
  }

  @override
  Future<AuthActionResult> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    final emailError = _validateEmail(email);
    if (emailError != null) throw ArgumentError(emailError);
    if (!RegExp(r'^\d{6}$').hasMatch(otp.trim())) {
      throw ArgumentError('Enter a valid 6-digit verification OTP.');
    }
    if (newPassword.length < 4) {
      throw ArgumentError('Password must be at least 4 characters.');
    }
    return const AuthActionResult(message: 'Password updated successfully.');
  }

  @override
  Future<AuthActionResult> changePassword({required String newPassword}) async {
    if (newPassword.length < 4) {
      throw ArgumentError('Password must be at least 4 characters.');
    }
    return const AuthActionResult(message: 'Password updated successfully.');
  }

  @override
  Future<AuthActionResult> fetchMe() async {
    final user = _currentUser;
    if (user == null) {
      throw StateError('Not signed in.');
    }
    return AuthActionResult(user: user);
  }

  @override
  Future<ShopModel> createShop(ShopModel shop) async {
    if (shop.name.trim().isEmpty) {
      throw ArgumentError('Shop name is required.');
    }
    final dup = _mockShops.any(
      (s) => s.name.trim().toLowerCase() == shop.name.trim().toLowerCase(),
    );
    if (dup) {
      throw StateError('A store named "${shop.name.trim()}" already exists.');
    }
    final id = 'shop_${_nextShopSeq.toString().padLeft(3, '0')}';
    _nextShopSeq++;
    final created = ShopModel(
      id: id,
      name: shop.name.trim(),
      tagline: shop.tagline,
      description: shop.description,
      category: shop.category?.trim().isNotEmpty == true
          ? shop.category!.trim()
          : (shop.categories.isNotEmpty
                ? shop.categories.first
                : 'General Retail'),
      categories: shop.categories.isNotEmpty
          ? shop.categories
          : [
              if ((shop.category ?? '').trim().isNotEmpty)
                shop.category!.trim(),
            ],
      addressLine: shop.addressLine?.trim(),
      city: shop.city?.trim(),
      state: shop.state?.trim(),
      zipCode: shop.zipCode?.trim(),
      landmark: shop.landmark?.trim(),
      latitude: shop.latitude,
      longitude: shop.longitude,
      mobileNumbers: shop.mobileNumbers,
      emails: shop.emails,
      website: shop.website,
      gstin: shop.gstin?.trim().isNotEmpty == true
          ? shop.gstin!.trim().toUpperCase()
          : null,
      businessType: shop.businessType,
      visibleOnline: shop.visibleOnline,
    );
    _mockShops.add(created);
    _selectedShopId = created.id;
    return created;
  }

  @override
  Future<void> clearSelectedShop() async {
    _selectedShopId = null;
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _selectedShopId = null;
  }
}

final authRepositoryProvider = Provider<IAuthRepository>((ref) {
  final mode = ref.watch(appDataModeProvider);
  if (mode == DataSourceMode.mock) {
    return MockAuthRepository();
  }
  return ApiAuthRepository(
    apiClient: ref.watch(apiClientProvider),
    storage: ref.watch(tokenStorageProvider),
  );
});
