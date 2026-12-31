import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/backend_export_sheet.dart';
import '../../../../core/widgets/bulk_selection_bar.dart';
import '../../../../core/widgets/excel_import_sheet.dart';
import '../../../../core/widgets/stat_card.dart';
import '../../../dashboard/data/providers/list_analytics.dart';
import '../../data/models/product_filter.dart';
import '../../data/models/product_model.dart';
import '../controllers/product_controller.dart';
import '../widgets/barcode_scanner_sheet.dart';
import '../widgets/product_card.dart';
import '../widgets/product_export_sheet.dart';
import '../widgets/product_filter_sheet.dart';

class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _selectionMode = false;
  bool _bulkDeleting = false;
  final Set<String> _selectedIds = {};

  Future<void> _deleteSelectedProducts() async {
    if (_selectedIds.isEmpty) return;
    final confirmed = await confirmBulkDeleteDialog(
      context,
      count: _selectedIds.length,
      entityLabel: 'products',
    );
    if (!confirmed || !mounted) return;
    setState(() => _bulkDeleting = true);
    final ok = await ref
        .read(productActionControllerProvider.notifier)
        .bulkDeleteProducts(_selectedIds.toList());
    if (!mounted) return;
    setState(() {
      _bulkDeleting = false;
      if (ok) {
        _selectedIds.clear();
        _selectionMode = false;
      }
    });
    ToastService.show(
      ok
          ? 'Selected products deleted successfully'
          : (ref.read(productActionControllerProvider).errorMessage ??
                'Bulk delete failed'),
      type: ok ? ToastType.success : ToastType.error,
    );
  }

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
        content: Text(
          'Are you sure you want to delete "${product.name}"? This action cannot be undone.',
        ),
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
                ToastService.show(
                  success
                      ? 'Product deleted successfully'
                      : 'Failed to delete product',
                  type: success ? ToastType.success : ToastType.error,
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _openExportSheet({
    required bool isDemo,
    required ProductFilter filter,
    required List<ProductModel> visibleProducts,
  }) {
    if (isDemo) {
      ProductExportSheet.show(
        context,
        activeFilter: filter,
        visibleProducts: visibleProducts,
      );
    } else {
      BackendExportSheet.show(
        context,
        servicePath: '/products',
        title: 'Export Products',
        filters: {
          if (filter.query.trim().isNotEmpty) 'search': filter.query.trim(),
          if (filter.categoryId != null && filter.categoryId!.isNotEmpty)
            'category': filter.categoryId,
          if (filter.brand != null && filter.brand!.isNotEmpty)
            'brand': filter.brand,
        },
      );
    }
  }

  void _openImportSheet() {
    ExcelImportSheet.show(context, entityType: ImportEntityType.products);
  }

  @override
  Widget build(BuildContext context) {
    final isDemo = ref.watch(appDataModeProvider) == DataSourceMode.mock;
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
          if (isDemo)
            IconButton(
              icon: Icon(
                _selectionMode
                    ? Icons.close_rounded
                    : Icons.checklist_rtl_rounded,
              ),
              tooltip: _selectionMode ? 'Cancel Selection' : 'Bulk Select',
              onPressed: () => setState(() {
                _selectionMode = !_selectionMode;
                if (!_selectionMode) _selectedIds.clear();
              }),
            ),
          PopupMenuButton<String>(
            tooltip: 'More Actions',
            onSelected: (value) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                if (value == 'export') {
                  _openExportSheet(
                    isDemo: isDemo,
                    filter: filter,
                    visibleProducts: productsAsync.valueOrNull ?? const [],
                  );
                } else if (value == 'import') {
                  _openImportSheet();
                }
              });
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'export',
                child: Row(
                  children: [
                    Icon(Icons.download_outlined, size: 18),
                    SizedBox(width: 8),
                    Flexible(child: Text('Export Catalog (.xlsx / .csv)')),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'import',
                child: Row(
                  children: [
                    Icon(Icons.upload_file_outlined, size: 18),
                    SizedBox(width: 8),
                    Flexible(child: Text('Bulk Import (.xlsx / .csv)')),
                  ],
                ),
              ),
            ],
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
          if (!isDemo)
            ref
                .watch(productListAnalyticsProvider)
                .when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => TextButton(
                    onPressed: () =>
                        ref.invalidate(productListAnalyticsProvider),
                    child: const Text('Retry product metrics'),
                  ),
                  data: (metrics) {
                    if (metrics == null) return const SizedBox.shrink();
                    final total = analyticsMetric(
                      metrics,
                      'total_products',
                    ).toInt();
                    final active = analyticsMetric(
                      metrics,
                      'active_products',
                    ).toInt();
                    final tracked = analyticsMetric(
                      metrics,
                      'tracked_products',
                    ).toInt();
                    void filterBy({
                      bool inactive = false,
                      bool untracked = false,
                    }) {
                      ref.read(productFilterProvider.notifier).state = filter
                          .copyWith(
                            inactiveOnly: inactive,
                            untrackedOnly: untracked,
                          );
                    }

                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          for (final (title, count, subtitle, icon, action) in [
                            (
                              'All Products',
                              total,
                              '$active active · ${analyticsMetric(metrics, 'online_products')} online',
                              Icons.inventory_2_outlined,
                              () => filterBy(),
                            ),
                            (
                              'Inactive Products',
                              (total - active).clamp(0, total),
                              'Inactive catalog items',
                              Icons.pause_circle_outline,
                              () => filterBy(inactive: !filter.inactiveOnly),
                            ),
                            (
                              'Stock Not Tracking',
                              (total - tracked).clamp(0, total),
                              '$tracked tracked items',
                              Icons.warning_amber_outlined,
                              () => filterBy(untracked: !filter.untrackedOnly),
                            ),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: SizedBox(
                                width: 140,
                                child: StatCard(
                                  title: title,
                                  titleMaxLines: 2,
                                  value: '$count',
                                  subtitle: subtitle,
                                  icon: icon,
                                  isSelected: switch (title) {
                                    'Inactive Products' => filter.inactiveOnly,
                                    'Stock Not Tracking' =>
                                      filter.untrackedOnly,
                                    _ =>
                                      !filter.inactiveOnly &&
                                          !filter.untrackedOnly,
                                  },
                                  onTap: action,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
          // Search & Action Header (React ProductInfos Import / Export parity)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            child: Column(
              children: [
                TextField(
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
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  onChanged: _onSearchChanged,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textPrimary,
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: AppColors.border),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _openImportSheet,
                        icon: const Icon(Icons.upload_file_outlined, size: 16),
                        label: const Text(
                          'Import',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textPrimary,
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: AppColors.border),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => _openExportSheet(
                          isDemo: isDemo,
                          filter: filter,
                          visibleProducts:
                              productsAsync.valueOrNull ?? const [],
                        ),
                        icon: const Icon(Icons.download_outlined, size: 16),
                        label: const Text(
                          'Export',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Horizontal Category Strip
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              children: [
                _buildCategoryChip(
                  'All',
                  isSelected: filter.categoryId == null,
                  onTap: () {
                    ref
                        .read(productFilterProvider.notifier)
                        .update((s) => s.copyWith(clearCategory: true));
                  },
                ),
                ...categories.map((c) {
                  final isSel = filter.categoryId == c;
                  return _buildCategoryChip(
                    c,
                    isSelected: isSel,
                    onTap: () {
                      ref
                          .read(productFilterProvider.notifier)
                          .update(
                            (s) => s.copyWith(
                              categoryId: isSel ? null : c,
                              clearCategory: isSel,
                            ),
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
                    style: AppTypography.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          if (filter.inactiveOnly)
                            _buildFilterPill(
                              'Inactive',
                              onClear: () => ref
                                  .read(productFilterProvider.notifier)
                                  .update(
                                    (s) => s.copyWith(inactiveOnly: false),
                                  ),
                            ),
                          if (filter.untrackedOnly)
                            _buildFilterPill(
                              'Untracked',
                              onClear: () => ref
                                  .read(productFilterProvider.notifier)
                                  .update(
                                    (s) => s.copyWith(untrackedOnly: false),
                                  ),
                            ),
                          if (filter.stockStatus != StockFilterStatus.all)
                            _buildFilterPill(
                              filter.stockStatus.name,
                              onClear: () => ref
                                  .read(productFilterProvider.notifier)
                                  .update(
                                    (s) => s.copyWith(
                                      stockStatus: StockFilterStatus.all,
                                    ),
                                  ),
                            ),
                          if (filter.trackingType != TrackingFilterType.all)
                            _buildFilterPill(
                              filter.trackingType.name,
                              onClear: () => ref
                                  .read(productFilterProvider.notifier)
                                  .update(
                                    (s) => s.copyWith(
                                      trackingType: TrackingFilterType.all,
                                    ),
                                  ),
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
                      ref.read(productFilterProvider.notifier).state =
                          const ProductFilter();
                    },
                    child: const Text('Reset', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),

          if (isDemo && _selectionMode)
            BulkSelectionBar(
              selectedCount: _selectedIds.length,
              totalCount: (productsAsync.valueOrNull ?? const []).length,
              entityPluralLabel: 'products',
              isDeleting: _bulkDeleting,
              onSelectAll: () {
                final all = productsAsync.valueOrNull ?? const <ProductModel>[];
                setState(() {
                  _selectedIds
                    ..clear()
                    ..addAll(all.map((p) => p.id));
                });
              },
              onClearSelection: () => setState(() => _selectedIds.clear()),
              onDeleteSelected: _deleteSelectedProducts,
              onExitSelectionMode: () => setState(() {
                _selectionMode = false;
                _selectedIds.clear();
              }),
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
                      actionText: filter.hasActiveFilters
                          ? 'Clear Filters'
                          : 'Add Product',
                      onActionPressed: () {
                        if (filter.hasActiveFilters) {
                          _searchController.clear();
                          ref.read(productFilterProvider.notifier).state =
                              const ProductFilter();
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
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      final product = products[index];
                      final isSelected = _selectedIds.contains(product.id);
                      return ProductCard(
                        product: product,
                        selectionMode: isDemo && _selectionMode,
                        selected: isSelected,
                        onToggleSelect: () => setState(() {
                          if (isSelected) {
                            _selectedIds.remove(product.id);
                          } else {
                            _selectedIds.add(product.id);
                          }
                        }),
                        onTap: () => context.push('/products/${product.id}'),
                        onEdit: () =>
                            context.push('/products/${product.id}/edit'),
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

  Widget _buildCategoryChip(
    String label, {
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.xs),
      child: FilterChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (_) => onTap(),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }

  Widget _buildFilterPill(String label, {required VoidCallback onClear}) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.xxs),
      child: Chip(
        label: Text(label),
        deleteIcon: const Icon(
          Icons.close,
          size: 13,
          color: AppColors.chipSelectedPrimary,
        ),
        onDeleted: onClear,
        backgroundColor: AppColors.chipSelectedBg,
        side: const BorderSide(color: AppColors.chipSelectedBorder, width: 1.0),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        labelStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppColors.chipSelectedText,
        ),
      ),
    );
  }
}
