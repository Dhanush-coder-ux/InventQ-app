import 'package:mobile_app/core/notifications/toast_service.dart';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../settings/data/models/settings_model.dart';
import '../../../settings/data/providers/settings_providers.dart';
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
  final _sellingPriceController = TextEditingController();
  final _costPriceController = TextEditingController();
  final _discountPercentController = TextEditingController(text: '0');
  final _discountAmountController = TextEditingController();

  // Inventory Controllers
  final _openingStockController = TextEditingController(text: '0');
  final _reorderPointController = TextEditingController(text: '2');
  final _maxStockController = TextEditingController();

  // Dropdown & Toggle States
  String? _selectedCategory;
  String? _selectedUnit;
  double _selectedGstRate = 18.0;
  String _discountType = 'percent';
  DateTime? _offerValidUntil;
  bool _buyPriceTaxInclusive = false;
  bool _trackStock = true;
  String _notTrackedType = 'UNLIMITED';
  bool _visibleOnline = false;

  // Dynamic Tracking Modes
  bool _hasVariants = false;
  bool _batchTracking = false;
  bool _serialTracking = false;

  // Collections & Media
  List<ProductVariantModel> _variants = [];
  List<ProductBatchModel> _batches = [];
  List<ProductSerialModel> _serials = [];
  List<String> _existingImages = [];
  final List<String> _deletedExistingImages = [];
  final List<String> _pickedImagePaths = [];

  // Custom fields
  List<CustomFieldDefinition> _customFieldDefs = const [];
  final Map<String, String> _customFieldValues = {};
  final Map<String, TextEditingController> _cfControllers = {};

  double? _existingOnlineSellingPrice;
  String? _originalName;
  bool _isLoadingInitial = false;

  bool get isEdit => widget.productId != null;

  static String _fmtNum(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadCustomFieldDefinitions);
    if (isEdit) {
      _loadProductForEdit();
    } else {
      _skuController.text = 'SKU-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
      Future.microtask(() {
        if (!mounted) return;
        final gst = ref.read(gstConfigProvider).valueOrNull;
        if (gst != null) {
          const validSlabs = [0.0, 5.0, 12.0, 18.0, 28.0];
          final nextRate = gst.isGstRegistered
              ? (validSlabs.contains(gst.defaultGstRate) ? gst.defaultGstRate : 18.0)
              : 0.0;
          setState(() => _selectedGstRate = nextRate);
        }
      });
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
    _discountAmountController.dispose();
    _openingStockController.dispose();
    _reorderPointController.dispose();
    _maxStockController.dispose();
    for (final c in _cfControllers.values) {
      c.dispose();
    }
    _cfControllers.clear();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadCustomFieldDefinitions() async {
    try {
      final defs = await ref
          .read(settingsRepositoryProvider)
          .getCustomFields(CustomFieldScope.product);
      if (!mounted) return;
      setState(() => _customFieldDefs = defs);
    } catch (_) {}
  }

  TextEditingController _cfControllerFor(CustomFieldDefinition def) {
    return _cfControllers.putIfAbsent(def.id, () {
      final val = _customFieldValues[def.id] ?? def.defaultValue;
      return TextEditingController(text: val);
    });
  }

  void _loadProductForEdit() async {
    setState(() => _isLoadingInitial = true);
    final product = await ref.read(productDetailProvider(widget.productId!).future);
    if (product != null && mounted) {
      setState(() {
        _originalName = product.name;
        _existingOnlineSellingPrice = product.onlineSellingPrice;
        _nameController.text = product.name;
        _brandController.text = product.brand;
        _skuController.text = product.sku;
        _barcodeController.text = product.barcode;
        _hsnController.text = product.hsnCode ?? '';
        _descriptionController.text = product.description ?? '';
        _locationController.text = product.location ?? '';

        _mrpController.text = product.mrp != null ? _fmtNum(product.mrp!) : '';
        _sellingPriceController.text = _fmtNum(product.sellingPrice);
        _costPriceController.text = _fmtNum(product.costPrice);
        _discountType = product.discountType;
        _discountPercentController.text = _fmtNum(product.discountPercent);
        _discountAmountController.text = _fmtNum(product.discountAmount);
        _offerValidUntil = product.offerValidUntil;

        _openingStockController.text =
            (!product.trackStock && (product.notTrackedType ?? '').toUpperCase() == 'LIMITED')
                ? _fmtNum(product.currentStock)
                : product.openingStock.toInt().toString();
        _reorderPointController.text = product.reorderPoint.toInt().toString();
        _maxStockController.text = product.maxStock?.toInt().toString() ?? '';

        _selectedCategory = product.categoryName;
        _selectedUnit = product.unitName;
        _selectedGstRate = product.gstRate;
        _buyPriceTaxInclusive = product.buyPriceTaxInclusive;
        _trackStock = product.trackStock;
        _notTrackedType = (product.notTrackedType ?? 'UNLIMITED').toUpperCase();
        _visibleOnline = product.visibleOnline;

        _hasVariants = product.hasVariants;
        _batchTracking = product.batchTracking;
        _serialTracking = product.serialTracking;

        _variants = List.from(product.variants);
        _batches = List.from(product.batches);
        _serials = List.from(product.serials);
        _existingImages = List.from(product.imageUrls);
        _customFieldValues
          ..clear()
          ..addAll(product.customFieldValues);
        for (final entry in _cfControllers.entries) {
          entry.value.text = _customFieldValues[entry.key] ?? '';
        }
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

  Future<void> _pickImages({ImageSource source = ImageSource.gallery}) async {
    final remaining = 3 - (_existingImages.length + _pickedImagePaths.length);
    if (remaining <= 0) return;
    try {
      final picker = ImagePicker();
      if (source == ImageSource.camera) {
        final file = await picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 85,
          maxWidth: 1600,
        );
        if (file == null || !mounted) return;
        setState(() {
          if (!_pickedImagePaths.contains(file.path)) {
            _pickedImagePaths.add(file.path);
          }
        });
        return;
      }

      if (remaining == 1) {
        final file = await picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: 85,
          maxWidth: 1600,
        );
        if (file == null || !mounted) return;
        setState(() {
          if (!_pickedImagePaths.contains(file.path)) {
            _pickedImagePaths.add(file.path);
          }
        });
        return;
      }

      final files = await picker.pickMultiImage(
        imageQuality: 85,
        maxWidth: 1600,
        limit: remaining,
      );
      if (files.isEmpty || !mounted) return;
      setState(() {
        for (final f in files.take(remaining)) {
          if (!_pickedImagePaths.contains(f.path)) {
            _pickedImagePaths.add(f.path);
          }
        }
      });
    } catch (e) {
      if (!mounted) return;
      ToastService.error('Could not pick image: $e');
    }
  }

  Future<void> _pickOfferDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _offerValidUntil ?? DateTime.now().add(const Duration(days: 7)),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _offerValidUntil = picked);
    }
  }

  Future<void> _quickCreateCategory() async {
    final ctrl = TextEditingController();
    try {
      final createdName = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Create New Category'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Category Name *',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final text = ctrl.text.trim();
                if (text.isNotEmpty) Navigator.of(ctx).pop(text);
              },
              child: const Text('Create'),
            ),
          ],
        ),
      );
      if (createdName == null || !mounted) return;
      await ref
          .read(settingsRepositoryProvider)
          .createCategoryItem(name: createdName);
      ref.invalidate(productCategoriesProvider);
      ref.invalidate(categoryItemsProvider);
      setState(() => _selectedCategory = createdName);
    } catch (e) {
      if (mounted) {
        ToastService.error('Failed to create category: $e');
      }
    } finally {
      ctrl.dispose();
    }
  }

  Future<void> _quickCreateUnit() async {
    final nameCtrl = TextEditingController();
    final shortCtrl = TextEditingController();
    try {
      final createdName = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Create New Unit'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Unit Name *',
                  hintText: 'e.g. Bottle',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: shortCtrl,
                decoration: const InputDecoration(
                  labelText: 'Short Name',
                  hintText: 'e.g. btl',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final text = nameCtrl.text.trim();
                if (text.isNotEmpty) Navigator.of(ctx).pop(text);
              },
              child: const Text('Create'),
            ),
          ],
        ),
      );
      if (createdName == null || !mounted) return;
      await ref.read(settingsRepositoryProvider).createUnitItem(
            name: createdName,
            shortName: shortCtrl.text.trim().isEmpty
                ? createdName
                : shortCtrl.text.trim(),
          );
      ref.invalidate(productUnitsProvider);
      ref.invalidate(unitItemsProvider);
      setState(() => _selectedUnit = createdName);
    } catch (e) {
      if (mounted) {
        ToastService.error('Failed to create unit: $e');
      }
    } finally {
      nameCtrl.dispose();
      shortCtrl.dispose();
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
    // Form field validations
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final name = _nameController.text.trim();
    final sellingPrice = _hasVariants ? 0.0 : double.tryParse(_sellingPriceController.text.trim()) ?? 0;
    final costPrice = _hasVariants ? 0.0 : double.tryParse(_costPriceController.text.trim()) ?? 0;
    final mrp = _hasVariants ? null : double.tryParse(_mrpController.text.trim());
    final discountPercent = double.tryParse(_discountPercentController.text.trim()) ?? 0;
    final discountAmount = double.tryParse(_discountAmountController.text.trim()) ?? 0;
    final openingStock = _hasVariants ? 0.0 : double.tryParse(_openingStockController.text.trim()) ?? 0;
    final reorderPoint = _hasVariants ? 1.0 : double.tryParse(_reorderPointController.text.trim()) ?? 1;
    final maxStock = _hasVariants ? null : double.tryParse(_maxStockController.text.trim());

    if (_selectedCategory == null || _selectedCategory!.trim().isEmpty) {
      ToastService.warning('Please select a product category');
      return;
    }
    if (_selectedUnit == null || _selectedUnit!.trim().isEmpty) {
      ToastService.warning('Please select a selling unit');
      return;
    }

    if (_visibleOnline && (_existingImages.length + _pickedImagePaths.length == 0)) {
      ToastService.warning('At least 1 product image is required before making a product visible in your Digital Store.');
      return;
    }

    // Purchase tracking OFF rules (matches React ProductForm.tsx)
    if (!_trackStock) {
      if (!_hasVariants) {
        if (sellingPrice <= 0) {
          ToastService.error('Sell price is required when purchase tracking is turned off.');
          return;
        }
        if (costPrice <= 0) {
          ToastService.error('Cost to make (buy price) is required when purchase tracking is turned off.');
          return;
        }
        if (_notTrackedType == 'LIMITED') {
          final parsedQty = double.tryParse(_openingStockController.text.trim());
          if (parsedQty == null || parsedQty < 0) {
            ToastService.error('Stock quantity (0 or more) is required for Limited mode.');
            return;
          }
        }
      } else {
        for (final v in _variants) {
          if (v.sellingPrice <= 0 || v.costPrice <= 0) {
            ToastService.error('Sell price and buy price are required for all variants when purchase tracking is turned off.');
            return;
          }
          if (_notTrackedType == 'LIMITED' && v.stock < 0) {
            ToastService.error('Stock quantity (0 or more) is required for all variants when Limited mode is selected.');
            return;
          }
        }
      }
    }

    // Rule 2 validation: Selling price <= MRP
    final mrpViolation = PricingCalculator.validateSellingPriceVsMrp(mrp, sellingPrice);
    if (mrpViolation != null) {
      ToastService.warning(mrpViolation);
      return;
    }

    // Product Name Duplicate Check (on create or rename)
    if (!isEdit || name.toLowerCase() != (_originalName ?? '').trim().toLowerCase()) {
      final isNameOk = await ref
          .read(productActionControllerProvider.notifier)
          .isNameAvailable(name);
      if (!isNameOk) {
        ToastService.warning('A product named "$name" already exists in this store');
        return;
      }
    }

    // SKU Availability Check
    final isSkuOk = await ref
        .read(productActionControllerProvider.notifier)
        .isSkuAvailable(_skuController.text.trim(), excludeProductId: widget.productId);
    if (!isSkuOk) {
      ToastService.warning('Product SKU "${_skuController.text}" is already taken');
      return;
    }

    // Variant combinations validation
    if (_hasVariants) {
      if (_variants.isEmpty) {
        ToastService.warning('Please generate at least one variant combination');
        return;
      }
      final variantSkus = <String>{};
      for (final v in _variants) {
        final priceError = PricingCalculator.validateSellingPriceVsMrp(v.mrp, v.sellingPrice);
        if (priceError != null) {
          ToastService.warning('${v.displayName}: $priceError');
          return;
        }
        if (v.sku.trim().isEmpty) {
          ToastService.warning('All variants must have a valid SKU');
          return;
        }
        if (variantSkus.contains(v.sku.trim().toLowerCase())) {
          ToastService.warning('Duplicate variant SKU detected: ${v.sku}');
          return;
        }
        variantSkus.add(v.sku.trim().toLowerCase());
      }
    }

    // Serial count must match positive opening stock
    if (_serialTracking && _trackStock && openingStock > 0) {
      if (_serials.length != openingStock.toInt()) {
        ToastService.warning('Serial number count (${_serials.length}) must strictly match opening stock (${openingStock.toInt()})');
        return;
      }
    }

    // Batch date validation
    if (!_hasVariants && _batchTracking && _trackStock && _batches.isNotEmpty) {
      for (final b in _batches) {
        if (!b.expDate.isAfter(b.mfgDate)) {
          ToastService.warning('Batch "${b.batchNumber}" has Expiry Date on or before Manufacturing Date');
          return;
        }
      }
    }

    // Resolve category ID and validate required custom fields for selected category
    final categoryItems = ref.read(categoryItemsProvider).valueOrNull ?? const [];
    final unitItems = ref.read(unitItemsProvider).valueOrNull ?? const [];
    final matchedCat = categoryItems.cast<CatalogCategoryItem?>().firstWhere(
          (c) => c?.name.trim().toLowerCase() == _selectedCategory!.trim().toLowerCase(),
          orElse: () => null,
        );
    final matchedUnit = unitItems.cast<CatalogUnitItem?>().firstWhere(
          (u) => u?.name.trim().toLowerCase() == _selectedUnit!.trim().toLowerCase(),
          orElse: () => null,
        );
    final resolvedCatId = matchedCat?.id ??
        'cat-${_selectedCategory!.toLowerCase().replaceAll(' ', '-')}';
    final resolvedUnitId = matchedUnit?.id ??
        'unit-${_selectedUnit!.toLowerCase()}';

    final activeCfDefs = _customFieldDefs
        .where((f) =>
            f.categoryId == null ||
            f.categoryId!.isEmpty ||
            f.categoryId == resolvedCatId)
        .toList();
    final payloadCustomFields = <String, String>{};
    for (final def in activeCfDefs) {
      final raw = def.type == 'boolean'
          ? (_customFieldValues[def.id] ??
              (def.defaultValue.isNotEmpty ? def.defaultValue : 'false'))
          : (_cfControllers[def.id]?.text ??
                  _customFieldValues[def.id] ??
                  def.defaultValue)
              .trim();
      if (def.required && raw.isEmpty) {
        ToastService.warning('Required attribute "${def.labelName}" cannot be empty');
        return;
      }
      if (raw.isNotEmpty || def.type == 'boolean') {
        payloadCustomFields[def.id] = raw;
      }
    }

    final notifier = ref.read(productActionControllerProvider.notifier);

    // Edit mode: delete removed images & upload newly selected images BEFORE update
    if (isEdit && widget.productId != null) {
      if (_deletedExistingImages.isNotEmpty) {
        try {
          await notifier.deleteProductImages(
            widget.productId!,
            List<String>.from(_deletedExistingImages),
          );
          _deletedExistingImages.clear();
        } catch (e) {
          if (!mounted) return;
          ToastService.error('Failed to remove deleted product image(s): $e');
          return;
        }
      }
      if (_pickedImagePaths.isNotEmpty) {
        try {
          final uploaded = await notifier.uploadProductImages(
            widget.productId!,
            List<String>.from(_pickedImagePaths),
          );
          if (uploaded.isNotEmpty) {
            final merged = <String>{..._existingImages, ...uploaded}.toList();
            _existingImages = merged.take(3).toList();
          }
          _pickedImagePaths.clear();
        } catch (e) {
          if (!mounted) return;
          ToastService.error('Failed to upload product image(s): $e');
          return;
        }
      }
    }

    // Build Product Model
    final product = ProductModel(
      id: widget.productId ?? '',
      name: name,
      brand: _brandController.text.trim().isNotEmpty ? _brandController.text.trim() : 'Generic',
      categoryId: resolvedCatId,
      categoryName: _selectedCategory!,
      unitId: resolvedUnitId,
      unitName: _selectedUnit!,
      description: _descriptionController.text.trim().isNotEmpty
          ? _descriptionController.text.trim()
          : null,
      barcode: _barcodeController.text.trim(),
      sku: _skuController.text.trim(),
      hsnCode: _hsnController.text.trim().isNotEmpty ? _hsnController.text.trim() : null,
      mrp: mrp,
      sellingPrice: sellingPrice,
      onlineSellingPrice: _existingOnlineSellingPrice,
      costPrice: costPrice,
      buyPriceTaxInclusive: _buyPriceTaxInclusive,
      gstRate: _selectedGstRate,
      discountType: _discountType,
      discountPercent: !_hasVariants && _discountType == 'percent' ? discountPercent : 0.0,
      discountAmount: !_hasVariants && _discountType == 'price' ? discountAmount : 0.0,
      offerValidUntil: _offerValidUntil,
      trackStock: _trackStock,
      notTrackedType: _trackStock ? null : _notTrackedType,
      openingStock: openingStock,
      currentStock: openingStock,
      reorderPoint: reorderPoint,
      maxStock: maxStock,
      location: !_hasVariants && _locationController.text.trim().isNotEmpty ? _locationController.text.trim() : null,
      visibleOnline: _visibleOnline,
      hasVariants: _hasVariants,
      batchTracking: _batchTracking,
      serialTracking: _serialTracking,
      variants: _hasVariants ? _variants : const [],
      batches: !_hasVariants && _batchTracking ? _batches : const [],
      serials: !_hasVariants && _serialTracking ? _serials : const [],
      imageUrls: _existingImages,
      customFieldValues: payloadCustomFields,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    final saved = await notifier.saveProduct(product, isEdit: isEdit);

    if (saved != null && mounted) {
      final warnings = <String>[];
      if (!isEdit && _pickedImagePaths.isNotEmpty) {
        try {
          await notifier.uploadProductImages(
            saved.id,
            List<String>.from(_pickedImagePaths),
          );
          _pickedImagePaths.clear();
        } catch (e) {
          warnings.add('image upload failed: $e');
        }
      }
      if (payloadCustomFields.isNotEmpty) {
        try {
          await notifier.saveCustomFieldValues(saved.id, payloadCustomFields);
        } catch (e) {
          warnings.add('custom fields were not saved: $e');
        }
      }
      if (!mounted) return;
      ToastService.show(warnings.isEmpty ? (isEdit ? 'Product updated' : 'Product created') : 'Product saved, but ${warnings.join('. ')}', type: warnings.isEmpty ? ToastType.success : ToastType.warning);
      context.pop();
    } else if (mounted) {
      final err = ref.read(productActionControllerProvider).errorMessage;
      if (err != null) ToastService.error(err);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(settingsDataVersionProvider, (_, _) {
      _loadCustomFieldDefinitions();
    });
    if (_isLoadingInitial) {
      return Scaffold(
        appBar: AppBar(title: Text(isEdit ? 'Edit Product' : 'Add New Product')),
        body: const Center(child: AppLoadingIndicator()),
      );
    }

    final categoriesAsync = ref.watch(productCategoriesProvider);
    final unitsAsync = ref.watch(productUnitsProvider);
    final categoryItemsAsync = ref.watch(categoryItemsProvider);
    final actionState = ref.watch(productActionControllerProvider);

    final categories = <String>{
      ...?categoriesAsync.valueOrNull,
      if (_selectedCategory != null && _selectedCategory!.isNotEmpty)
        _selectedCategory!,
    }.toList();
    if (_selectedCategory == null && categories.isNotEmpty) {
      _selectedCategory = categories.first;
    }

    final units = <String>{
      ...?unitsAsync.valueOrNull,
      if (_selectedUnit != null && _selectedUnit!.isNotEmpty) _selectedUnit!,
    }.toList();
    if (_selectedUnit == null && units.isNotEmpty) {
      _selectedUnit = units.first;
    }

    final matchedCat = (categoryItemsAsync.valueOrNull ?? const [])
        .cast<CatalogCategoryItem?>()
        .firstWhere(
          (c) =>
              _selectedCategory != null &&
              c?.name.trim().toLowerCase() == _selectedCategory!.trim().toLowerCase(),
          orElse: () => null,
        );
    final applicableCfDefs = _customFieldDefs
        .where(
          (f) =>
              f.categoryId == null ||
              f.categoryId!.isEmpty ||
              (matchedCat != null && f.categoryId == matchedCat.id),
        )
        .toList();

    final currentSp = double.tryParse(_sellingPriceController.text) ?? 0.0;
    final currentCost = double.tryParse(_costPriceController.text) ?? 0.0;
    final currentMrp = double.tryParse(_mrpController.text);
    final currentDisc = double.tryParse(_discountPercentController.text) ?? 0.0;
    final currentDiscAmt = double.tryParse(_discountAmountController.text) ?? 0.0;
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
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: categories.contains(_selectedCategory)
                            ? _selectedCategory
                            : (categories.isNotEmpty ? categories.first : null),
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Category *'),
                        items: categories
                            .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                            .toList(),
                        onChanged: (val) => setState(() => _selectedCategory = val),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'New Category',
                      onPressed: _quickCreateCategory,
                      icon: const Icon(Icons.add_circle_outline, color: AppColors.primary),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: units.contains(_selectedUnit)
                            ? _selectedUnit
                            : (units.isNotEmpty ? units.first : null),
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Selling Unit *'),
                        items: units
                            .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                            .toList(),
                        onChanged: (val) => setState(() => _selectedUnit = val),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'New Unit',
                      onPressed: _quickCreateUnit,
                      icon: const Icon(Icons.add_circle_outline, color: AppColors.primary),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                if (!_hasVariants) AppTextField(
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
                  title: const Text('Purchase Tracking', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Untick for services, labor or made-to-order items',
                      style: TextStyle(fontSize: 11)),
                  value: _trackStock,
                  activeThumbColor: AppColors.primary,
                  onChanged: (val) => setState(() {
                    _trackStock = val;
                    if (!val && _notTrackedType.isEmpty) {
                      _notTrackedType = 'UNLIMITED';
                    }
                  }),
                ),
                if (!_trackStock) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Non-Tracked Stock Mode',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ChoiceChip(
                                label: const Text('Unlimited'),
                                selected: _notTrackedType == 'UNLIMITED',
                                onSelected: (_) => setState(
                                  () => _notTrackedType = 'UNLIMITED',
                                ),
                              ),
                              ChoiceChip(
                                label: const Text('Limited'),
                                selected: _notTrackedType == 'LIMITED',
                                onSelected: (_) => setState(
                                  () => _notTrackedType = 'LIMITED',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _notTrackedType == 'LIMITED'
                                ? 'Fixed available quantity — enter stock quantity below (or per variant).'
                                : 'Always available — no stock quantity limit.',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          if (_notTrackedType == 'LIMITED' && !_hasVariants) ...[
                            const SizedBox(height: 10),
                            AppTextField(
                              controller: _openingStockController,
                              label: 'Available Quantity *',
                              hint: 'e.g. 25',
                              keyboardType: const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              validator: (v) {
                                if (!_trackStock &&
                                    _notTrackedType == 'LIMITED' &&
                                    !_hasVariants) {
                                  final parsed = double.tryParse(v?.trim() ?? '');
                                  if (parsed == null || parsed < 0) {
                                    return 'Enter a valid quantity (0 or more)';
                                  }
                                }
                                return null;
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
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
                    defaultSellingPrice: 0,
                    defaultCostPrice: 0,
                    trackStock: _trackStock,
                    showOpeningStock: !_trackStock && _notTrackedType == 'LIMITED',
                    initialVariants: _variants,
                    onVariantsChanged: (v) => setState(() => _variants = v),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
            ],

            // Dynamic Section: Batch Tracking (Requirement 2 & 6)
            if (!_hasVariants && _batchTracking && _trackStock) ...[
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
            if (!_hasVariants && _serialTracking && _trackStock) ...[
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
              title: _hasVariants ? 'Tax & GST' : '3. Pricing & Taxes (GST Inclusive Engine)',
              icon: Icons.currency_rupee,
              children: [
                if (!_hasVariants) ...[
                  Row(
                    children: [
                      Expanded(
                        child: AppTextField(
                          controller: _sellingPriceController,
                          label: _trackStock ? 'Selling Price (₹)' : 'Selling Price (₹) *',
                          hint: _trackStock
                              ? 'Optional (set from purchase)'
                              : 'Inclusive of GST',
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          validator: (val) {
                            final sp = double.tryParse((val ?? '').trim());
                            if (!_trackStock && (sp == null || sp <= 0)) {
                              return 'Selling price must be > 0 for service items';
                            }
                            if (sp != null && sp < 0) {
                              return 'Price cannot be negative';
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
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                Row(
                  children: [
                    if (!_hasVariants) ...[
                      Expanded(
                        child: AppTextField(
                          controller: _costPriceController,
                          label: _trackStock
                              ? 'Buy / Cost Price (₹)'
                              : 'Cost to Make / Buy Price (₹) *',
                          hint: _trackStock
                              ? 'Vendor purchase cost'
                              : 'Required recipe/unit cost',
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          validator: (val) {
                            final cp = double.tryParse((val ?? '').trim());
                            if (!_trackStock && (cp == null || cp <= 0)) {
                              return 'Cost to make (buy price) must be > 0';
                            }
                            if (cp != null && cp < 0) {
                              return 'Cost cannot be negative';
                            }
                            return null;
                          },
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    Expanded(
                      child: DropdownButtonFormField<double>(
                        isExpanded: true,
                        initialValue: _selectedGstRate,
                        decoration: const InputDecoration(labelText: 'GST Rate *'),
                        items: const [
                          DropdownMenuItem(value: 0.0, child: Text('0% (Exempt)')),
                          DropdownMenuItem(value: 5.0, child: Text('5% (Groceries/Apparel)', overflow: TextOverflow.ellipsis)),
                          DropdownMenuItem(value: 12.0, child: Text('12% (Standard Low)', overflow: TextOverflow.ellipsis)),
                          DropdownMenuItem(value: 18.0, child: Text('18% (Standard)', overflow: TextOverflow.ellipsis)),
                          DropdownMenuItem(value: 28.0, child: Text('28% (Luxury/Auto)', overflow: TextOverflow.ellipsis)),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedGstRate = val);
                        },
                      ),
                    ),
                  ],
                ),
                if (!_hasVariants) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SegmentedButton<String>(
                              segments: const [
                                ButtonSegment(value: 'percent', label: Text('% Off')),
                                ButtonSegment(value: 'price', label: Text('₹ Off')),
                              ],
                              selected: {_discountType},
                              onSelectionChanged: (sel) {
                                setState(() => _discountType = sel.first);
                              },
                            ),
                            const SizedBox(height: 6),
                            AppTextField(
                              controller: _discountType == 'percent'
                                  ? _discountPercentController
                                  : _discountAmountController,
                              label: _discountType == 'percent'
                                  ? 'Product Offer (%)'
                                  : 'Product Offer (₹)',
                              hint: _discountType == 'percent' ? '0 - 99.99%' : '₹ amount off',
                              keyboardType:
                                  const TextInputType.numberWithOptions(decimal: true),
                              onChanged: (_) => setState(() {}),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppTextField(
                              controller: _hsnController,
                              label: 'HSN / SAC Code',
                              hint: 'e.g. 091030',
                            ),
                            const SizedBox(height: 8),
                            InkWell(
                              onTap: _pickOfferDate,
                              borderRadius: BorderRadius.circular(10),
                              child: InputDecorator(
                                decoration: InputDecoration(
                                  labelText: 'Offer Valid Until',
                                  suffixIcon: _offerValidUntil != null
                                      ? IconButton(
                                          icon: const Icon(Icons.clear, size: 16),
                                          onPressed: () =>
                                              setState(() => _offerValidUntil = null),
                                        )
                                      : const Icon(Icons.event_outlined, size: 18),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                child: Text(
                                  _offerValidUntil != null
                                      ? DateFormat('dd MMM yyyy').format(_offerValidUntil!)
                                      : 'No expiry',
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                            ),
                          ],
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
                    discountType: _discountType,
                    discountPercent: currentDisc,
                    discountAmount: currentDiscAmt,
                    offerValidUntil: _offerValidUntil,
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // Section 4: Images, Thresholds & Digital Store
            _buildSectionCard(
              title: '4. Product Images (${_existingImages.length + _pickedImagePaths.length}/3)',
              icon: Icons.photo_library_outlined,
              children: [
                if (_existingImages.isNotEmpty || _pickedImagePaths.isNotEmpty) ...[
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      ..._existingImages.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final url = entry.value;
                        final isHttp =
                            url.startsWith('http://') || url.startsWith('https://');
                        return Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: isHttp
                                  ? Image.network(
                                      url,
                                      width: 76,
                                      height: 76,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => Container(
                                        width: 76,
                                        height: 76,
                                        color: AppColors.surfaceMuted,
                                        child: const Icon(Icons.broken_image_outlined),
                                      ),
                                    )
                                  : Image.file(
                                      File(url),
                                      width: 76,
                                      height: 76,
                                      fit: BoxFit.cover,
                                    ),
                            ),
                            if (idx == 0)
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  color: Colors.black54,
                                  padding: const EdgeInsets.symmetric(vertical: 2),
                                  child: const Text(
                                    'COVER',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 8,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            Positioned(
                              right: 0,
                              top: 0,
                              child: InkWell(
                                onTap: () {
                                  setState(() {
                                    if (!_deletedExistingImages.contains(url)) {
                                      _deletedExistingImages.add(url);
                                    }
                                    _existingImages.removeAt(idx);
                                  });
                                },
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: CircleAvatar(
                                    radius: 11,
                                    backgroundColor: AppColors.error,
                                    child: Icon(Icons.close, size: 13, color: Colors.white),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      }),
                      ..._pickedImagePaths.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final path = entry.value;
                        return Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.file(
                                File(path),
                                width: 76,
                                height: 76,
                                fit: BoxFit.cover,
                              ),
                            ),
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: Container(
                                color: AppColors.primary.withValues(alpha: 0.8),
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Text(
                                  _existingImages.isEmpty && idx == 0 ? 'COVER · NEW' : 'NEW',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 8,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              right: 0,
                              top: 0,
                              child: InkWell(
                                onTap: () {
                                  setState(() => _pickedImagePaths.removeAt(idx));
                                },
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: CircleAvatar(
                                    radius: 11,
                                    backgroundColor: AppColors.error,
                                    child: Icon(Icons.close, size: 13, color: Colors.white),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      }),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed:
                            (_existingImages.length + _pickedImagePaths.length) >= 3
                                ? null
                                : () => _pickImages(source: ImageSource.gallery),
                        icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                        label: Text(
                          (_existingImages.length + _pickedImagePaths.length) >= 3
                              ? 'Maximum 3 Images Reached'
                              : 'Upload Product Photos',
                        ),
                      ),
                    ),
                    if ((_existingImages.length + _pickedImagePaths.length) < 3) ...[
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => _pickImages(source: ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: const Text('Camera'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            _buildSectionCard(
              title: _hasVariants ? 'Digital Storefront Visibility' : '5. Inventory Thresholds & Visibility',
              icon: Icons.inventory_outlined,
              children: [
                if (!_hasVariants) ...[
                  Row(
                    children: [
                      Expanded(
                        child: AppTextField(
                          controller: _openingStockController,
                          label: 'Opening Stock (Optional)',
                          hint: '0 (adjust later via purchase/stock)',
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
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Visible in Digital Storefront',
                      style: TextStyle(fontSize: 14)),
                  subtitle: Text(
                    (_existingImages.length + _pickedImagePaths.length) == 0
                        ? 'Requires at least 1 product image before publishing online'
                        : 'Show item to customers on digital ordering app',
                    style: const TextStyle(fontSize: 11),
                  ),
                  value: _visibleOnline,
                  activeThumbColor: AppColors.primary,
                  onChanged: (val) {
                    if (val &&
                        (_existingImages.length + _pickedImagePaths.length == 0)) {
                      ToastService.info('Upload at least 1 product image first before enabling Digital Store visibility.');
                      return;
                    }
                    setState(() => _visibleOnline = val);
                  },
                ),
              ],
            ),
            if (applicableCfDefs.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              _buildSectionCard(
                title: '6. Custom Product Attributes (${applicableCfDefs.length})',
                icon: Icons.tune_outlined,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () async {
                        await context.push('/settings/custom-fields');
                        if (mounted) {
                          await _loadCustomFieldDefinitions();
                        }
                      },
                      icon: const Icon(Icons.settings_outlined, size: 16),
                      label: const Text('Manage Fields'),
                    ),
                  ),
                  ...applicableCfDefs.map((def) {
                    final currentVal = _customFieldValues[def.id] ?? def.defaultValue;
                    if (def.type == 'boolean') {
                      return SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          def.required ? '${def.labelName} *' : def.labelName,
                        ),
                        value: currentVal.toLowerCase() == 'true',
                        onChanged: (v) {
                          setState(() {
                            _customFieldValues[def.id] = v ? 'true' : 'false';
                          });
                        },
                      );
                    }
                    if (def.type == 'select' && def.options.isNotEmpty) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: DropdownButtonFormField<String>(
                          initialValue: def.options.contains(currentVal)
                              ? currentVal
                              : null,
                          decoration: InputDecoration(
                            labelText:
                                def.required ? '${def.labelName} *' : def.labelName,
                          ),
                          items: def.options
                              .map((o) => DropdownMenuItem(value: o, child: Text(o)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _customFieldValues[def.id] = v);
                            }
                          },
                        ),
                      );
                    }
                    if (def.type == 'date') {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: InkWell(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate:
                                  DateTime.tryParse(currentVal) ?? DateTime.now(),
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100),
                            );
                            if (picked != null && mounted) {
                              setState(
                                () => _customFieldValues[def.id] =
                                    DateFormat('yyyy-MM-dd').format(picked),
                              );
                            }
                          },
                          child: InputDecorator(
                            decoration: InputDecoration(
                              labelText: def.required
                                  ? '${def.labelName} *'
                                  : def.labelName,
                              suffixIcon: const Icon(
                                Icons.calendar_today_outlined,
                                size: 18,
                              ),
                            ),
                            child: Text(
                              currentVal.isEmpty ? 'Select date' : currentVal,
                              style: AppTypography.bodyMedium,
                            ),
                          ),
                        ),
                      );
                    }
                    final ctrl = _cfControllerFor(def);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AppTextField(
                        controller: ctrl,
                        label: def.required ? '${def.labelName} *' : def.labelName,
                        keyboardType: def.type == 'number'
                            ? const TextInputType.numberWithOptions(decimal: true)
                            : TextInputType.text,
                        onChanged: (v) => _customFieldValues[def.id] = v,
                      ),
                    );
                  }),
                ],
              ),
            ],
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
