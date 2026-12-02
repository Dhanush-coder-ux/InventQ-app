import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../models/product_filter.dart';
import '../models/product_model.dart';
import 'api_product_repository.dart';
import 'mock_product_repository.dart';

abstract class IProductRepository {
  Future<List<ProductModel>> getProducts({ProductFilter? filter});
  Future<ProductModel?> getProductById(String id);
  Future<ProductModel?> getProductByBarcode(String barcode);
  Future<List<String>> getCategories();
  Future<List<String>> getBrands();
  Future<List<String>> getUnits();
  Future<ProductModel> createProduct(ProductModel product);
  Future<ProductModel> updateProduct(ProductModel product);
  Future<bool> deleteProduct(String id);
  Future<void> bulkDeleteProducts(List<String> ids);
  Future<Uint8List> exportProducts({
    required String format,
    required String scope,
    ProductFilter? filter,
    List<ProductModel>? visibleProducts,
    int startIndex = 0,
    int endIndex = 50,
  });
  Future<List<Map<String, dynamic>>> getProductNames();
  Future<int> bulkImportProducts(List<Map<String, dynamic>> rows);
  Future<bool> checkSkuAvailable(String sku, {String? excludeProductId});
  Future<bool> checkProductNameAvailable(String name);
  Future<List<String>> uploadProductImages(
    String productId,
    List<String> filePaths,
  );
  Future<void> deleteProductImages(String productId, List<String> urls);
  Future<Map<String, String>> getProductCustomFieldValues(String productId);
  Future<void> upsertProductCustomFieldValues(
    String productId,
    Map<String, String> values,
  );
}

final productRepositoryProvider = Provider<IProductRepository>((ref) {
  final mode = ref.watch(appDataModeProvider);
  if (mode == DataSourceMode.mock) {
    return MockProductRepository();
  }
  return ApiProductRepository(
    apiClient: ref.watch(apiClientProvider),
    shopIdGetter: () => ref.read(activeShopIdProvider),
  );
});
