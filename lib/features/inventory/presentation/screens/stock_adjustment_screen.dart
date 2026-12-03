import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/features/inventory/data/models/stock_item_model.dart';
import 'package:mobile_app/features/inventory/data/models/stock_adjustment_model.dart';
import 'package:mobile_app/features/inventory/data/providers/inventory_controller.dart';
import 'package:mobile_app/features/inventory/presentation/widgets/stock_impact_banner.dart';
import 'package:mobile_app/features/products/presentation/widgets/barcode_scanner_sheet.dart';
import 'package:mobile_app/features/products/data/models/product_model.dart';
import 'package:mobile_app/core/theme/app_colors.dart';
import 'package:mobile_app/core/theme/app_spacing.dart';
import 'package:mobile_app/core/widgets/app_button.dart';
import 'package:mobile_app/core/widgets/app_text_field.dart';

class StockAdjustmentScreen extends ConsumerStatefulWidget {
  final StockItemModel? initialProduct;

  const StockAdjustmentScreen({super.key, this.initialProduct});

  @override
  ConsumerState<StockAdjustmentScreen> createState() => _StockAdjustmentScreenState();
}

class _StockAdjustmentScreenState extends ConsumerState<StockAdjustmentScreen> {
  StockItemModel? _selectedProduct;
  ProductVariantModel? _selectedVariant;
  ProductBatchModel? _selectedBatch;
  StockAdjustmentType _adjustmentType = StockAdjustmentType.decrement;
  StockAdjustmentReason _selectedReason = StockAdjustmentReason.stockCorrection;
  double _quantity = 1;
  DateTime _adjustmentDate = DateTime.now();
  final TextEditingController _qtyController = TextEditingController(text: '1');
  final TextEditingController _itemNoteController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _serialInputController = TextEditingController();

  final List<String> _newSerials = [];
  final Set<String> _selectedExistingSerials = {};
  final List<StockAdjustmentItem> _queuedItems = [];

  @override
  void initState() {
    super.initState();
    if (widget.initialProduct != null) {
      _selectProduct(widget.initialProduct!);
    }
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _itemNoteController.dispose();
    _notesController.dispose();
    _serialInputController.dispose();
    super.dispose();
  }

  List<ProductSerialModel> get _scopedAvailableSerials {
    final prod = _selectedProduct;
    if (prod == null) return const [];
    return prod.serials.where((s) {
      if (s.status != SerialStatus.available) return false;
      if (_selectedVariant != null &&
          s.variantId != null &&
          s.variantId!.isNotEmpty &&
          s.variantId != _selectedVariant!.id) {
        return false;
      }
      if (_selectedBatch != null &&
          s.batchId != null &&
          s.batchId!.isNotEmpty &&
          s.batchId != _selectedBatch!.id) {
        return false;
      }
      return true;
    }).toList();
  }

  void _syncDirectionForSerials() {
    if (_selectedProduct != null &&
        _selectedProduct!.hasSerials &&
        _scopedAvailableSerials.isEmpty) {
      _adjustmentType = StockAdjustmentType.increment;
    }
  }

  void _selectProduct(StockItemModel product) {
    setState(() {
      _selectedProduct = product;
      _selectedVariant = product.hasVariants && product.variants.isNotEmpty ? product.variants.first : null;
      _selectedBatch = product.hasBatches && product.batches.isNotEmpty ? product.batches.first : null;
      _newSerials.clear();
      _selectedExistingSerials.clear();
      _quantity = 1;
      _qtyController.text = '1';
      _itemNoteController.clear();
      _syncDirectionForSerials();
    });
  }

  double get _currentEffectiveStock {
    if (_selectedProduct == null) return 0;
    if (_selectedVariant != null) return _selectedVariant!.stock;
    if (_selectedBatch != null) return _selectedBatch!.currentQty;
    return _selectedProduct!.totalStock;
  }

  void _addSerial(String sn) {
    final trimmed = sn.trim();
    if (trimmed.isEmpty) return;

    final lower = trimmed.toLowerCase();
    if (_newSerials.any((s) => s.toLowerCase() == lower)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Serial number already added')),
      );
      return;
    }

    final prod = _selectedProduct;
    if (prod != null &&
        prod.serials.any((s) => s.serialNumber.toLowerCase() == lower)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Serial "$trimmed" already exists in stock')),
      );
      return;
    }

    final inQueue = _queuedItems.any(
      (q) =>
          q.productId == prod?.id &&
          q.serialNumbers.any((s) => s.toLowerCase() == lower),
    );
    if (inQueue) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Serial "$trimmed" is already in the adjustment batch')),
      );
      return;
    }

    setState(() {
      _newSerials.add(trimmed);
      _serialInputController.clear();
      if (_newSerials.length > _quantity) {
        _quantity = _newSerials.length.toDouble();
        _qtyController.text = _quantity.toInt().toString();
      }
    });
  }

  void _scanBarcodeForSerial() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BarcodeScannerSheet(
        onBarcodeDetected: (barcode) {
          _addSerial(barcode);
        },
      ),
    );
  }

  StockAdjustmentItem? _validateAndBuildCurrentItem() {
    if (_selectedProduct == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a product first')),
      );
      return null;
    }

    if (_selectedProduct!.hasBatches && _selectedProduct!.batches.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Batch-tracked product has no batches available for adjustment'),
        ),
      );
      return null;
    }

    if (_quantity <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Quantity must be greater than zero')),
      );
      return null;
    }

    if (_adjustmentType == StockAdjustmentType.decrement &&
        _quantity > _currentEffectiveStock) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Cannot decrement more than current available stock (${_currentEffectiveStock.toInt()})',
          ),
        ),
      );
      return null;
    }

    if (_selectedProduct!.hasSerials) {
      final targetCount = _quantity.toInt();
      if (_adjustmentType == StockAdjustmentType.increment) {
        if (_newSerials.length != targetCount) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Please enter exactly $targetCount serial numbers (currently ${_newSerials.length})',
              ),
            ),
          );
          return null;
        }
      } else {
        if (_selectedExistingSerials.length != targetCount) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Please select exactly $targetCount serial numbers to remove (currently ${_selectedExistingSerials.length})',
              ),
            ),
          );
          return null;
        }
      }
    }

    final itemNote = _itemNoteController.text.trim().isNotEmpty
        ? _itemNoteController.text.trim()
        : (_notesController.text.trim().isNotEmpty
            ? _notesController.text.trim()
            : null);

    return StockAdjustmentItem(
      productId: _selectedProduct!.id,
      productName: _selectedProduct!.name,
      variantId: _selectedVariant?.id,
      variantName: _selectedVariant?.displayName,
      batchId: _selectedBatch?.id,
      batchName: _selectedBatch?.batchNumber,
      type: _adjustmentType,
      quantity: _quantity,
      reason: _selectedReason,
      notes: itemNote,
      serialNumbers: _selectedProduct!.hasSerials
          ? (_adjustmentType == StockAdjustmentType.increment
              ? List<String>.from(_newSerials)
              : _selectedExistingSerials.toList())
          : const [],
      currentStock: _currentEffectiveStock,
    );
  }

  void _addCurrentItemToBatch() {
    final item = _validateAndBuildCurrentItem();
    if (item == null) return;
    setState(() {
      _queuedItems.add(item);
      _selectedProduct = null;
      _selectedVariant = null;
      _selectedBatch = null;
      _newSerials.clear();
      _selectedExistingSerials.clear();
      _quantity = 1;
      _qtyController.text = '1';
      _itemNoteController.clear();
    });
  }

  Future<void> _pickAdjustmentDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _adjustmentDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _adjustmentDate = picked);
    }
  }

  Future<void> _submit() async {
    final List<StockAdjustmentItem> items = List.from(_queuedItems);
    if (_selectedProduct != null || items.isEmpty) {
      final currentItem = _validateAndBuildCurrentItem();
      if (currentItem == null) return;
      items.add(currentItem);
    }

    final submission = StockAdjustmentSubmission(
      id: 'sub-${DateTime.now().millisecondsSinceEpoch}',
      date: _adjustmentDate,
      notes: _notesController.text.trim(),
      items: items,
    );

    final success = await ref
        .read(stockAdjustmentControllerProvider.notifier)
        .submitAdjustment(submission);

    if (mounted && success) {
      final msg = items.length == 1
          ? 'Successfully adjusted stock for ${items.first.productName}!'
          : 'Successfully posted ${items.length} stock adjustments!';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: AppColors.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final allStockAsync = ref.watch(stockListProvider);
    final isSubmitting = ref.watch(stockAdjustmentControllerProvider).isLoading;
    final availableSerials = _scopedAvailableSerials;
    final serialsEmptyForDecrement =
        _selectedProduct != null && _selectedProduct!.hasSerials && availableSerials.isEmpty;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('New Stock Adjustment'),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        children: [
          if (_queuedItems.isNotEmpty) ...[
            _cardContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionHeader(
                    Icons.playlist_add_check_rounded,
                    'Queued Batch Items (${_queuedItems.length})',
                  ),
                  const SizedBox(height: 10),
                  ..._queuedItems.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final qItem = entry.value;
                    final isInc = qItem.type == StockAdjustmentType.increment;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    qItem.productName,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    '${isInc ? '+' : '-'}${qItem.quantity.toInt()} · ${qItem.reason.label}'
                                    '${qItem.variantName != null ? ' · ${qItem.variantName}' : ''}'
                                    '${qItem.batchName != null ? ' · Batch ${qItem.batchName}' : ''}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove item',
                              icon: const Icon(Icons.delete_outline, size: 18, color: AppColors.error),
                              onPressed: () => setState(() => _queuedItems.removeAt(idx)),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Step 1: Product Selection Card
          _cardContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader(Icons.inventory_2_outlined, '1. Select Product to Adjust'),
                const SizedBox(height: 12),
                allStockAsync.when(
                  data: (items) {
                    final trackedItems = items.where((i) => i.haveTracking).toList();
                    final selectedInList = _selectedProduct == null
                        ? null
                        : trackedItems.cast<StockItemModel?>().firstWhere(
                              (i) => i?.id == _selectedProduct!.id,
                              orElse: () => null,
                            );
                    return DropdownButtonFormField<StockItemModel>(
                      initialValue: selectedInList,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Product',
                        hintText: trackedItems.isEmpty
                            ? 'No tracked products available'
                            : 'Choose from inventory catalog',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      items: trackedItems.map((prod) {
                        return DropdownMenuItem<StockItemModel>(
                          value: prod,
                          child: Text(
                            '${prod.name} (Stock: ${prod.totalStock.toInt()})',
                            style: const TextStyle(fontSize: 12.5),
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: trackedItems.isEmpty
                          ? null
                          : (selected) {
                              if (selected != null) _selectProduct(selected);
                            },
                    );
                  },
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Error loading products: $e'),
                ),

                // If Variants exist
                if (_selectedProduct != null && _selectedProduct!.hasVariants) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<ProductVariantModel>(
                    initialValue: _selectedVariant,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Select Variant',
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: _selectedProduct!.variants.map((v) {
                      return DropdownMenuItem<ProductVariantModel>(
                        value: v,
                        child: Text(
                          '${v.displayName} · Stock: ${v.stock.toInt()} units',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      );
                    }).toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() {
                          _selectedVariant = v;
                          _newSerials.clear();
                          _selectedExistingSerials.clear();
                          _syncDirectionForSerials();
                        });
                      }
                    },
                  ),
                ],

                // If Batches exist
                if (_selectedProduct != null && _selectedProduct!.hasBatches) ...[
                  const SizedBox(height: 12),
                  if (_selectedProduct!.batches.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'No batches recorded for this batch-tracked product. Receive a purchase batch first.',
                        style: TextStyle(fontSize: 11.5, color: Color(0xFF92400E)),
                      ),
                    )
                  else
                    DropdownButtonFormField<ProductBatchModel>(
                      initialValue: _selectedBatch,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'Select Batch Identifier',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      items: _selectedProduct!.batches.map((b) {
                        return DropdownMenuItem<ProductBatchModel>(
                          value: b,
                          child: Text(
                            '${b.batchNumber} · Stock: ${b.currentQty.toInt()} units',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        );
                      }).toList(),
                      onChanged: (b) {
                        if (b != null) {
                          setState(() {
                            _selectedBatch = b;
                            _newSerials.clear();
                            _selectedExistingSerials.clear();
                            _syncDirectionForSerials();
                          });
                        }
                      },
                    ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Step 2: Adjustment Direction & Reason
          _cardContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader(Icons.tune_rounded, '2. Adjustment Type & Reason'),
                const SizedBox(height: 12),

                // Direction Toggle
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(() => _adjustmentType = StockAdjustmentType.increment),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _adjustmentType == StockAdjustmentType.increment
                                ? const Color(0xFFDCFCE7)
                                : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _adjustmentType == StockAdjustmentType.increment
                                  ? const Color(0xFF16A34A)
                                  : AppColors.border,
                              width: _adjustmentType == StockAdjustmentType.increment ? 1.5 : 1,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_circle_outline_rounded, size: 16, color: Color(0xFF16A34A)),
                              SizedBox(width: 6),
                              Text(
                                'Increase (+)',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF16A34A),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        onTap: serialsEmptyForDecrement
                            ? null
                            : () => setState(() => _adjustmentType = StockAdjustmentType.decrement),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: serialsEmptyForDecrement
                                ? const Color(0xFFE2E8F0)
                                : (_adjustmentType == StockAdjustmentType.decrement
                                    ? const Color(0xFFFEE2E2)
                                    : const Color(0xFFF1F5F9)),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: serialsEmptyForDecrement
                                  ? AppColors.border
                                  : (_adjustmentType == StockAdjustmentType.decrement
                                      ? const Color(0xFFDC2626)
                                      : AppColors.border),
                              width: _adjustmentType == StockAdjustmentType.decrement ? 1.5 : 1,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.remove_circle_outline_rounded,
                                size: 16,
                                color: serialsEmptyForDecrement
                                    ? AppColors.textMuted
                                    : const Color(0xFFDC2626),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Decrease (−)',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: serialsEmptyForDecrement
                                      ? AppColors.textMuted
                                      : const Color(0xFFDC2626),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (serialsEmptyForDecrement) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'No available serials to remove; only Increase (+) is allowed for this selection.',
                    style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  ),
                ],

                const SizedBox(height: 14),

                // Reason Grid
                const Text(
                  'ADJUSTMENT REASON',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: StockAdjustmentReason.values.map((reason) {
                    final isSelected = _selectedReason == reason;
                    return ChoiceChip(
                      label: Text(reason.label),
                      selected: isSelected,
                      onSelected: (_) => setState(() => _selectedReason = reason),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Step 3: Quantity Input
          _cardContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader(Icons.onetwothree_rounded, '3. Quantity to Adjust'),
                const SizedBox(height: 12),
                Row(
                  children: [
                    IconButton.filledTonal(
                      icon: const Icon(Icons.remove_rounded, size: 18),
                      onPressed: () {
                        if (_quantity > 1) {
                          setState(() {
                            _quantity -= 1;
                            _qtyController.text = _quantity.toInt().toString();
                          });
                        }
                      },
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _qtyController,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                        decoration: InputDecoration(
                          contentPadding: const EdgeInsets.symmetric(vertical: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onChanged: (val) {
                          final parsed = double.tryParse(val);
                          if (parsed != null && parsed > 0) {
                            setState(() => _quantity = parsed);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton.filledTonal(
                      icon: const Icon(Icons.add_rounded, size: 18),
                      onPressed: () {
                        setState(() {
                          _quantity += 1;
                          _qtyController.text = _quantity.toInt().toString();
                        });
                      },
                    ),
                  ],
                ),

                // Serial Number tracker section if product has serials
                if (_selectedProduct != null && _selectedProduct!.hasSerials) ...[
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _adjustmentType == StockAdjustmentType.increment
                              ? 'ADD NEW SERIAL NUMBERS (${_newSerials.length}/${_quantity.toInt()})'
                              : 'SELECT SERIALS TO REMOVE (${_selectedExistingSerials.length}/${_quantity.toInt()})',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      if (_adjustmentType == StockAdjustmentType.increment)
                        IconButton(
                          icon: const Icon(Icons.qr_code_scanner_rounded, size: 18, color: AppColors.primary),
                          tooltip: 'Scan Barcode / IMEI',
                          onPressed: _scanBarcodeForSerial,
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  if (_adjustmentType == StockAdjustmentType.increment) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: AppTextField(
                            controller: _serialInputController,
                            label: 'Enter Serial / IMEI',
                            hint: 'e.g. 862910061234569',
                            onSubmitted: _addSerial,
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () => _addSerial(_serialInputController.text),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text('Add'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _newSerials.map((sn) {
                        return Chip(
                          label: Text(sn, style: const TextStyle(fontSize: 11, fontFamily: 'JetBrainsMono')),
                          deleteIcon: const Icon(Icons.close_rounded, size: 14),
                          onDeleted: () => setState(() => _newSerials.remove(sn)),
                        );
                      }).toList(),
                    ),
                  ] else ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: availableSerials.map((s) {
                        final isChosen = _selectedExistingSerials.contains(s.serialNumber);
                        return FilterChip(
                          label: Text(s.serialNumber),
                          selected: isChosen,
                          selectedColor: PurchaseStatusColors.cancelled.background,
                          checkmarkColor: PurchaseStatusColors.cancelled.text,
                          side: BorderSide(
                            color: isChosen
                                ? PurchaseStatusColors.cancelled.border
                                : AppColors.chipUnselectedBorder,
                          ),
                          labelStyle: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'JetBrainsMono',
                            color: isChosen
                                ? PurchaseStatusColors.cancelled.text
                                : AppColors.chipUnselectedText,
                          ),
                          onSelected: (val) {
                            setState(() {
                              if (val) {
                                _selectedExistingSerials.add(s.serialNumber);
                              } else {
                                _selectedExistingSerials.remove(s.serialNumber);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ],

                if (_selectedProduct != null) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _addCurrentItemToBatch,
                    icon: const Icon(Icons.add_box_outlined, size: 17),
                    label: const Text('Add to Batch & Pick Another Product'),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Live Impact Preview
          if (_selectedProduct != null)
            StockImpactBanner(
              currentStock: _currentEffectiveStock,
              changeQuantity: _quantity,
              isIncrement: _adjustmentType == StockAdjustmentType.increment,
            ),

          const SizedBox(height: 14),

          // Step 4: Date & Notes
          _cardContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader(Icons.description_outlined, '4. Adjustment Date & Notes'),
                const SizedBox(height: 10),
                InkWell(
                  onTap: _pickAdjustmentDate,
                  borderRadius: BorderRadius.circular(10),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Adjustment Date',
                      prefixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(
                      DateFormat('dd MMM yyyy').format(_adjustmentDate),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _notesController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    hintText: 'Enter reason or audit remarks (optional)...',
                    hintStyle: const TextStyle(fontSize: 12, color: AppColors.textLight),
                    contentPadding: const EdgeInsets.all(12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Submit Button
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: AppButton(
                text: _queuedItems.isNotEmpty
                    ? 'Confirm & Post (${_queuedItems.length + (_selectedProduct != null ? 1 : 0)} items)'
                    : 'Confirm & Post Adjustment',
                isLoading: isSubmitting,
                onPressed: _submit,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cardContainer({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _sectionHeader(IconData icon, String title) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
