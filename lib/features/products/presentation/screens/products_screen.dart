import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../data/models/product_filter.dart';
import '../../data/models/product_model.dart';
import '../controllers/product_controller.dart';
import '../widgets/barcode_scanner_sheet.dart';
import '../widgets/product_card.dart';
import '../widgets/product_filter_sheet.dart';

class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String val) {
    ref.read(productFilterProvider.notifier).update((state) {
      return state.copyWith(query: val.trim());
    });
  }

  void _openBarcodeScanner() async {
    final scanned = await BarcodeScannerSheet.show(context);
    if (scanned != null && scanned.isNotEmpty) {
      _searchController.text = scanned;
      _onSearchChanged(scanned);

      // Check for direct match
      final match = await ref
          .read(productActionControllerProvider.notifier)
          .lookupBarcode(scanned);
      if (match != null && mounted) {
        context.push('/products/${match.id}');
      }
    }
  }

  void _openFilterSheet(List<String> categories, List<String> brands) {
    final current = ref.read(productFilterProvider);
    ProductFilterSheet.show(
      context: context,
      initialFilter: current,
      categories: categories,
      brands: brands,
      onApply: (updated) {
        ref.read(productFilterProvider.notifier).state = updated;
      },
    );
  }

  void _confirmDelete(ProductModel product) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Product'),
        content: Text('Are you sure you want to delete "${product.name}"? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () async {
              Navigator.of(ctx).pop();
              final success = await ref
                  .read(productActionControllerProvider.notifier)
                  .deleteProduct(product.id);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      success
                          ? 'Product deleted successfully'
                          : 'Failed to delete product',
                    ),
                    backgroundColor:
                        success ? AppColors.primary : AppColors.error,
                  ),
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(productFilterProvider);
    final productsAsync = ref.watch(productsListProvider);
    final categoriesAsync = ref.watch(productCategoriesProvider);
    final brandsAsync = ref.watch(productBrandsProvider);

    final categories = categoriesAsync.value ?? [];
    final brands = brandsAsync.value ?? [];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Product Catalog'),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'Scan Barcode',
            onPressed: _openBarcodeScanner,
          ),
          IconButton(
            icon: Badge(
              isLabelVisible: filter.activeFilterCount > 0,
              label: Text('${filter.activeFilterCount}'),
              child: const Icon(Icons.filter_list),
            ),
            tooltip: 'Filter Products',
            onPressed: () => _openFilterSheet(categories, brands),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add Product'),
        onPressed: () => context.push('/products/add'),
      ),
      body: Column(
        children: [
          // Search & Action Header
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search by name, SKU, barcode, brand...',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                      )
                    : IconButton(
                        icon: const Icon(Icons.qr_code_scanner, size: 18),
                        onPressed: _openBarcodeScanner,
                      ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              onChanged: _onSearchChanged,
            ),
          ),

          // Horizontal Category Strip
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              children: [
                _buildCategoryChip('All', isSelected: filter.categoryId == null, onTap: () {
                  ref.read(productFilterProvider.notifier).update(
                        (s) => s.copyWith(clearCategory: true),
                      );
                }),
                ...categories.map((c) {
                  final isSel = filter.categoryId == c;
                  return _buildCategoryChip(
                    c,
                    isSelected: isSel,
                    onTap: () {
                      ref.read(productFilterProvider.notifier).update(
                            (s) => s.copyWith(categoryId: isSel ? null : c, clearCategory: isSel),
                          );
                    },
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),

          // Active filter badges row
          if (filter.hasActiveFilters)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Row(
                children: [
                  Text(
                    'Active filters (${filter.activeFilterCount}):',
                    style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          if (filter.stockStatus != StockFilterStatus.all)
                            _buildFilterPill(
                              filter.stockStatus.name,
                              onClear: () => ref
                                  .read(productFilterProvider.notifier)
                                  .update((s) => s.copyWith(stockStatus: StockFilterStatus.all)),
                            ),
                          if (filter.trackingType != TrackingFilterType.all)
                            _buildFilterPill(
                              filter.trackingType.name,
                              onClear: () => ref
                                  .read(productFilterProvider.notifier)
                                  .update((s) => s.copyWith(trackingType: TrackingFilterType.all)),
                            ),
                          if (filter.brand != null)
                            _buildFilterPill(
                              filter.brand!,
                              onClear: () => ref
                                  .read(productFilterProvider.notifier)
                                  .update((s) => s.copyWith(clearBrand: true)),
                            ),
                        ],
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      _searchController.clear();
                      ref.read(productFilterProvider.notifier).state = const ProductFilter();
                    },
                    child: const Text('Reset', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),

          // Products List View
          Expanded(
            child: productsAsync.when(
              loading: () => const Center(child: AppLoadingIndicator()),
              error: (err, stack) => Center(
                child: AppEmptyState(
                  icon: Icons.error_outline,
                  title: 'Error loading catalog',
                  description: err.toString(),
                  actionText: 'Retry',
                  onActionPressed: () => ref.refresh(productsListProvider),
                ),
              ),
              data: (products) {
                if (products.isEmpty) {
                  return Center(
                    child: AppEmptyState(
                      icon: Icons.inventory_2_outlined,
                      title: 'No products found',
                      description: filter.hasActiveFilters
                          ? 'Try adjusting your search or active filters.'
                          : 'Get started by creating your first retail product.',
                      actionText: filter.hasActiveFilters ? 'Clear Filters' : 'Add Product',
                      onActionPressed: () {
                        if (filter.hasActiveFilters) {
                          _searchController.clear();
                          ref.read(productFilterProvider.notifier).state = const ProductFilter();
                        } else {
                          context.push('/products/add');
                        }
                      },
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(productsListProvider);
                  },
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.xs,
                      AppSpacing.md,
                      80, // bottom padding for FAB
                    ),
                    itemCount: products.length,
                    separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      final product = products[index];
                      return ProductCard(
                        product: product,
                        onTap: () => context.push('/products/${product.id}'),
                        onEdit: () => context.push('/products/${product.id}/edit'),
                        onDelete: () => _confirmDelete(product),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChip(String label, {required bool isSelected, required VoidCallback onTap}) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.xs),
      child: FilterChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (_) => onTap(),
        selectedColor: AppColors.primary,
        backgroundColor: AppColors.surface,
        labelStyle: TextStyle(
          fontSize: 11,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          color: isSelected ? Colors.white : AppColors.textPrimary,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          side: BorderSide(
            color: isSelected ? AppColors.primary : AppColors.border,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }

  Widget _buildFilterPill(String label, {required VoidCallback onClear}) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.xxs),
      child: Chip(
        label: Text(label),
        deleteIcon: const Icon(Icons.close, size: 12),
        onDeleted: onClear,
        padding: EdgeInsets.zero,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        labelStyle: const TextStyle(fontSize: 10),
      ),
    );
  }
}
