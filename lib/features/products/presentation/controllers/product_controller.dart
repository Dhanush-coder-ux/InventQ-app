import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../dashboard/data/providers/list_analytics.dart';
import '../../../settings/data/providers/settings_providers.dart';
import '../../data/models/product_model.dart';
import '../../data/models/product_filter.dart';
import '../../data/repositories/product_repository.dart';

final productFilterProvider = StateProvider<ProductFilter>((ref) {
  return const ProductFilter();
});

final productsListProvider = FutureProvider<List<ProductModel>>((ref) async {
  final repo = ref.watch(productRepositoryProvider);
  final filter = ref.watch(productFilterProvider);
  return repo.getProducts(filter: filter);
});

final productListAnalyticsProvider = FutureProvider.autoDispose((ref) {
  return loadListAnalytics(ref, 'product');
});

final productDetailProvider =
    FutureProvider.family<ProductModel?, String>((ref, id) async {
  final repo = ref.watch(productRepositoryProvider);
  return repo.getProductById(id);
});

final productCategoriesProvider = FutureProvider<List<String>>((ref) async {
  ref.watch(settingsDataVersionProvider);
  final repo = ref.watch(productRepositoryProvider);
  return repo.getCategories();
});

final productBrandsProvider = FutureProvider<List<String>>((ref) async {
  final repo = ref.watch(productRepositoryProvider);
  return repo.getBrands();
});

final productUnitsProvider = FutureProvider<List<String>>((ref) async {
  ref.watch(settingsDataVersionProvider);
  final repo = ref.watch(productRepositoryProvider);
  return repo.getUnits();
});

class ProductActionState {
  final bool isLoading;
  final String? errorMessage;
  final String? successMessage;

  const ProductActionState({
    this.isLoading = false,
    this.errorMessage,
    this.successMessage,
  });

  ProductActionState copyWith({
    bool? isLoading,
    String? errorMessage,
    String? successMessage,
  }) {
    return ProductActionState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      successMessage: successMessage,
    );
  }
}

class ProductActionNotifier extends StateNotifier<ProductActionState> {
  final IProductRepository _repo;
  final Ref _ref;

  ProductActionNotifier(this._repo, this._ref)
      : super(const ProductActionState());

  Future<ProductModel?> saveProduct(ProductModel product,
      {bool isEdit = false}) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final saved = isEdit
          ? await _repo.updateProduct(product)
          : await _repo.createProduct(product);

      state = state.copyWith(
        isLoading: false,
        successMessage:
            isEdit ? 'Product updated successfully' : 'Product created successfully',
      );

      // Invalidate products list, brand cache, and detail caches
      _ref.invalidate(productsListProvider);
      _ref.invalidate(productListAnalyticsProvider);
      _ref.invalidate(productBrandsProvider);
      _ref.invalidate(productDetailProvider(saved.id));
      return saved;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Failed to save product: ${e.toString()}',
      );
      return null;
    }
  }

  Future<bool> deleteProduct(String id) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final success = await _repo.deleteProduct(id);
      if (success) {
        state = state.copyWith(
          isLoading: false,
          successMessage: 'Product deleted successfully',
        );
        _ref.invalidate(productsListProvider);
        _ref.invalidate(productListAnalyticsProvider);
        return true;
      } else {
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'Failed to delete product',
        );
        return false;
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Error deleting product: ${e.toString()}',
      );
      return false;
    }
  }

  Future<bool> bulkDeleteProducts(List<String> ids) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      await _repo.bulkDeleteProducts(ids);
      state = state.copyWith(
        isLoading: false,
        successMessage: 'Deleted ${ids.length} product(s)',
      );
      _ref.invalidate(productsListProvider);
      _ref.invalidate(productListAnalyticsProvider);
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Bulk delete failed: $e',
      );
      return false;
    }
  }

  Future<ProductModel?> lookupBarcode(String barcode) async {
    try {
      return await _repo.getProductByBarcode(barcode);
    } catch (_) {
      return null;
    }
  }

  Future<bool> isSkuAvailable(String sku, {String? excludeProductId}) async {
    return _repo.checkSkuAvailable(sku, excludeProductId: excludeProductId);
  }

  Future<bool> isNameAvailable(String name) async {
    try {
      return await _repo.checkProductNameAvailable(name);
    } catch (_) {
      return true;
    }
  }

  Future<List<String>> uploadProductImages(
    String productId,
    List<String> filePaths,
  ) async {
    final urls = await _repo.uploadProductImages(productId, filePaths);
    _ref.invalidate(productDetailProvider(productId));
    _ref.invalidate(productsListProvider);
    return urls;
  }

  Future<void> deleteProductImages(String productId, List<String> urls) async {
    await _repo.deleteProductImages(productId, urls);
    _ref.invalidate(productDetailProvider(productId));
    _ref.invalidate(productsListProvider);
  }

  Future<void> saveCustomFieldValues(
    String productId,
    Map<String, String> values,
  ) async {
    await _repo.upsertProductCustomFieldValues(productId, values);
    _ref.invalidate(productDetailProvider(productId));
  }
}

final productActionControllerProvider =
    StateNotifierProvider<ProductActionNotifier, ProductActionState>((ref) {
  final repo = ref.watch(productRepositoryProvider);
  return ProductActionNotifier(repo, ref);
});
