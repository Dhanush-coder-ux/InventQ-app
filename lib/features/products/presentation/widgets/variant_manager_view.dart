import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../data/models/product_model.dart';

class VariantManagerView extends StatefulWidget {
  final String baseSku;
  final double defaultSellingPrice;
  final double defaultCostPrice;
  final double? defaultMrp;
  final bool trackStock;
  final bool showOpeningStock;
  final List<ProductVariantModel> initialVariants;
  final ValueChanged<List<ProductVariantModel>> onVariantsChanged;

  const VariantManagerView({
    super.key,
    required this.baseSku,
    required this.defaultSellingPrice,
    required this.defaultCostPrice,
    this.defaultMrp,
    this.trackStock = false,
    this.showOpeningStock = true,
    required this.initialVariants,
    required this.onVariantsChanged,
  });

  @override
  State<VariantManagerView> createState() => _VariantManagerViewState();
}

class _VariantManagerViewState extends State<VariantManagerView> {
  // Attributes map: e.g. {'Size': ['S', 'M', 'L'], 'Color': ['Black', 'Blue']}
  final Map<String, List<String>> _attributes = {};
  final TextEditingController _attrNameController = TextEditingController();
  final TextEditingController _attrValController = TextEditingController();
  String? _selectedAttrForVal;

  late List<ProductVariantModel> _variants;
  late final Set<String> _initialVariantIds;

  @override
  void initState() {
    super.initState();
    _variants = List.from(widget.initialVariants);
    _initialVariantIds = _variants.map((variant) => variant.id).toSet();
    _extractAttributesFromInitial();
  }

  void _extractAttributesFromInitial() {
    for (final v in _variants) {
      v.attributes.forEach((k, val) {
        if (!_attributes.containsKey(k)) {
          _attributes[k] = [];
        }
        if (!_attributes[k]!.contains(val)) {
          _attributes[k]!.add(val);
        }
      });
    }
    if (_attributes.isNotEmpty) {
      _selectedAttrForVal = _attributes.keys.first;
    }
  }

  void _applyPreset(String preset) {
    setState(() {
      _attributes.clear();
      if (preset == 'Apparel') {
        _attributes['Size'] = ['S', 'M', 'L', 'XL'];
        _attributes['Color'] = ['Black', 'Navy', 'White'];
      } else if (preset == 'Footwear') {
        _attributes['Size'] = ['UK 7', 'UK 8', 'UK 9', 'UK 10'];
        _attributes['Color'] = ['Black', 'Grey'];
      } else if (preset == 'Electronics') {
        _attributes['Storage'] = ['128GB', '256GB'];
        _attributes['Color'] = ['Midnight', 'Starlight'];
      }
      _selectedAttrForVal = _attributes.keys.isNotEmpty ? _attributes.keys.first : null;
    });
    _generateCombinations();
  }

  void _addAttributeName() {
    final name = _attrNameController.text.trim();
    if (name.isNotEmpty && !_attributes.containsKey(name)) {
      setState(() {
        _attributes[name] = [];
        _selectedAttrForVal = name;
        _attrNameController.clear();
      });
    }
  }

  void _addAttributeValue() {
    final val = _attrValController.text.trim();
    if (val.isNotEmpty && _selectedAttrForVal != null) {
      setState(() {
        if (!_attributes[_selectedAttrForVal]!.contains(val)) {
          _attributes[_selectedAttrForVal]!.add(val);
        }
        _attrValController.clear();
      });
    }
  }

  void _removeAttributeValue(String attr, String val) {
    setState(() {
      _attributes[attr]?.remove(val);
      if (_attributes[attr]?.isEmpty ?? false) {
        _attributes.remove(attr);
        if (_selectedAttrForVal == attr) {
          _selectedAttrForVal = _attributes.keys.isNotEmpty ? _attributes.keys.first : null;
        }
      }
    });
  }

  void _generateCombinations() {
    if (_attributes.isEmpty) return;

    List<Map<String, String>> cartesian(List<String> keys, int index) {
      if (index >= keys.length) return [{}];
      final currentKey = keys[index];
      final values = _attributes[currentKey] ?? [];
      if (values.isEmpty) return cartesian(keys, index + 1);

      final nextCombos = cartesian(keys, index + 1);
      final List<Map<String, String>> result = [];
      for (final val in values) {
        for (final combo in nextCombos) {
          result.add({currentKey: val, ...combo});
        }
      }
      return result;
    }

    final keys = _attributes.keys.toList();
    final combos = cartesian(keys, 0);

    final baseSku = widget.baseSku.trim().isNotEmpty ? widget.baseSku.trim() : 'PROD';
    final Set<String> generatedSkus = {};

    final List<ProductVariantModel> newVariants = [];
    for (int i = 0; i < combos.length; i++) {
      final combo = combos[i];
      // Generate clean unique SKU suffix
      final suffix = combo.values.map((v) => v.replaceAll(' ', '').toUpperCase()).join('-');
      var candidateSku = '$baseSku-$suffix';
      int counter = 1;
      while (generatedSkus.contains(candidateSku)) {
        candidateSku = '$baseSku-$suffix-$counter';
        counter++;
      }
      generatedSkus.add(candidateSku);

      // Check if existing variant matched this combination
      final existing = _variants.firstWhere(
        (v) => _areMapsEqual(v.attributes, combo),
        orElse: () => ProductVariantModel(
          id: 'var-gen-${DateTime.now().millisecondsSinceEpoch}-$i',
          sku: candidateSku,
          attributes: combo,
          sellingPrice: widget.defaultSellingPrice,
          costPrice: widget.defaultCostPrice,
          mrp: widget.defaultMrp,
          stock: 0,
          reorderPoint: 1,
          isActive: true,
        ),
      );

      newVariants.add(existing.copyWith(sku: candidateSku));
    }

    setState(() {
      _variants = newVariants;
    });
    widget.onVariantsChanged(_variants);
  }

  bool _areMapsEqual(Map<String, String> a, Map<String, String> b) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (b[k] != a[k]) return false;
    }
    return true;
  }

  void _updateVariant(int index, ProductVariantModel updated) {
    setState(() {
      _variants[index] = updated;
    });
    widget.onVariantsChanged(_variants);
  }

  void _removeVariant(int index) {
    setState(() {
      _variants.removeAt(index);
    });
    widget.onVariantsChanged(_variants);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Presets
        Wrap(
          spacing: AppSpacing.xxs,
          runSpacing: AppSpacing.xxs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Quick Presets: ', style: AppTypography.caption),
            _buildPresetChip('Apparel'),
            _buildPresetChip('Footwear'),
            _buildPresetChip('Electronics'),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),

        // Attribute Builder Card
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '1. Define Attributes & Options',
                style: AppTypography.titleSmall.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryDark,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),

              // Add Attribute Name
              Row(
                children: [
                  Expanded(
                    child: AppTextField(
                      controller: _attrNameController,
                      hint: 'e.g. Size, Color, Storage',
                      label: 'Attribute Name',
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: AppButton(
                      text: 'Add',
                      variant: ButtonVariant.outline,
                      onPressed: _addAttributeName,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),

              // Add Attribute Value
              if (_attributes.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                  initialValue: _selectedAttrForVal,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'For Attribute'),
                  items: _attributes.keys
                      .map((k) => DropdownMenuItem(value: k, child: Text(k)))
                      .toList(),
                  onChanged: (val) => setState(() => _selectedAttrForVal = val),
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _attrValController,
                        hint: 'e.g. XL, Navy',
                        label: 'Option Value',
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: AppButton(
                        text: 'Add Option',
                        variant: ButtonVariant.primary,
                        onPressed: _addAttributeValue,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),

                // Display Active Attributes & Chips
                ..._attributes.entries.map((entry) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 80,
                          child: Text(
                            '${entry.key}:',
                            style: AppTypography.captionBold.copyWith(
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: entry.value.map((val) {
                              return Chip(
                                label: Text(val),
                                onDeleted: () => _removeAttributeValue(entry.key, val),
                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                padding: EdgeInsets.zero,
                                labelStyle: const TextStyle(fontSize: 11),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: AppSpacing.xs),

                // Generate button
                AppButton(
                  text: 'Generate Cartesian Combinations',
                  icon: const Icon(Icons.sync, color: Colors.white, size: 16),
                  variant: ButtonVariant.primary,
                  onPressed: _generateCombinations,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),

        // Generated Variants Matrix
        if (_variants.isNotEmpty) ...[
          Text(
            '2. Variant Combinations (${_variants.length})',
            style: AppTypography.titleSmall.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _variants.length,
            separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.xs),
            itemBuilder: (context, index) {
              final v = _variants[index];
              return _buildVariantRow(index, v);
            },
          ),
        ],
      ],
    );
  }

  Widget _buildPresetChip(String name) {
    return ActionChip(
      label: Text(name),
      onPressed: () => _applyPreset(name),
      labelStyle: const TextStyle(fontSize: 10, color: AppColors.primary),
      padding: EdgeInsets.zero,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _buildVariantRow(int index, ProductVariantModel v) {
    final isExisting = _initialVariantIds.contains(v.id);
    String priceText(double value) => value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toString();
    final sellingPrice = priceText(v.sellingPrice);
    final costPrice = priceText(v.costPrice);
    final stock = v.stock.toInt().toString();
    return AppCard(
      key: ValueKey(v.id),
      padding: const EdgeInsets.all(AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Text(
                  v.displayName,
                  style: AppTypography.captionBold.copyWith(
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'SKU: ${v.sku}',
                  style: AppTypography.caption.copyWith(
                    fontFamily: AppTypography.fontMono,
                    fontSize: 11,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 18, color: AppColors.error),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () => _removeVariant(index),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  initialValue: v.sku,
                  decoration: const InputDecoration(
                    labelText: 'Variant SKU',
                    hintText: 'Unique SKU',
                  ),
                  onChanged: (val) =>
                      _updateVariant(index, v.copyWith(sku: val.trim())),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: TextFormField(
                  initialValue: v.barcode ?? '',
                  decoration: const InputDecoration(
                    labelText: 'Variant Barcode',
                    hintText: 'Optional EAN/UPC',
                  ),
                  onChanged: (val) =>
                      _updateVariant(index, v.copyWith(barcode: val.trim())),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  initialValue: isExisting ? sellingPrice : null,
                  decoration: InputDecoration(
                    labelText: 'Sell Price (₹)',
                    hintText: isExisting ? null : sellingPrice,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  validator: (val) {
                    final d = double.tryParse((val ?? '').trim());
                    if (!widget.trackStock && (d == null || d <= 0)) {
                      return 'Required > 0';
                    }
                    if (v.mrp != null && v.mrp! > 0 && d != null && d > v.mrp!) {
                      return '≤ MRP';
                    }
                    return null;
                  },
                  onChanged: (val) {
                    final d = double.tryParse(val) ?? v.sellingPrice;
                    _updateVariant(index, v.copyWith(sellingPrice: d));
                  },
                ),
              ),
              if (!widget.trackStock) ...[
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: TextFormField(
                  initialValue: isExisting ? costPrice : null,
                  decoration: InputDecoration(
                    labelText: 'Cost Price (₹)',
                    hintText: isExisting ? null : costPrice,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (val) {
                    final d = double.tryParse(val) ?? v.costPrice;
                    _updateVariant(index, v.copyWith(costPrice: d));
                  },
                ),
              ),
              ],
              if (widget.showOpeningStock) ...[
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: TextFormField(
                  initialValue: isExisting ? stock : null,
                  decoration: InputDecoration(
                    labelText: 'Stock',
                    hintText: isExisting ? null : stock,
                  ),
                  keyboardType: TextInputType.number,
                  onChanged: (val) {
                    final d = double.tryParse(val) ?? v.stock;
                    _updateVariant(index, v.copyWith(stock: d));
                  },
                ),
              ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  initialValue: isExisting && v.mrp != null ? priceText(v.mrp!) : null,
                  decoration: const InputDecoration(labelText: 'Variant MRP (₹)'),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (value) {
                    if (value.isEmpty) {
                      _updateVariant(index, v.copyWith(clearMrp: true));
                      return;
                    }
                    final price = double.tryParse(value);
                    if (price != null && price.isFinite && price >= 0) {
                      _updateVariant(index, v.copyWith(mrp: price));
                    }
                  },
                ),
              ),
              if (widget.trackStock) ...[
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: TextFormField(
                    initialValue: isExisting ? priceText(v.reorderPoint) : null,
                    decoration: const InputDecoration(labelText: 'Variant Reorder Point', hintText: '1'),
                    keyboardType: TextInputType.number,
                    onChanged: (value) {
                      final point = int.tryParse(value);
                      if (point != null && point >= 0) {
                        _updateVariant(index, v.copyWith(reorderPoint: point.toDouble()));
                      }
                    },
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          if (isExisting && (!widget.trackStock || v.stock > 0)) ...[
            Row(
              children: [
                const Icon(
                  Icons.toggle_on_outlined,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Active',
                    style: AppTypography.captionBold,
                  ),
                ),
                Switch.adaptive(
                  value: v.isActive,
                  activeTrackColor: AppColors.primary,
                  onChanged: (val) {
                    if (!val && widget.trackStock && v.stock > 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Cannot deactivate variant while stock is ${v.stock.toInt()}. Stock must be 0 first.',
                          ),
                          backgroundColor: AppColors.error,
                        ),
                      );
                      return;
                    }
                    _updateVariant(index, v.copyWith(isActive: val));
                  },
                ),
              ],
            ),
            const SizedBox(height: 2),
          ],
          if (!isExisting || !widget.trackStock || v.stock > 0)
            Row(
              children: [
                const Icon(
                  Icons.storefront_outlined,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Visible on Digital Store',
                    style: AppTypography.captionBold,
                  ),
                ),
                Switch.adaptive(
                  value: v.visibleOnline,
                  activeTrackColor: AppColors.primary,
                  onChanged: (val) =>
                      _updateVariant(index, v.copyWith(visibleOnline: val)),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
