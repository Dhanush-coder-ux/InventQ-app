import 'package:flutter/material.dart';
import 'package:mobile_app/features/inventory/data/models/inventory_filter_model.dart';
import 'package:mobile_app/features/inventory/utils/stock_calculator.dart';
import 'package:mobile_app/core/theme/app_colors.dart';
import 'package:mobile_app/core/theme/app_typography.dart';
import 'package:mobile_app/core/widgets/app_button.dart';

class InventoryFilterSheet extends StatefulWidget {
  final StockFilterModel currentFilter;
  final ValueChanged<StockFilterModel> onApply;
  final List<String> availableCategories;
  final List<String> availableLocations;

  const InventoryFilterSheet({
    super.key,
    required this.currentFilter,
    required this.onApply,
    this.availableCategories = const [],
    this.availableLocations = const [],
  });

  @override
  State<InventoryFilterSheet> createState() => _InventoryFilterSheetState();
}

class _InventoryFilterSheetState extends State<InventoryFilterSheet> {
  late String _selectedCategory;
  late StockStatusType? _selectedStatus;
  late String _selectedLocation;
  late bool _hasVariantsOnly;
  late bool _hasBatchesOnly;
  late bool _hasSerialsOnly;
  late StockSortOption _sortOption;

  List<String> get _categories => <String>{
        'All',
        ...widget.availableCategories.where((c) => c.trim().isNotEmpty),
        if (_selectedCategory != 'All') _selectedCategory,
      }.toList();

  List<String> get _locations => <String>{
        'All Locations',
        ...widget.availableLocations.where((l) => l.trim().isNotEmpty),
        if (_selectedLocation != 'All Locations') _selectedLocation,
      }.toList();

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.currentFilter.category;
    _selectedStatus = widget.currentFilter.stockStatus;
    _selectedLocation = widget.currentFilter.location;
    _hasVariantsOnly = widget.currentFilter.hasVariantsOnly;
    _hasBatchesOnly = widget.currentFilter.hasBatchesOnly;
    _hasSerialsOnly = widget.currentFilter.hasSerialsOnly;
    _sortOption = widget.currentFilter.sortOption;
  }

  void _reset() {
    setState(() {
      _selectedCategory = 'All';
      _selectedStatus = null;
      _selectedLocation = 'All Locations';
      _hasVariantsOnly = false;
      _hasBatchesOnly = false;
      _hasSerialsOnly = false;
      _sortOption = StockSortOption.stockLowToHigh;
    });
  }

  void _apply() {
    final updated = widget.currentFilter.copyWith(
      category: _selectedCategory,
      stockStatus: _selectedStatus,
      clearStatus: _selectedStatus == null,
      location: _selectedLocation,
      hasVariantsOnly: _hasVariantsOnly,
      hasBatchesOnly: _hasBatchesOnly,
      hasSerialsOnly: _hasSerialsOnly,
      sortOption: _sortOption,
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
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Filter Stock Catalog',
                    style: AppTypography.titleLarge.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          const Divider(height: 1),

          // Scrollable Content
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              children: [
                // Stock Status
                _sectionTitle('STOCK STATUS'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _chip('All', _selectedStatus == null, () {
                      setState(() => _selectedStatus = null);
                    }),
                    _chip('In stock', _selectedStatus == StockStatusType.inStock, () {
                      setState(() => _selectedStatus = StockStatusType.inStock);
                    }),
                    _chip('Low stock', _selectedStatus == StockStatusType.lowStock, () {
                      setState(() => _selectedStatus = StockStatusType.lowStock);
                    }),
                    _chip('Out of stock', _selectedStatus == StockStatusType.outOfStock, () {
                      setState(() => _selectedStatus = StockStatusType.outOfStock);
                    }),
                    _chip('Not Tracked', _selectedStatus == StockStatusType.notTracked, () {
                      setState(() => _selectedStatus = StockStatusType.notTracked);
                    }),
                  ],
                ),
                const SizedBox(height: 16),

                // Category
                _sectionTitle('CATEGORY'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _categories.map((c) {
                    return _chip(c, _selectedCategory == c, () {
                      setState(() => _selectedCategory = c);
                    });
                  }).toList(),
                ),
                const SizedBox(height: 16),

                // Warehouse / Storage Location
                _sectionTitle('LOCATION / WAREHOUSE'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _locations.map((loc) {
                    return _chip(loc, _selectedLocation == loc, () {
                      setState(() => _selectedLocation = loc);
                    });
                  }).toList(),
                ),
                const SizedBox(height: 16),

                // Tracking Attributes
                _sectionTitle('TRACKING FEATURES'),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Variants Only (Color / Size combinations)', style: TextStyle(fontSize: 12)),
                  value: _hasVariantsOnly,
                  activeColor: AppColors.primary,
                  onChanged: (val) => setState(() => _hasVariantsOnly = val ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Batches Only (FIFO / Expiration tracking)', style: TextStyle(fontSize: 12)),
                  value: _hasBatchesOnly,
                  activeColor: AppColors.primary,
                  onChanged: (val) => setState(() => _hasBatchesOnly = val ?? false),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Serial Numbers Only (IMEI / Unique units)', style: TextStyle(fontSize: 12)),
                  value: _hasSerialsOnly,
                  activeColor: AppColors.primary,
                  onChanged: (val) => setState(() => _hasSerialsOnly = val ?? false),
                ),
                const SizedBox(height: 16),

                // Sort By
                _sectionTitle('SORT BY'),
                DropdownButtonFormField<StockSortOption>(
                  initialValue: _sortOption,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                  ),
                  items: const [
                    DropdownMenuItem(value: StockSortOption.stockLowToHigh, child: Text('Stock: Lowest to Highest', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: StockSortOption.stockHighToLow, child: Text('Stock: Highest to Lowest', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: StockSortOption.nameAZ, child: Text('Name: A to Z', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: StockSortOption.nameZA, child: Text('Name: Z to A', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: StockSortOption.priceHighToLow, child: Text('Price: Highest to Lowest', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: StockSortOption.priceLowToHigh, child: Text('Price: Lowest to Highest', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: StockSortOption.dateNewest, child: Text('Recently Updated', style: TextStyle(fontSize: 12))),
                  ],
                  onChanged: (opt) {
                    if (opt != null) setState(() => _sortOption = opt);
                  },
                ),
              ],
            ),
          ),

          // Actions
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _reset,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('Reset', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppButton(
                  text: 'Apply Filters',
                  onPressed: _apply,
                ),
              ),
            ],
          ),
        ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }

  Widget _chip(String label, bool isSelected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.chipSelectedBg : AppColors.chipUnselectedBg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isSelected ? AppColors.chipSelectedBorder : AppColors.chipUnselectedBorder,
            width: isSelected ? 1.2 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isSelected ? AppColors.chipSelectedText : AppColors.chipUnselectedText,
          ),
        ),
      ),
    );
  }
}
