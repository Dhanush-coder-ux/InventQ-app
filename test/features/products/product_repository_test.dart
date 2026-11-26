import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/products/data/models/product_filter.dart';
import 'package:mobile_app/features/products/data/models/product_model.dart';
import 'package:mobile_app/features/products/data/repositories/mock_product_repository.dart';

void main() {
  group('MockProductRepository Tests', () {
    late MockProductRepository repo;

    setUp(() {
      repo = MockProductRepository();
    });

    test('getProducts returns rich default mock retail catalog', () async {
      final products = await repo.getProducts();
      expect(products.isNotEmpty, true);
      expect(products.length, greaterThanOrEqualTo(6));

      // Verify presence of different tracking types
      expect(products.any((p) => p.hasVariants), true);
      expect(products.any((p) => p.batchTracking), true);
      expect(products.any((p) => p.serialTracking), true);
      expect(products.any((p) => p.isLowStock), true);
      expect(products.any((p) => p.isOutOfStock), true);
    });

    test('Filter by query matches name, sku, or barcode', () async {
      final results = await repo.getProducts(
        filter: const ProductFilter(query: 'Turmeric'),
      );
      expect(results.length, 1);
      expect(results.first.name, contains('Turmeric'));
    });

    test('Filter by stock status works correctly', () async {
      final lowStock = await repo.getProducts(
        filter: const ProductFilter(stockStatus: StockFilterStatus.lowStock),
      );
      expect(lowStock.every((p) => p.isLowStock), true);

      final outOfStock = await repo.getProducts(
        filter: const ProductFilter(stockStatus: StockFilterStatus.outOfStock),
      );
      expect(outOfStock.every((p) => p.isOutOfStock), true);
    });

    test('Filter by tracking type isolates variants and batches', () async {
      final variantsOnly = await repo.getProducts(
        filter: const ProductFilter(trackingType: TrackingFilterType.variants),
      );
      expect(variantsOnly.every((p) => p.hasVariants), true);

      final batchesOnly = await repo.getProducts(
        filter: const ProductFilter(trackingType: TrackingFilterType.batch),
      );
      expect(batchesOnly.every((p) => p.batchTracking), true);
    });

    test('Barcode lookup returns matching product or variant', () async {
      final p1 = await repo.getProductByBarcode('8901030891234');
      expect(p1, isNotNull);
      expect(p1!.sku, 'TAT-TURM-500');

      // Variant barcode lookup
      final p2 = await repo.getProductByBarcode('886549123891-1');
      expect(p2, isNotNull);
      expect(p2!.sku, 'NKE-DF-TEE');
    });

    test('SKU availability enforces uniqueness', () async {
      final isAvailable = await repo.checkSkuAvailable('TAT-TURM-500');
      expect(isAvailable, false);

      final isAvailableNew = await repo.checkSkuAvailable('UNIQUE-SKU-999');
      expect(isAvailableNew, true);
    });

    test('Create and Delete product flow', () async {
      final newProd = ProductModel(
        id: '',
        name: 'Organic Honey 250g',
        brand: 'Dabur',
        categoryId: 'cat-grocery',
        categoryName: 'Groceries',
        unitId: 'unit-jar',
        unitName: 'Jar',
        barcode: '8901234567890',
        sku: 'DAB-HNY-250',
        sellingPrice: 150.0,
        costPrice: 110.0,
        gstRate: 5.0,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final created = await repo.createProduct(newProd);
      expect(created.id.isNotEmpty, true);

      final fetched = await repo.getProductById(created.id);
      expect(fetched, isNotNull);
      expect(fetched!.name, 'Organic Honey 250g');

      final deleted = await repo.deleteProduct(created.id);
      expect(deleted, true);

      final fetchedAfter = await repo.getProductById(created.id);
      expect(fetchedAfter, isNull);
    });
  });
}
