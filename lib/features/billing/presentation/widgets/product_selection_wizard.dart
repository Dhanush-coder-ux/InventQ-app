import 'package:flutter/material.dart';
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

  const ProductSelectionWizard({
    super.key,
    required this.product,
    required this.onAddToCart,
  });

  @override
  State<ProductSelectionWizard> createState() => _ProductSelectionWizardState();
}

class _ProductSelectionWizardState extends State<ProductSelectionWizard> {
  int _currentStep = 0;
  late List<String> _steps;

  ProductVariantModel? _selectedVariant;
  ProductBatchModel? _selectedBatch;
  final List<String> _selectedSerials = [];
  double _quantity = 1.0;

  @override
  void initState() {
    super.initState();
    _steps = [];
    if (widget.product.hasVariants && widget.product.variants.isNotEmpty) {
      _steps.add('Variant');
    }
    if (widget.product.hasBatches && widget.product.batches.isNotEmpty) {
      _steps.add('Batch');
    }
    if (widget.product.hasSerials && widget.product.serials.isNotEmpty) {
      _steps.add('Serials');
    }
    _steps.add('Quantity');

    if (widget.product.variants.isNotEmpty) {
      _selectedVariant = widget.product.variants.first;
    }
    if (widget.product.batches.isNotEmpty) {
      _selectedBatch = widget.product.batches.first;
    }
  }

  double get effectivePrice {
    if (_selectedVariant != null && _selectedVariant!.sellingPrice > 0) {
      return _selectedVariant!.sellingPrice;
    }
    return widget.product.sellPrice;
  }

  double get effectiveStock {
    if (_selectedBatch != null) return _selectedBatch!.currentQty;
    if (_selectedVariant != null) return _selectedVariant!.stock;
    return widget.product.totalStock;
  }

  void _finishAndAdd() {
    final finalItem = CartItemModel(
      id: 'cart-item-${DateTime.now().millisecondsSinceEpoch}',
      inventoryId: widget.product.id,
      name: widget.product.name,
      code: _selectedVariant?.sku ?? widget.product.barcode,
      price: effectivePrice,
      qty: _quantity,
      mrp: _selectedVariant?.mrp ?? widget.product.mrp,
      costPrice: _selectedVariant?.costPrice ?? _selectedBatch?.costPrice ?? widget.product.costPrice,
      gstRate: double.tryParse(widget.product.gstRate.replaceAll('%', '').trim()) ?? 0.0,
      variantId: _selectedVariant?.id,
      variantName: _selectedVariant?.displayName,
      batchId: _selectedBatch?.id,
      batchNumber: _selectedBatch?.batchNumber,
      expiryDate: _selectedBatch?.expDate,
      serialNumbers: List<String>.from(_selectedSerials),
      unit: widget.product.unit,
      maxStock: effectiveStock,
    );

    widget.onAddToCart(finalItem);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final currentStepTitle = _steps[_currentStep];

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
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

          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.product.name, style: AppTypography.h3, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text('SKU: ${widget.product.sku}', style: AppTypography.caption),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 20, color: AppColors.textSecondary),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Steps Progress Indicator
          Row(
            children: List.generate(_steps.length, (idx) {
              final isCurrent = idx == _currentStep;
              final isPast = idx < _currentStep;
              return Expanded(
                child: Container(
                  height: 4,
                  margin: EdgeInsets.only(right: idx < _steps.length - 1 ? 4 : 0),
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
            style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, color: AppColors.primary),
          ),
          const SizedBox(height: AppSpacing.md),

          // Step Content
          Expanded(
            child: _buildStepContent(currentStepTitle),
          ),

          // Navigation buttons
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
                  onPressed: () {
                    if (_currentStep < _steps.length - 1) {
                      setState(() => _currentStep++);
                    } else {
                      _finishAndAdd();
                    }
                  },
                ),
              ),
            ],
          ),
        ],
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
            final found = widget.product.variants.where((e) => e.id == val).firstOrNull;
            if (found != null) setState(() => _selectedVariant = found);
          },
          child: ListView.builder(
            itemCount: widget.product.variants.length,
            itemBuilder: (context, idx) {
              final v = widget.product.variants[idx];
              final isSelected = _selectedVariant?.id == v.id;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary.withValues(alpha: 0.05) : AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: isSelected ? AppColors.primary : AppColors.border),
                ),
                child: ListTile(
                  title: Text(v.displayName, style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.bold)),
                  subtitle: Text('Stock: ${v.stock.toStringAsFixed(0)} · SKU: ${v.sku}', style: AppTypography.caption),
                  trailing: Text('₹${v.sellingPrice.toStringAsFixed(2)}', style: AppTypography.monoBold),
                  leading: Radio<String>(
                    value: v.id,
                  ),
                  onTap: () => setState(() => _selectedVariant = v),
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
            final found = widget.product.batches.where((e) => e.id == val).firstOrNull;
            if (found != null) setState(() => _selectedBatch = found);
          },
          child: ListView.builder(
            itemCount: widget.product.batches.length,
            itemBuilder: (context, idx) {
              final b = widget.product.batches[idx];
              final isSelected = _selectedBatch?.id == b.id;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.info.withValues(alpha: 0.05) : AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: isSelected ? AppColors.info : AppColors.border),
                ),
                child: ListTile(
                  title: Text('Batch: ${b.batchNumber}', style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.bold)),
                  subtitle: Text('Expires: ${b.expDate.toString().split(' ').first} · Qty: ${b.currentQty}', style: AppTypography.caption),
                  trailing: Text('₹${effectivePrice.toStringAsFixed(2)}', style: AppTypography.monoBold),
                  leading: Radio<String>(
                    value: b.id,
                  ),
                  onTap: () => setState(() => _selectedBatch = b),
                ),
              );
            },
          ),
        );

      case 'Serials':
        final allSerials = widget.product.serials
            .where((s) => s.status == SerialStatus.available)
            .map((s) => s.serialNumber)
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Select ${_quantity.toStringAsFixed(0)} Serial Numbers:',
              style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: allSerials.isEmpty
                  ? Center(child: Text('No serial numbers configured', style: AppTypography.caption))
                  : Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: allSerials.map((sn) {
                        final isSel = _selectedSerials.contains(sn);
                        return FilterChip(
                          label: Text(sn, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold)),
                          selected: isSel,
                          onSelected: (selected) {
                            setState(() {
                              if (selected) {
                                if (_selectedSerials.length < _quantity) {
                                  _selectedSerials.add(sn);
                                }
                              } else {
                                _selectedSerials.remove(sn);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
            ),
          ],
        );

      case 'Quantity':
      default:
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('Adjust Quantity', style: AppTypography.h4),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton.filledTonal(
                  icon: const Icon(Icons.remove),
                  onPressed: () => setState(() => _quantity = (_quantity - 1).clamp(1.0, effectiveStock)),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    _quantity.toStringAsFixed(0),
                    style: AppTypography.h1.copyWith(fontSize: 32),
                  ),
                ),
                IconButton.filledTonal(
                  icon: const Icon(Icons.add),
                  onPressed: () => setState(() => _quantity = (_quantity + 1).clamp(1.0, effectiveStock)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Available In Stock: ${effectiveStock.toStringAsFixed(0)} ${widget.product.unit}',
              style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
            ),
          ],
        );
    }
  }
}
