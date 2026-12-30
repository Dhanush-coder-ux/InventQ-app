import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../data/models/cart_item_model.dart';
import '../../../inventory/data/models/stock_item_model.dart';
import '../../../products/data/models/product_model.dart';

class ProductSelectionWizard extends StatefulWidget {
  final StockItemModel product;
  final void Function(CartItemModel item) onAddToCart;
  final CartItemModel? initialSelection;
  final Set<String> excludedSerialNumbers;

  const ProductSelectionWizard({
    super.key,
    required this.product,
    required this.onAddToCart,
    this.initialSelection,
    this.excludedSerialNumbers = const {},
  });

  @override
  State<ProductSelectionWizard> createState() => _ProductSelectionWizardState();
}

class _ProductSelectionWizardState extends State<ProductSelectionWizard> {
  int _currentStep = 0;
  late List<String> _steps;

  ProductVariantModel? _selectedVariant;
  ProductBatchModel? _selectedBatch;
  final List<ProductSerialModel> _selectedSerialModels = [];
  double _quantity = 1.0;
  late final TextEditingController _qtyCtrl;
  late final FocusNode _qtyFocusNode;
  late String _selectedUnit;
  double _unitFactor = 1.0;

  static String _formatQty(double v) =>
      v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  void _setQuantity(double next, {bool updateText = true}) {
    _quantity = next;
    if (updateText) {
      final t = _formatQty(next);
      if (_qtyCtrl.text != t) {
        _qtyCtrl.text = t;
      }
    }
  }

  bool get _hasSerialStep => _steps.contains('Serials');

  @override
  void initState() {
    super.initState();
    _selectedUnit = widget.initialSelection?.unit ?? widget.product.unit;
    _unitFactor = widget.initialSelection?.unitFactor ?? 1.0;
    _quantity = widget.initialSelection?.qty ?? 1.0;
    _qtyCtrl = TextEditingController(text: _formatQty(_quantity));
    _qtyFocusNode = FocusNode()
      ..addListener(() {
        if (_qtyFocusNode.hasFocus) {
          _qtyCtrl.selection = TextSelection(
            baseOffset: 0,
            extentOffset: _qtyCtrl.text.length,
          );
        }
      });

    _steps = [];
    if (widget.product.hasVariants && widget.product.variants.isNotEmpty) {
      _steps.add('Variant');
    }
    if (widget.product.hasBatches && widget.product.batches.isNotEmpty) {
      _steps.add('Batch');
    }
    _steps.add('Quantity');
    if (widget.product.hasSerials || widget.product.serials.isNotEmpty) {
      _steps.add('Serials');
    }

    if (widget.product.variants.isNotEmpty) {
      final initVid = widget.initialSelection?.variantId;
      _selectedVariant = widget.product.variants
          .cast<ProductVariantModel?>()
          .firstWhere(
            (v) =>
                v != null && (initVid != null ? v.id == initVid : v.stock > 0),
            orElse: () => widget.product.variants.first,
          );
    }
    if (widget.product.batches.isNotEmpty) {
      final initBid = widget.initialSelection?.batchId;
      _selectedBatch = widget.product.batches
          .cast<ProductBatchModel?>()
          .firstWhere(
            (b) =>
                b != null &&
                (initBid != null ? b.id == initBid : b.currentQty > 0),
            orElse: () => widget.product.batches.first,
          );
    }
    if (widget.initialSelection != null &&
        widget.initialSelection!.serialNumbers.isNotEmpty) {
      for (final sn in widget.initialSelection!.serialNumbers) {
        final match = widget.product.serials
            .cast<ProductSerialModel?>()
            .firstWhere(
              (s) => s != null && s.serialNumber == sn,
              orElse: () => null,
            );
        if (match != null) {
          _selectedSerialModels.add(match);
        }
      }
    }
  }

  @override
  void dispose() {
    _qtyFocusNode.dispose();
    _qtyCtrl.dispose();
    super.dispose();
  }

  double get _baseUnitPrice {
    if (_selectedVariant != null && _selectedVariant!.sellingPrice > 0) {
      return _selectedVariant!.sellingPrice;
    }
    return widget.product.sellPrice;
  }

  double get effectivePrice {
    return ((_baseUnitPrice * _unitFactor) * 1000000).roundToDouble() /
        1000000.0;
  }

  double get _baseStock {
    if (_selectedBatch != null) return _selectedBatch!.currentQty;
    if (_selectedVariant != null) return _selectedVariant!.stock;
    return widget.product.totalStock;
  }

  double get effectiveStock {
    if (!widget.product.haveTracking) return 9999.0;
    if (_hasSerialStep) {
      return _matchingAvailableSerials.length.toDouble();
    }
    if (_unitFactor <= 0) return _baseStock;
    return (_baseStock / _unitFactor).floorToDouble();
  }

  List<ProductSerialModel> get _matchingAvailableSerials {
    final initSerials =
        widget.initialSelection?.serialNumbers.toSet() ?? const <String>{};
    return widget.product.serials.where((s) {
      final isAvailable =
          s.status == SerialStatus.available ||
          initSerials.contains(s.serialNumber);
      if (!isAvailable) return false;
      if (widget.excludedSerialNumbers.contains(s.serialNumber) &&
          !initSerials.contains(s.serialNumber)) {
        return false;
      }
      if (_selectedVariant != null &&
          s.variantId != null &&
          s.variantId != _selectedVariant!.id) {
        return false;
      }
      if (_selectedBatch != null &&
          s.batchId != null &&
          s.batchId != _selectedBatch!.id) {
        return false;
      }
      return true;
    }).toList();
  }

  bool get _canProceed {
    final step = _steps[_currentStep];
    switch (step) {
      case 'Variant':
        if (_selectedVariant == null) return false;
        return !widget.product.haveTracking || _selectedVariant!.stock > 0;
      case 'Batch':
        if (_selectedBatch == null) return false;
        return !widget.product.haveTracking || _selectedBatch!.currentQty > 0;
      case 'Quantity':
        if (widget.product.haveTracking && effectiveStock <= 0) return false;
        return _quantity > 0 &&
            (!widget.product.haveTracking || _quantity <= effectiveStock);
      case 'Serials':
        final needed = _quantity.round();
        if (_selectedSerialModels.length != needed) return false;
        return _selectedSerialModels.every(
          (s) => s.id.trim().isNotEmpty && !s.id.startsWith('ser-'),
        );
      default:
        return true;
    }
  }

  void _finishAndAdd() {
    if (!_canProceed) return;

    final serialNumbers = _selectedSerialModels
        .map((s) => s.serialNumber)
        .toList();
    final serialIds = <String, String>{
      for (final s in _selectedSerialModels)
        if (s.id.trim().isNotEmpty && !s.id.startsWith('ser-'))
          s.serialNumber: s.id.trim(),
    };

    final finalItem = CartItemModel(
      id:
          widget.initialSelection?.id ??
          '${widget.product.id}_${_selectedVariant?.id ?? 'base'}_${_selectedBatch?.id ?? 'nobatch'}_$_selectedUnit',
      inventoryId: widget.product.id,
      name: widget.product.name,
      code:
          _selectedVariant?.sku ??
          (widget.product.barcode.isNotEmpty
              ? widget.product.barcode
              : widget.product.sku),
      price: effectivePrice,
      qty: _quantity,
      mrp: _selectedVariant?.mrp ?? widget.product.mrp,
      costPrice:
          _selectedVariant?.costPrice ??
          _selectedBatch?.costPrice ??
          widget.product.costPrice,
      gstRate:
          double.tryParse(widget.product.gstRate.replaceAll('%', '').trim()) ??
          0.0,
      variantId: _selectedVariant?.id,
      variantName: _selectedVariant?.displayName,
      batchId: _selectedBatch?.id,
      batchNumber: _selectedBatch?.batchNumber,
      expiryDate: _selectedBatch?.expDate,
      serialNumbers: serialNumbers,
      serialIds: serialIds,
      isSerialTracked: _hasSerialStep,
      unit: _selectedUnit,
      baseUnit: widget.product.unit,
      unitFactor: _unitFactor,
      basePrice: _baseUnitPrice,
      baseMaxStock: widget.product.haveTracking ? _baseStock : null,
      subUnits: widget.product.subUnits,
      availableVariants: widget.product.variants,
      availableBatches: widget.product.batches,
      availableSerials: widget.product.serials,
      maxStock: widget.product.haveTracking ? effectiveStock : null,
      isStockTracked: widget.product.haveTracking,
    );

    widget.onAddToCart(finalItem);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final currentStepTitle = _steps[_currentStep];
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom;
    final maxH = (media.size.height - bottomInset) * 0.8;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        bottom: bottomInset == 0,
        child: Container(
          constraints: BoxConstraints(
            maxHeight: maxH > 260 ? maxH : media.size.height * 0.8,
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.product.name,
                          style: AppTypography.h3,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'SKU: ${widget.product.sku}',
                          style: AppTypography.caption,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: List.generate(_steps.length, (idx) {
                  final isCurrent = idx == _currentStep;
                  final isPast = idx < _currentStep;
                  return Expanded(
                    child: Container(
                      height: 4,
                      margin: EdgeInsets.only(
                        right: idx < _steps.length - 1 ? 4 : 0,
                      ),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? AppColors.primary
                            : isPast
                            ? AppColors.success
                            : AppColors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Step ${_currentStep + 1} of ${_steps.length}: $currentStepTitle',
                style: AppTypography.caption.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Expanded(child: _buildStepContent(currentStepTitle)),
              Row(
                children: [
                  if (_currentStep > 0) ...[
                    Expanded(
                      child: AppButton(
                        text: 'Back',
                        variant: AppButtonVariant.outline,
                        onPressed: () => setState(() => _currentStep--),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  Expanded(
                    child: AppButton(
                      text: _currentStep == _steps.length - 1
                          ? 'Add to Bill (₹${(effectivePrice * _quantity).toStringAsFixed(2)})'
                          : 'Next Step',
                      variant: AppButtonVariant.primary,
                      onPressed: _canProceed
                          ? () {
                              if (_currentStep < _steps.length - 1) {
                                setState(() {
                                  _currentStep++;
                                  // Trim serial selection if quantity decreased
                                  final needed = _quantity.round();
                                  if (_selectedSerialModels.length > needed) {
                                    _selectedSerialModels.removeRange(
                                      needed,
                                      _selectedSerialModels.length,
                                    );
                                  }
                                });
                              } else {
                                _finishAndAdd();
                              }
                            }
                          : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepContent(String step) {
    switch (step) {
      case 'Variant':
        return RadioGroup<String>(
          groupValue: _selectedVariant?.id,
          onChanged: (val) {
            if (val == null) return;
            final found = widget.product.variants
                .where((e) => e.id == val)
                .firstOrNull;
            if (found != null) {
              setState(() {
                _selectedVariant = found;
                _selectedSerialModels.clear();
              });
            }
          },
          child: ListView.builder(
            itemCount: widget.product.variants.length,
            itemBuilder: (context, idx) {
              final v = widget.product.variants[idx];
              final isSelected = _selectedVariant?.id == v.id;
              final outOfStock = widget.product.haveTracking && v.stock <= 0;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: outOfStock
                      ? AppColors.surfaceMuted
                      : (isSelected
                            ? AppColors.primary.withValues(alpha: 0.05)
                            : AppColors.background),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected ? AppColors.primary : AppColors.border,
                  ),
                ),
                child: ListTile(
                  enabled: !outOfStock,
                  title: Text(
                    v.displayName,
                    style: AppTypography.bodyMedium.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    outOfStock
                        ? 'Out of Stock · SKU: ${v.sku}'
                        : 'Stock: ${v.stock.toStringAsFixed(0)} · SKU: ${v.sku}',
                    style: AppTypography.caption.copyWith(
                      color: outOfStock
                          ? AppColors.error
                          : AppColors.textSecondary,
                    ),
                  ),
                  trailing: Text(
                    '₹${v.sellingPrice.toStringAsFixed(2)}',
                    style: AppTypography.monoBold,
                  ),
                  leading: Radio<String>(value: v.id),
                  onTap: outOfStock
                      ? null
                      : () => setState(() {
                          _selectedVariant = v;
                          _selectedSerialModels.clear();
                        }),
                ),
              );
            },
          ),
        );

      case 'Batch':
        return RadioGroup<String>(
          groupValue: _selectedBatch?.id,
          onChanged: (val) {
            if (val == null) return;
            final found = widget.product.batches
                .where((e) => e.id == val)
                .firstOrNull;
            if (found != null) {
              setState(() {
                _selectedBatch = found;
                _selectedSerialModels.clear();
              });
            }
          },
          child: ListView.builder(
            itemCount: widget.product.batches.length,
            itemBuilder: (context, idx) {
              final b = widget.product.batches[idx];
              final isSelected = _selectedBatch?.id == b.id;
              final outOfStock =
                  widget.product.haveTracking && b.currentQty <= 0;
              final expStr = DateFormat('dd MMM yyyy').format(b.expDate);
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: outOfStock
                      ? AppColors.surfaceMuted
                      : (isSelected
                            ? AppColors.info.withValues(alpha: 0.05)
                            : AppColors.background),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected ? AppColors.info : AppColors.border,
                  ),
                ),
                child: ListTile(
                  enabled: !outOfStock,
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Batch: ${b.batchNumber}',
                          style: AppTypography.bodyMedium.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (b.isExpired)
                        Text(
                          'EXPIRED',
                          style: AppTypography.caption.copyWith(
                            color: AppColors.error,
                            fontWeight: FontWeight.bold,
                            fontSize: 10,
                          ),
                        )
                      else if (b.isNearExpiry)
                        Text(
                          'NEAR EXPIRY',
                          style: AppTypography.caption.copyWith(
                            color: AppColors.warning,
                            fontWeight: FontWeight.bold,
                            fontSize: 10,
                          ),
                        ),
                    ],
                  ),
                  subtitle: Text(
                    'Expires: $expStr · Qty: ${b.currentQty.toStringAsFixed(b.currentQty % 1 == 0 ? 0 : 2)}',
                    style: AppTypography.caption.copyWith(
                      color: outOfStock
                          ? AppColors.error
                          : AppColors.textSecondary,
                    ),
                  ),
                  trailing: Text(
                    '₹${effectivePrice.toStringAsFixed(2)}',
                    style: AppTypography.monoBold,
                  ),
                  leading: Radio<String>(value: b.id),
                  onTap: outOfStock
                      ? null
                      : () => setState(() {
                          _selectedBatch = b;
                          _selectedSerialModels.clear();
                        }),
                ),
              );
            },
          ),
        );

      case 'Serials':
        final available = _matchingAvailableSerials;
        final needed = _quantity.round();
        final hasInvalidSerialIds = _selectedSerialModels.any(
          (s) => s.id.trim().isEmpty || s.id.startsWith('ser-'),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Select $needed Serial Number(s):',
                  style: AppTypography.bodySmall.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '${_selectedSerialModels.length} / $needed selected',
                  style: AppTypography.caption.copyWith(
                    fontWeight: FontWeight.bold,
                    color: _selectedSerialModels.length == needed
                        ? AppColors.success
                        : AppColors.warning,
                  ),
                ),
              ],
            ),
            if (hasInvalidSerialIds) ...[
              const SizedBox(height: 6),
              Text(
                'One or more serials lack a valid backend serial identifier and cannot be reserved.',
                style: AppTypography.caption.copyWith(color: AppColors.error),
              ),
            ],
            const SizedBox(height: 8),
            Expanded(
              child: available.isEmpty
                  ? Center(
                      child: Text(
                        'No available serial numbers in stock for this selection.',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: available.map((serialObj) {
                          final isSel = _selectedSerialModels.any(
                            (s) => s.serialNumber == serialObj.serialNumber,
                          );
                          return FilterChip(
                            label: Text(
                              serialObj.serialNumber,
                              style: AppTypography.caption.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            selected: isSel,
                            onSelected: (selected) {
                              setState(() {
                                if (selected) {
                                  if (_selectedSerialModels.length < needed) {
                                    _selectedSerialModels.add(serialObj);
                                  }
                                } else {
                                  _selectedSerialModels.removeWhere(
                                    (s) =>
                                        s.serialNumber ==
                                        serialObj.serialNumber,
                                  );
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ),
            ),
          ],
        );

      case 'Quantity':
      default:
        final maxAllowed = widget.product.haveTracking
            ? effectiveStock
            : 9999.0;
        final canIncrease = maxAllowed > 0 && _quantity < maxAllowed;
        final unitOptions = <(String name, double factor)>[
          (widget.product.unit, 1.0),
          ...widget.product.subUnits.map((su) => (su.name, su.factor)),
        ];

        return Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.product.subUnits.isNotEmpty && !_hasSerialStep) ...[
                  Text(
                    'Selling Unit',
                    style: AppTypography.caption.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: unitOptions.map((opt) {
                      final selected = _selectedUnit == opt.$1;
                      return ChoiceChip(
                        label: Text(
                          opt.$2 == 1.0 ? opt.$1 : '${opt.$1} (${opt.$2}x)',
                        ),
                        selected: selected,
                        onSelected: (_) {
                          setState(() {
                            _selectedUnit = opt.$1;
                            _unitFactor = opt.$2;
                            final newMax = effectiveStock;
                            if (newMax > 0 && _quantity > newMax) {
                              _quantity = newMax;
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                ],
                Text('Adjust Quantity', style: AppTypography.h4),
                const SizedBox(height: 16),
                if (widget.product.haveTracking && maxAllowed <= 0)
                  Text(
                    'Out of Stock (0 available)',
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.error,
                      fontWeight: FontWeight.bold,
                    ),
                  )
                else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton.filledTonal(
                        icon: const Icon(Icons.remove),
                        onPressed: _quantity <= 1
                            ? null
                            : () => setState(
                                () => _setQuantity(
                                  (_quantity - 1).clamp(1.0, maxAllowed),
                                ),
                              ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 104,
                        child: TextField(
                          controller: _qtyCtrl,
                          focusNode: _qtyFocusNode,
                          textAlign: TextAlign.center,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          textInputAction: TextInputAction.done,
                          style: AppTypography.h2.copyWith(fontSize: 28),
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 8,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onChanged: (raw) {
                            final parsed = double.tryParse(raw.trim());
                            if (parsed == null || parsed <= 0) return;
                            setState(() {
                              _setQuantity(
                                parsed.clamp(1.0, maxAllowed),
                                updateText: false,
                              );
                            });
                          },
                          onSubmitted: (_) {
                            setState(() {
                              _setQuantity(_quantity.clamp(1.0, maxAllowed));
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      IconButton.filledTonal(
                        icon: const Icon(Icons.add),
                        onPressed: !canIncrease
                            ? null
                            : () => setState(
                                () => _setQuantity(
                                  (_quantity + 1).clamp(1.0, maxAllowed),
                                ),
                              ),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                Text(
                  widget.product.haveTracking
                      ? 'Available In Stock: ${maxAllowed.toStringAsFixed(0)} $_selectedUnit'
                      : 'Stock Not Tracked · $_selectedUnit',
                  style: AppTypography.caption.copyWith(
                    color: (widget.product.haveTracking && maxAllowed <= 0)
                        ? AppColors.error
                        : AppColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
    }
  }
}
