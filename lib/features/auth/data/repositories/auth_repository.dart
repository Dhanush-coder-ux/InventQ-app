import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/storage/token_storage.dart';
import '../models/browser_auth_models.dart';
import '../models/shop_model.dart';
import '../models/user_model.dart';
import 'api_auth_repository.dart';

abstract class IAuthRepository {
  Future<UserModel?> getCurrentUser();
  Future<String?> getSavedShopId();
  Future<List<ShopModel>> getUserShops();
  Future<void> selectShop(ShopModel shop);

  // Browser DAuth OAuth + ShopiQ Polling (Live Backend Flow - Option B)
  Future<BrowserAuthTicket> startBrowserAuth({bool isSignUp = false});
  Future<BrowserAuthPollResult> pollBrowserAuthStatus(String tempId);
  Future<UserModel> completeBrowserCallback({required String tokenId});
  Future<UserModel> completeDirectTokens({
    required String accessToken,
    String? refreshToken,
    String? sessionId,
  });

  // Mock / Offline Demo OTP Flow
  Future<void> requestOtp(String identifier, {bool isSignUp = false});
  Future<void> signInWithPhone(String phone, String otp);
  Future<void> signUpWithOtp({
    required String name,
    required String phone,
    String? email,
    required String otp,
  });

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
    role: 'Store Owner',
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

  void _validatePhoneAndOtp(String phone, String otp) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10) {
      throw ArgumentError('Enter a valid 10-digit mobile number.');
    }
    if (!RegExp(r'^\d{6}$').hasMatch(otp.trim())) {
      throw ArgumentError('Enter a valid 6-digit verification OTP.');
    }
  }

  @override
  Future<UserModel?> getCurrentUser() async {
    return _currentUser;
  }

  @override
  Future<String?> getSavedShopId() async {
    return _selectedShopId;
  }

  @override
  Future<List<ShopModel>> getUserShops() async {
    return List<ShopModel>.unmodifiable(_mockShops);
  }

  @override
  Future<void> selectShop(ShopModel shop) async {
    _selectedShopId = shop.id;
  }

  @override
  Future<BrowserAuthTicket> startBrowserAuth({bool isSignUp = false}) async {
    return BrowserAuthTicket(
      authUrl: 'https://auth.inventq.in/mock?signup=$isSignUp',
      tempId: 'mock_temp_${DateTime.now().microsecondsSinceEpoch}',
      expiresInSeconds: 300,
      isSignUp: isSignUp,
    );
  }

  @override
  Future<BrowserAuthPollResult> pollBrowserAuthStatus(String tempId) async {
    _currentUser ??= const UserModel(
      id: 'usr_admin_001',
      email: 'retailer@inventq.io',
      name: 'Rajesh Sharma',
      mobileNumber: '+91 98765 43210',
      role: 'Store Owner',
    );
    return BrowserAuthPollResult(
      status: BrowserAuthPollStatus.authenticated,
      user: _currentUser,
    );
  }

  @override
  Future<UserModel> completeBrowserCallback({required String tokenId}) async {
    _currentUser ??= const UserModel(
      id: 'usr_admin_001',
      email: 'retailer@inventq.io',
      name: 'Rajesh Sharma',
      mobileNumber: '+91 98765 43210',
      role: 'Store Owner',
    );
    return _currentUser!;
  }

  @override
  Future<UserModel> completeDirectTokens({
    required String accessToken,
    String? refreshToken,
    String? sessionId,
  }) async {
    return completeBrowserCallback(tokenId: accessToken);
  }

  @override
  Future<void> requestOtp(String identifier, {bool isSignUp = false}) async {
    final trimmed = identifier.trim();
    final digits = trimmed.replaceAll(RegExp(r'\D'), '');
    if (!trimmed.contains('@') && digits.length < 10) {
      throw ArgumentError('Enter a valid 10-digit mobile number to receive an OTP.');
    }
  }

  @override
  Future<void> signInWithPhone(String phone, String otp) async {
    _validatePhoneAndOtp(phone, otp);
    _currentUser = UserModel(
      id: 'usr_admin_001',
      email: 'retailer@inventq.io',
      name: 'Rajesh Sharma',
      mobileNumber: phone.trim(),
      role: 'Store Owner',
    );
  }

  @override
  Future<void> signUpWithOtp({
    required String name,
    required String phone,
    String? email,
    required String otp,
  }) async {
    if (name.trim().isEmpty) {
      throw ArgumentError('Full name is required to create your merchant account.');
    }
    _validatePhoneAndOtp(phone, otp);
    final normalizedEmail = (email ?? '').trim().isEmpty
        ? '${phone.replaceAll(RegExp(r'\D'), '')}@inventq.store'
        : email!.trim().toLowerCase();

    _currentUser = UserModel(
      id: 'usr_${DateTime.now().microsecondsSinceEpoch}',
      email: normalizedEmail,
      name: name.trim(),
      mobileNumber: phone.trim(),
      role: 'Store Owner',
    );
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
          : (shop.categories.isNotEmpty ? shop.categories.first : 'General Retail'),
      categories: shop.categories.isNotEmpty
          ? shop.categories
          : [
              if ((shop.category ?? '').trim().isNotEmpty) shop.category!.trim(),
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
    config: ref.watch(apiConfigProvider),
  );
});
