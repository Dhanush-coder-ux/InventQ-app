import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../products/data/models/product_model.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../models/digital_store_model.dart';
import '../repositories/api_digital_store_repository.dart';
import '../repositories/digital_store_repository.dart';

final mockDigitalStoreRepositoryProvider = Provider<MockDigitalStoreRepository>((ref) {
  final productRepo = ref.watch(productRepositoryProvider);
  return MockDigitalStoreRepository(productRepo);
});

final digitalStoreRepositoryProvider = Provider<IDigitalStoreRepository>((ref) {
  final mode = ref.watch(appDataModeProvider);
  if (mode == DataSourceMode.mock) {
    return ref.watch(mockDigitalStoreRepositoryProvider);
  }
  return ApiDigitalStoreRepository(
    apiClient: ref.watch(apiClientProvider),
    productRepository: ref.watch(productRepositoryProvider),
    shopIdGetter: () => ref.read(activeShopIdProvider),
    userIdGetter: () => ref.read(authControllerProvider).user?.id,
  );
});

final digitalStoreVersionProvider = StateProvider<int>((ref) => 0);

final digitalStoreProfileProvider = FutureProvider<DigitalStoreProfile>((ref) async {
  ref.watch(digitalStoreVersionProvider);
  ref.watch(activeShopIdProvider);
  final repo = ref.watch(digitalStoreRepositoryProvider);
  return repo.getStoreProfile();
});

final announcementStatusFilterProvider = StateProvider<StoreAnnouncementStatus?>((ref) => null);
final announcementSearchProvider = StateProvider<String>((ref) => '');

final storeAnnouncementsProvider = FutureProvider<List<StoreAnnouncement>>((ref) async {
  ref.watch(digitalStoreVersionProvider);
  ref.watch(activeShopIdProvider);
  final repo = ref.watch(digitalStoreRepositoryProvider);
  final status = ref.watch(announcementStatusFilterProvider);
  final query = ref.watch(announcementSearchProvider);
  return repo.getAnnouncements(status: status, query: query);
});

final storeReviewsSummaryProvider = FutureProvider<StoreReviewSummary>((ref) async {
  ref.watch(digitalStoreVersionProvider);
  ref.watch(activeShopIdProvider);
  final repo = ref.watch(digitalStoreRepositoryProvider);
  return repo.getReviewSummary();
});

final storeReviewsProvider = FutureProvider<List<StoreCustomerReview>>((ref) async {
  ref.watch(digitalStoreVersionProvider);
  ref.watch(activeShopIdProvider);
  final repo = ref.watch(digitalStoreRepositoryProvider);
  return repo.getReviews();
});

typedef StoreCatalogEntry = ({
  ProductModel product,
  ProductOnlineOverride override,
});

enum StoreProductVisibilityFilter { all, visibleOnly, hiddenOnly }

final storeProductFilterProvider =
    StateProvider<StoreProductVisibilityFilter>((ref) => StoreProductVisibilityFilter.all);
final storeProductSearchProvider = StateProvider<String>((ref) => '');

final storeCatalogEntriesProvider = FutureProvider<List<StoreCatalogEntry>>((ref) async {
  ref.watch(digitalStoreVersionProvider);
  ref.watch(activeShopIdProvider);
  final productRepo = ref.watch(productRepositoryProvider);
  final storeRepo = ref.watch(digitalStoreRepositoryProvider);
  final filter = ref.watch(storeProductFilterProvider);
  final query = ref.watch(storeProductSearchProvider).trim().toLowerCase();

  final products = await productRepo.getProducts();
  final filtered = products.where((p) {
    if (filter == StoreProductVisibilityFilter.visibleOnly && !p.visibleOnline) return false;
    if (filter == StoreProductVisibilityFilter.hiddenOnly && p.visibleOnline) return false;
    if (query.isNotEmpty) {
      final haystack = '${p.name} ${p.sku} ${p.categoryName}'.toLowerCase();
      if (!haystack.contains(query)) return false;
    }
    return true;
  }).toList();

  return filtered
      .map((p) => (product: p, override: storeRepo.getProductOverride(p.id)))
      .toList();
});
