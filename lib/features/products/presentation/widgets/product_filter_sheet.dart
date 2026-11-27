import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../data/models/product_filter.dart';

class ProductFilterSheet extends StatefulWidget {
  final ProductFilter initialFilter;
  final List<String> categories;
  final List<String> brands;
  final ValueChanged<ProductFilter> onApply;

  const ProductFilterSheet({
    super.key,
    required this.initialFilter,
    required this.categories,
    required this.brands,
    required this.onApply,
  });

  static void show({
    required BuildContext context,
    required ProductFilter initialFilter,
    required List<String> categories,
    required List<String> brands,
    required ValueChanged<ProductFilter> onApply,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ProductFilterSheet(
        initialFilter: initialFilter,
        categories: categories,
        brands: brands,
        onApply: onApply,
      ),
    );
  }

  @override
  State<ProductFilterSheet> createState() => _ProductFilterSheetState();
}

class _ProductFilterSheetState extends State<ProductFilterSheet> {
  late StockFilterStatus _stockStatus;
  late TrackingFilterType _trackingType;
  late ProductSortBy _sortBy;
  String? _selectedCategory;
  String? _selectedBrand;

  @override
  void initState() {
    super.initState();
    _stockStatus = widget.initialFilter.stockStatus;
    _trackingType = widget.initialFilter.trackingType;
    _sortBy = widget.initialFilter.sortBy;
    _selectedCategory = widget.initialFilter.categoryId;
    _selectedBrand = widget.initialFilter.brand;
  }

  void _reset() {
    setState(() {
      _stockStatus = StockFilterStatus.all;
      _trackingType = TrackingFilterType.all;
      _sortBy = ProductSortBy.newest;
      _selectedCategory = null;
      _selectedBrand = null;
    });
  }

  void _apply() {
    final updated = widget.initialFilter.copyWith(
      stockStatus: _stockStatus,
      trackingType: _trackingType,
      sortBy: _sortBy,
      categoryId: _selectedCategory,
      clearCategory: _selectedCategory == null,
      brand: _selectedBrand,
      clearBrand: _selectedBrand == null,
    );
    widget.onApply(updated);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: AppRadii.roundedSheet,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Icon(Icons.filter_list, color: AppColors.primary),
                        const SizedBox(width: AppSpacing.xs),
                        Flexible(
                          child: Text(
                            'Filter & Sort Products',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.titleMedium.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: _reset,
                    child: const Text('Reset All'),
                  ),
                ],
              ),
            ),
          const Divider(height: 1),

          // Scrollable filter controls
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                // Stock Status
                _buildSectionHeader('Stock Availability'),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    _buildChoiceChip(
                      label: 'All Items',
                      selected: _stockStatus == StockFilterStatus.all,
                      onSelected: () => setState(() => _stockStatus = StockFilterStatus.all),
                    ),
                    _buildChoiceChip(
                      label: 'In Stock',
                      selected: _stockStatus == StockFilterStatus.inStock,
                      onSelected: () => setState(() => _stockStatus = StockFilterStatus.inStock),
                    ),
                    _buildChoiceChip(
                      label: 'Low Stock (< Reorder)',
                      selected: _stockStatus == StockFilterStatus.lowStock,
                      onSelected: () => setState(() => _stockStatus = StockFilterStatus.lowStock),
                    ),
                    _buildChoiceChip(
                      label: 'Out of Stock',
                      selected: _stockStatus == StockFilterStatus.outOfStock,
                      onSelected: () => setState(() => _stockStatus = StockFilterStatus.outOfStock),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),

                // Tracking Mode
                _buildSectionHeader('Tracking Mode'),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    _buildChoiceChip(
                      label: 'All Modes',
                      selected: _trackingType == TrackingFilterType.all,
                      onSelected: () => setState(() => _trackingType = TrackingFilterType.all),
                    ),
                    _buildChoiceChip(
                      label: 'Standard',
                      selected: _trackingType == TrackingFilterType.simple,
                      onSelected: () => setState(() => _trackingType = TrackingFilterType.simple),
                    ),
                    _buildChoiceChip(
                      label: 'Has Variants',
                      selected: _trackingType == TrackingFilterType.variants,
                      onSelected: () => setState(() => _trackingType = TrackingFilterType.variants),
                    ),
                    _buildChoiceChip(
                      label: 'Batch Tracked',
                      selected: _trackingType == TrackingFilterType.batch,
                      onSelected: () => setState(() => _trackingType = TrackingFilterType.batch),
                    ),
                    _buildChoiceChip(
                      label: 'Serial/IMEI Tracked',
                      selected: _trackingType == TrackingFilterType.serial,
                      onSelected: () => setState(() => _trackingType = TrackingFilterType.serial),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),

                // Category
                _buildSectionHeader('Category'),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    _buildChoiceChip(
                      label: 'All Categories',
                      selected: _selectedCategory == null,
                      onSelected: () => setState(() => _selectedCategory = null),
                    ),
                    ...widget.categories.map((c) {
                      final sel = _selectedCategory == c;
                      return _buildChoiceChip(
                        label: c,
                        selected: sel,
                        onSelected: () => setState(() => _selectedCategory = sel ? null : c),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),

                // Brand
                _buildSectionHeader('Brand'),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    _buildChoiceChip(
                      label: 'All Brands',
                      selected: _selectedBrand == null,
                      onSelected: () => setState(() => _selectedBrand = null),
                    ),
                    ...widget.brands.map((b) {
                      final sel = _selectedBrand == b;
                      return _buildChoiceChip(
                        label: b,
                        selected: sel,
                        onSelected: () => setState(() => _selectedBrand = sel ? null : b),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),

                // Sorting
                _buildSectionHeader('Sort By'),
                DropdownButtonFormField<ProductSortBy>(
                  initialValue: _sortBy,
                  isExpanded: true,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppSpacing.radiusSm)),
                  ),
                  items: const [
                    DropdownMenuItem(value: ProductSortBy.newest, child: Text('Newest First')),
                    DropdownMenuItem(value: ProductSortBy.nameAsc, child: Text('Name (A to Z)')),
                    DropdownMenuItem(value: ProductSortBy.nameDesc, child: Text('Name (Z to A)')),
                    DropdownMenuItem(value: ProductSortBy.stockLowHigh, child: Text('Stock (Low to High)')),
                    DropdownMenuItem(value: ProductSortBy.stockHighLow, child: Text('Stock (High to Low)')),
                    DropdownMenuItem(value: ProductSortBy.priceLowHigh, child: Text('Price (Low to High)')),
                    DropdownMenuItem(value: ProductSortBy.priceHighLow, child: Text('Price (High to Low)')),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _sortBy = val);
                  },
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Bottom Action
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: AppButton(
              text: 'Apply Filters',
              onPressed: _apply,
              variant: ButtonVariant.primary,
            ),
          ),
        ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Text(
        title,
        style: AppTypography.captionBold.copyWith(
          color: AppColors.primaryDark,
          fontSize: 13,
        ),
      ),
    );
  }

  Widget _buildChoiceChip({
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
        color: selected ? Colors.white : AppColors.textPrimary,
      ),
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.border,
        ),
      ),
    );
  }
}
