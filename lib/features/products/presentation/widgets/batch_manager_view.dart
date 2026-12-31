import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../data/models/product_model.dart';

class BatchManagerView extends StatefulWidget {
  final List<ProductBatchModel> initialBatches;
  final ValueChanged<List<ProductBatchModel>> onBatchesChanged;
  final double defaultCostPrice;

  const BatchManagerView({
    super.key,
    required this.initialBatches,
    required this.onBatchesChanged,
    required this.defaultCostPrice,
  });

  @override
  State<BatchManagerView> createState() => _BatchManagerViewState();
}

class _BatchManagerViewState extends State<BatchManagerView> {
  late List<ProductBatchModel> _batches;

  @override
  void initState() {
    super.initState();
    _batches = List.from(widget.initialBatches);
  }

  void _showAddBatchSheet() {
    final batchNumCtrl = TextEditingController(
      text: 'BATCH-${DateTime.now().year}-${_batches.length + 1}',
    );
    DateTime mfgDate = DateTime.now().subtract(const Duration(days: 5));
    DateTime expDate = DateTime.now().add(const Duration(days: 180));
    final qtyCtrl = TextEditingController(text: '10');
    final costCtrl = TextEditingController(
      text: widget.defaultCostPrice.toStringAsFixed(0),
    );
    String? validationError;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final bottomInset = MediaQuery.of(context).viewInsets.bottom;
            return Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: SafeArea(
                top: false,
                bottom: bottomInset == 0,
                child: Container(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.85,
                  ),
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: const BoxDecoration(
                    color: AppColors.background,
                    borderRadius: AppRadii.roundedSheet,
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Add New Inventory Batch',
                                style: AppTypography.titleMedium.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.of(ctx).pop(),
                            ),
                          ],
                        ),
                        const Divider(),
                        if (validationError != null) ...[
                          Container(
                            padding: const EdgeInsets.all(AppSpacing.xs),
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusSm,
                              ),
                            ),
                            child: Text(
                              validationError!,
                              style: AppTypography.caption.copyWith(
                                color: AppColors.error,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                        ],
                        AppTextField(
                          controller: batchNumCtrl,
                          label: 'Batch Number *',
                          hint: 'e.g. B-2024-001',
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(
                                  Icons.calendar_today,
                                  size: 16,
                                ),
                                label: Text(
                                  'Mfg: ${DateFormat('dd/MM/yy').format(mfgDate)}',
                                ),
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: mfgDate,
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime.now(),
                                  );
                                  if (picked != null) {
                                    setSheetState(() => mfgDate = picked);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.event_busy, size: 16),
                                label: Text(
                                  'Exp: ${DateFormat('dd/MM/yy').format(expDate)}',
                                ),
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: expDate,
                                    firstDate: DateTime.now().subtract(
                                      const Duration(days: 365),
                                    ),
                                    lastDate: DateTime(2035),
                                  );
                                  if (picked != null) {
                                    setSheetState(() => expDate = picked);
                                  }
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
                                controller: qtyCtrl,
                                label: 'Batch Quantity *',
                                keyboardType: TextInputType.number,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: AppTextField(
                                controller: costCtrl,
                                label: 'Cost Price (₹)',
                                keyboardType: TextInputType.number,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppButton(
                          text: 'Add Batch',
                          variant: ButtonVariant.primary,
                          onPressed: () {
                            final bNum = batchNumCtrl.text.trim();
                            if (bNum.isEmpty) {
                              setSheetState(
                                () => validationError =
                                    'Batch number is required',
                              );
                              return;
                            }
                            if (!expDate.isAfter(mfgDate)) {
                              setSheetState(
                                () => validationError =
                                    'Expiry Date must be strictly after Manufacturing Date',
                              );
                              return;
                            }
                            final qty =
                                double.tryParse(qtyCtrl.text.trim()) ?? 0;
                            if (qty <= 0) {
                              setSheetState(
                                () => validationError =
                                    'Quantity must be greater than 0',
                              );
                              return;
                            }
                            final cost =
                                double.tryParse(costCtrl.text.trim()) ??
                                widget.defaultCostPrice;

                            final newBatch = ProductBatchModel(
                              id: 'bat-${DateTime.now().millisecondsSinceEpoch}',
                              batchNumber: bNum,
                              mfgDate: mfgDate,
                              expDate: expDate,
                              initialQty: qty,
                              currentQty: qty,
                              costPrice: cost,
                            );

                            setState(() {
                              _batches.add(newBatch);
                            });
                            widget.onBatchesChanged(_batches);
                            Navigator.of(ctx).pop();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _removeBatch(int index) {
    setState(() {
      _batches.removeAt(index);
    });
    widget.onBatchesChanged(_batches);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Batch & Expiry Tracking (${_batches.length})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.titleSmall.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add Batch'),
              onPressed: _showAddBatchSheet,
            ),
          ],
        ),
        if (_batches.isEmpty)
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              border: Border.all(color: AppColors.border),
            ),
            child: Center(
              child: Text(
                'No batches added yet. Tap "Add Batch" to register stock with manufacturing & expiry dates.',
                style: AppTypography.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _batches.length,
            separatorBuilder: (context, index) =>
                const SizedBox(height: AppSpacing.xs),
            itemBuilder: (context, index) {
              final b = _batches[index];
              return AppCard(
                padding: const EdgeInsets.all(AppSpacing.xs),
                child: Row(
                  children: [
                    Icon(
                      Icons.inventory_2_outlined,
                      size: 24,
                      color: b.isExpired
                          ? AppColors.error
                          : b.isNearExpiry
                          ? AppColors.warning
                          : AppColors.primary,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  b.batchNumber,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.bodySmall.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              if (b.isExpired)
                                const StatusBadge(
                                  label: 'EXPIRED',
                                  style: PurchaseStatusColors.cancelled,
                                  compact: true,
                                )
                              else if (b.isNearExpiry)
                                StatusBadge(
                                  label: 'Exp in ${b.daysUntilExpiry}d',
                                  style: StockStatusColors.lowStock,
                                  compact: true,
                                )
                              else
                                StatusBadge.product(
                                  isActive: true,
                                  compact: true,
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Mfg: ${DateFormat('dd MMM yyyy').format(b.mfgDate)} | Exp: ${DateFormat('dd MMM yyyy').format(b.expDate)}',
                            style: AppTypography.caption.copyWith(
                              color: AppColors.textSecondary,
                              fontSize: 10,
                            ),
                          ),
                          Text(
                            'Qty: ${b.currentQty.toInt()} units • Cost: ₹${b.costPrice.toStringAsFixed(0)}',
                            style: AppTypography.caption.copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: AppColors.error,
                      ),
                      onPressed: () => _removeBatch(index),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
