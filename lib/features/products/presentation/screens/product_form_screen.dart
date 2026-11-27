import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../data/models/product_model.dart';
import '../../utils/pricing_calculator.dart';
import '../controllers/product_controller.dart';
import '../widgets/barcode_scanner_sheet.dart';
import '../widgets/batch_manager_view.dart';
import '../widgets/pricing_calculator_card.dart';
import '../widgets/serial_tracker_view.dart';
import '../widgets/variant_manager_view.dart';

class ProductFormScreen extends ConsumerStatefulWidget {
  final String? productId;
  final String? section;

  const ProductFormScreen({super.key, this.productId, this.section});

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final ScrollController _scrollController = ScrollController();

  // Basic Info Controllers
  final _nameController = TextEditingController();
  final _brandController = TextEditingController();
  final _skuController = TextEditingController();
  final _barcodeController = TextEditingController();
  final _hsnController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _locationController = TextEditingController();

  // Pricing Controllers
  final _mrpController = TextEditingController();
  final _sellingPriceController = TextEditingController(text: '0');
  final _costPriceController = TextEditingController(text: '0');
  final _discountPercentController = TextEditingController(text: '0');

  // Inventory Controllers
  final _openingStockController = TextEditingController(text: '10');
  final _reorderPointController = TextEditingController(text: '2');
  final _maxStockController = TextEditingController();

  // Dropdown & Toggle States
  String? _selectedCategory;
  String? _selectedUnit;
  double _selectedGstRate = 18.0;
  bool _buyPriceTaxInclusive = false;
  bool _trackStock = true;
  bool _visibleOnline = true;

  // Dynamic Tracking Modes
  bool _hasVariants = false;
  bool _batchTracking = false;
  bool _serialTracking = false;

  // Collections for dynamic sections
  List<ProductVariantModel> _variants = [];
  List<ProductBatchModel> _batches = [];
  List<ProductSerialModel> _serials = [];

  bool _isLoadingInitial = false;
  String? _generalError;

  bool get isEdit => widget.productId != null;

  @override
  void initState() {
    super.initState();
    if (isEdit) {
      _loadProductForEdit();
    } else {
      _skuController.text = 'SKU-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _brandController.dispose();
    _skuController.dispose();
    _barcodeController.dispose();
    _hsnController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    _mrpController.dispose();
    _sellingPriceController.dispose();
    _costPriceController.dispose();
    _discountPercentController.dispose();
    _openingStockController.dispose();
    _reorderPointController.dispose();
    _maxStockController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _loadProductForEdit() async {
    setState(() => _isLoadingInitial = true);
    final product = await ref.read(productDetailProvider(widget.productId!).future);
    if (product != null && mounted) {
      setState(() {
        _nameController.text = product.name;
        _brandController.text = product.brand;
        _skuController.text = product.sku;
        _barcodeController.text = product.barcode;
        _hsnController.text = product.hsnCode ?? '';
        _descriptionController.text = product.description ?? '';
        _locationController.text = product.location ?? '';

        _mrpController.text = product.mrp?.toStringAsFixed(0) ?? '';
        _sellingPriceController.text = product.sellingPrice.toStringAsFixed(0);
        _costPriceController.text = product.costPrice.toStringAsFixed(0);
        _discountPercentController.text = product.discountPercent.toStringAsFixed(0);

        _openingStockController.text = product.openingStock.toInt().toString();
        _reorderPointController.text = product.reorderPoint.toInt().toString();
        _maxStockController.text = product.maxStock?.toInt().toString() ?? '';

        _selectedCategory = product.categoryName;
        _selectedUnit = product.unitName;
        _selectedGstRate = product.gstRate;
        _buyPriceTaxInclusive = product.buyPriceTaxInclusive;
        _trackStock = product.trackStock;
        _visibleOnline = product.visibleOnline;

        _hasVariants = product.hasVariants;
        _batchTracking = product.batchTracking;
        _serialTracking = product.serialTracking;

        _variants = List.from(product.variants);
        _batches = List.from(product.batches);
        _serials = List.from(product.serials);
        _isLoadingInitial = false;
      });

      if (widget.section != null) {
        Future.delayed(const Duration(milliseconds: 450), () {
          if (_scrollController.hasClients && mounted) {
            double target = _scrollController.position.maxScrollExtent;
            if (widget.section == 'variants') {
              target = math.min(600.0, target);
            }
            _scrollController.animateTo(
              target,
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOut,
            );
          }
        });
      }
    } else {
      if (mounted) setState(() => _isLoadingInitial = false);
    }
  }

  void _scanBarcode() async {
    final code = await BarcodeScannerSheet.show(context);
    if (code != null && code.isNotEmpty) {
      setState(() {
        _barcodeController.text = code;
      });
    }
  }

  void _generateSku() {
    final trimmed = _brandController.text.trim();
    final prefix = trimmed.isNotEmpty
        ? trimmed.substring(0, trimmed.length.clamp(0, 3)).toUpperCase()
        : 'PRD';
    final rand = DateTime.now().millisecondsSinceEpoch.toString().substring(8);
    setState(() {
      _skuController.text = '$prefix-$rand';
    });
  }

  void _submit() async {
    setState(() => _generalError = null);

    // Form field validations
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final name = _nameController.text.trim();
    final sellingPrice = double.tryParse(_sellingPriceController.text.trim()) ?? 0;
    final costPrice = double.tryParse(_costPriceController.text.trim()) ?? 0;
    final mrp = double.tryParse(_mrpController.text.trim());
    final discountPercent = double.tryParse(_discountPercentController.text.trim()) ?? 0;
    final openingStock = double.tryParse(_openingStockController.text.trim()) ?? 0;
    final reorderPoint = double.tryParse(_reorderPointController.text.trim()) ?? 1;
    final maxStock = double.tryParse(_maxStockController.text.trim());

    // Rule 2 validation: Selling price <= MRP
    final mrpViolation = PricingCalculator.validateSellingPriceVsMrp(mrp, sellingPrice);
    if (mrpViolation != null) {
      setState(() => _generalError = mrpViolation);
      return;
    }

    // SKU Availability Check
    final isSkuOk = await ref
        .read(productActionControllerProvider.notifier)
        .isSkuAvailable(_skuController.text.trim(), excludeProductId: widget.productId);
    if (!isSkuOk) {
      setState(() => _generalError = 'Product SKU "${_skuController.text}" is already taken');
      return;
    }

    // Requirement 4: Variant combinations validation
    if (_hasVariants) {
      if (_variants.isEmpty) {
        setState(() => _generalError = 'Please generate at least one variant combination');
        return;
      }
      final variantSkus = <String>{};
      for (final v in _variants) {
        if (v.sku.trim().isEmpty) {
          setState(() => _generalError = 'All variants must have a valid SKU');
          return;
        }
        if (variantSkus.contains(v.sku.trim().toLowerCase())) {
          setState(() => _generalError = 'Duplicate variant SKU detected: ${v.sku}');
          return;
        }
        variantSkus.add(v.sku.trim().toLowerCase());
      }
    }

    // Requirement 5: Serial number count must match opening stock
    if (_serialTracking && _trackStock) {
      if (_serials.length != openingStock.toInt()) {
        setState(() => _generalError =
            'Serial number count (${_serials.length}) must strictly match opening stock (${openingStock.toInt()})');
        return;
      }
    }

    // Requirement 6: Batch date validation
    if (_batchTracking && _trackStock && _batches.isNotEmpty) {
      for (final b in _batches) {
        if (!b.expDate.isAfter(b.mfgDate)) {
          setState(() => _generalError =
              'Batch "${b.batchNumber}" has Expiry Date on or before Manufacturing Date');
          return;
        }
      }
    }

    // Build Product Model
    final product = ProductModel(
      id: widget.productId ?? '',
      name: name,
      brand: _brandController.text.trim().isNotEmpty ? _brandController.text.trim() : 'Generic',
      categoryId: 'cat-${_selectedCategory?.toLowerCase().replaceAll(' ', '-') ?? 'misc'}',
      categoryName: _selectedCategory ?? 'General',
      unitId: 'unit-${_selectedUnit?.toLowerCase() ?? 'pcs'}',
      unitName: _selectedUnit ?? 'Pieces',
      description: _descriptionController.text.trim().isNotEmpty
          ? _descriptionController.text.trim()
          : null,
      barcode: _barcodeController.text.trim(),
      sku: _skuController.text.trim(),
      hsnCode: _hsnController.text.trim().isNotEmpty ? _hsnController.text.trim() : null,
      mrp: mrp,
      sellingPrice: sellingPrice,
      costPrice: costPrice,
      buyPriceTaxInclusive: _buyPriceTaxInclusive,
      gstRate: _selectedGstRate,
      discountPercent: discountPercent,
      trackStock: _trackStock,
      openingStock: openingStock,
      currentStock: openingStock,
      reorderPoint: reorderPoint,
      maxStock: maxStock,
      location: _locationController.text.trim().isNotEmpty ? _locationController.text.trim() : null,
      visibleOnline: _visibleOnline,
      hasVariants: _hasVariants,
      batchTracking: _batchTracking,
      serialTracking: _serialTracking,
      variants: _hasVariants ? _variants : const [],
      batches: _batchTracking ? _batches : const [],
      serials: _serialTracking ? _serials : const [],
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    final saved = await ref
        .read(productActionControllerProvider.notifier)
        .saveProduct(product, isEdit: isEdit);

    if (saved != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isEdit ? 'Product updated' : 'Product created'),
          backgroundColor: AppColors.primary,
        ),
      );
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingInitial) {
      return Scaffold(
        appBar: AppBar(title: Text(isEdit ? 'Edit Product' : 'Add New Product')),
        body: const Center(child: AppLoadingIndicator()),
      );
    }

    final categoriesAsync = ref.watch(productCategoriesProvider);
    final unitsAsync = ref.watch(productUnitsProvider);
    final actionState = ref.watch(productActionControllerProvider);

    final categories = categoriesAsync.value ?? ['Groceries', 'Apparel', 'Electronics'];
    if (_selectedCategory == null && categories.isNotEmpty) {
      _selectedCategory = categories.first;
    }

    final units = unitsAsync.value ?? ['Pieces', 'Box', 'Kg', 'Packet (500g)'];
    if (_selectedUnit == null && units.isNotEmpty) {
      _selectedUnit = units.first;
    }

    final currentSp = double.tryParse(_sellingPriceController.text) ?? 0.0;
    final currentCost = double.tryParse(_costPriceController.text) ?? 0.0;
    final currentMrp = double.tryParse(_mrpController.text);
    final currentDisc = double.tryParse(_discountPercentController.text) ?? 0.0;
    final currentOpeningStock = double.tryParse(_openingStockController.text) ?? 0.0;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(isEdit ? 'Edit Product' : 'Add New Product'),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.surface,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: AppButton(
                  text: 'Cancel',
                  variant: ButtonVariant.outline,
                  onPressed: () => context.pop(),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                flex: 2,
                child: AppButton(
                  text: isEdit ? 'Update Product' : 'Save Product',
                  variant: ButtonVariant.primary,
                  isLoading: actionState.isLoading,
                  onPressed: _submit,
                ),
              ),
            ],
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          controller: _scrollController,
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            // General Validation Error Banner
            if (_generalError != null) ...[
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  border: Border.all(color: AppColors.error),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: AppColors.error, size: 20),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        _generalError!,
                        style: AppTypography.captionBold.copyWith(color: AppColors.error),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],

            // Section 1: Basic Information
            _buildSectionCard(
              title: '1. Basic Information',
              icon: Icons.info_outline,
              children: [
                AppTextField(
                  controller: _nameController,
                  label: 'Product Title *',
                  hint: 'e.g. Tata Sampann Organic Turmeric Powder',
                  validator: (val) {
                    if (val == null || val.trim().length < 2) {
                      return 'Product name is required (min 2 chars)';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextField(
                  controller: _brandController,
                  label: 'Brand',
                  hint: 'e.g. Tata Sampann',
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: _selectedCategory,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Category *'),
                  items: categories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (val) => setState(() => _selectedCategory = val),
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: _selectedUnit,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Selling Unit *'),
                  items: units
                      .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                      .toList(),
                  onChanged: (val) => setState(() => _selectedUnit = val),
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextField(
                  controller: _locationController,
                  label: 'Rack / Shelf Location',
                  hint: 'e.g. Aisle 2 - Shelf B',
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextField(
                  controller: _descriptionController,
                  label: 'Description',
                  hint: 'Detailed product notes and specifications...',
                  maxLines: 2,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // Section 2: Identifiers & Tracking Mode Switches
            _buildSectionCard(
              title: '2. Identifiers & Tracking Modes',
              icon: Icons.qr_code,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _skuController,
                        label: 'Product SKU *',
                        hint: 'e.g. TAT-TURM-500',
                        validator: (val) =>
                            val == null || val.trim().isEmpty ? 'SKU is required' : null,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: IconButton(
                        icon: const Icon(Icons.refresh, color: AppColors.primary),
                        tooltip: 'Generate SKU',
                        onPressed: _generateSku,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _barcodeController,
                        label: 'Barcode / UPC / EAN',
                        hint: 'e.g. 8901030891234',
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: IconButton(
                        icon: const Icon(Icons.qr_code_scanner, color: AppColors.primary),
                        tooltip: 'Scan Barcode',
                        onPressed: _scanBarcode,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                const Divider(),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Enable Tracking Modes:',
                  style: AppTypography.captionBold.copyWith(color: AppColors.primaryDark),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Track Inventory Stock', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Untick for services, labor or made-to-order items',
                      style: TextStyle(fontSize: 11)),
                  value: _trackStock,
                  activeThumbColor: AppColors.primary,
                  onChanged: (val) => setState(() => _trackStock = val),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Has Variants (Size, Color, Storage)',
                      style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Generates independent SKUs and combinations',
                      style: TextStyle(fontSize: 11)),
                  value: _hasVariants,
                  activeThumbColor: AppColors.primary,
                  onChanged: (val) => setState(() => _hasVariants = val),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Batch Tracking & Expiry Dates',
                      style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Track shelf life, FIFO and expiry alerts',
                      style: TextStyle(fontSize: 11)),
                  value: _batchTracking,
                  activeThumbColor: AppColors.primary,
                  onChanged: (val) => setState(() => _batchTracking = val),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Serial Number / IMEI Tracking',
                      style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Track each individual unit with a unique serial',
                      style: TextStyle(fontSize: 11)),
                  value: _serialTracking,
                  activeThumbColor: AppColors.primary,
                  onChanged: (val) => setState(() => _serialTracking = val),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // Dynamic Section: Variants Manager (Requirement 2 & 4)
            if (_hasVariants) ...[
              _buildSectionCard(
                title: 'Variant Combinations & Matrix',
                icon: Icons.style_outlined,
                children: [
                  VariantManagerView(
                    baseSku: _skuController.text,
                    defaultSellingPrice: currentSp,
                    defaultCostPrice: currentCost,
                    defaultMrp: currentMrp,
                    initialVariants: _variants,
                    onVariantsChanged: (v) => setState(() => _variants = v),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
            ],

            // Dynamic Section: Batch Tracking (Requirement 2 & 6)
            if (_batchTracking && _trackStock) ...[
              _buildSectionCard(
                title: 'Batches & Expiry Dates',
                icon: Icons.date_range,
                children: [
                  BatchManagerView(
                    initialBatches: _batches,
                    defaultCostPrice: currentCost,
                    onBatchesChanged: (b) => setState(() => _batches = b),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
            ],

            // Dynamic Section: Serial Tracking (Requirement 2 & 5)
            if (_serialTracking && _trackStock) ...[
              _buildSectionCard(
                title: 'Unit Serials / IMEIs',
                icon: Icons.qr_code_scanner,
                children: [
                  SerialTrackerView(
                    openingStock: currentOpeningStock,
                    initialSerials: _serials,
                    onSerialsChanged: (s) => setState(() => _serials = s),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
            ],

            // Section 3: Pricing, GST & Taxes (Requirement 1)
            _buildSectionCard(
              title: '3. Pricing & Taxes (GST Inclusive Engine)',
              icon: Icons.currency_rupee,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _sellingPriceController,
                        label: 'Selling Price (₹) *',
                        hint: 'Inclusive of GST',
                        keyboardType: TextInputType.number,
                        validator: (val) {
                          final sp = double.tryParse(val ?? '');
                          if (sp == null || sp <= 0) {
                            return 'Selling price must be > 0';
                          }
                          return null;
                        },
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: AppTextField(
                        controller: _mrpController,
                        label: 'MRP (₹)',
                        hint: 'Maximum Retail Price',
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _costPriceController,
                        label: 'Buy / Cost Price (₹)',
                        hint: 'Vendor purchase cost',
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: DropdownButtonFormField<double>(
                        initialValue: _selectedGstRate,
                        decoration: const InputDecoration(labelText: 'GST Rate *'),
                        items: const [
                          DropdownMenuItem(value: 0.0, child: Text('0% (Exempt)')),
                          DropdownMenuItem(value: 5.0, child: Text('5% (Groceries/Apparel)')),
                          DropdownMenuItem(value: 12.0, child: Text('12% (Standard Low)')),
                          DropdownMenuItem(value: 18.0, child: Text('18% (Standard)')),
                          DropdownMenuItem(value: 28.0, child: Text('28% (Luxury/Auto)')),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedGstRate = val);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _discountPercentController,
                        label: 'Product Offer (%)',
                        hint: '0 - 99.99%',
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: AppTextField(
                        controller: _hsnController,
                        label: 'HSN / SAC Code',
                        hint: 'e.g. 091030',
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Buy Price is GST-Inclusive', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Extract pre-tax base cost for margin calculation',
                      style: TextStyle(fontSize: 11)),
                  value: _buyPriceTaxInclusive,
                  activeThumbColor: AppColors.primary,
                  onChanged: (val) => setState(() => _buyPriceTaxInclusive = val),
                ),
                const SizedBox(height: AppSpacing.xs),
                // Live interactive pricing breakdown card
                PricingCalculatorCard(
                  sellingPrice: currentSp,
                  mrp: currentMrp,
                  costPrice: currentCost,
                  gstRate: _selectedGstRate,
                  costGstInclusive: _buyPriceTaxInclusive,
                  discountPercent: currentDisc,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // Section 4: Inventory Thresholds & Digital Store
            _buildSectionCard(
              title: '4. Inventory Thresholds & Visibility',
              icon: Icons.inventory_outlined,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _openingStockController,
                        label: 'Opening Stock *',
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: AppTextField(
                        controller: _reorderPointController,
                        label: 'Reorder Point (Min)',
                        hint: 'Alert threshold',
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                AppTextField(
                  controller: _maxStockController,
                  label: 'Maximum Stock Capacity',
                  hint: 'Optional storage limit',
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: AppSpacing.xs),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Visible in Digital Storefront',
                      style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Show item to customers on digital ordering app',
                      style: TextStyle(fontSize: 11)),
                  value: _visibleOnline,
                  activeThumbColor: AppColors.primary,
                  onChanged: (val) => setState(() => _visibleOnline = val),
                ),
              ],
            ),
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: AppColors.primary),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.titleMedium.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(),
          const SizedBox(height: AppSpacing.xs),
          ...children,
        ],
      ),
    );
  }
}
