import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../products/data/models/product_model.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../../data/models/purchase_model.dart';
import '../../data/providers/purchase_sync_helper.dart';
import '../../data/repositories/purchase_repository.dart';
import '../../utils/purchase_calculator.dart';

class PurchaseReturnSheet extends ConsumerStatefulWidget {
  final PurchaseModel purchase;

  const PurchaseReturnSheet({super.key, required this.purchase});

  static Future<bool?> show(BuildContext context, PurchaseModel purchase) {
    return AppBottomSheet.show<bool>(
      context: context,
      title: 'Purchase Return · ${purchase.uiId}',
      child: PurchaseReturnSheet(purchase: purchase),
    );
  }

  @override
  ConsumerState<PurchaseReturnSheet> createState() => _PurchaseReturnSheetState();
}

class _PurchaseReturnSheetState extends ConsumerState<PurchaseReturnSheet> {
  static const List<String> _reasons = [
    'Damaged Goods',
    'Wrong Item Received',
    'Expired Stock',
    'Quality Issue',
    'Overstock / Unsold',
    'Other',
  ];

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  int _step = 0;
  final Map<String, double> _qtyByItemId = {};
  final Map<String, double> _stockByItemId = {};
  bool _loadedStock = false;
  String _reason = _reasons.first;
  final _notesCtrl = TextEditingController();
  PurchasePaymentMethod _refundMethod = PurchasePaymentMethod.cash;
  bool _submitting = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _loadCurrentStocks();
  }

  Future<void> _loadCurrentStocks() async {
    final prodRepo = ref.read(productRepositoryProvider);
    final cache = <String, ProductModel?>{};
    for (final item in widget.purchase.items) {
      final p = cache.containsKey(item.productId)
          ? cache[item.productId]
          : (cache[item.productId] =
              await prodRepo.getProductById(item.productId));
      _stockByItemId[item.id] = _resolveItemStock(p, item);
    }
    if (mounted) setState(() => _loadedStock = true);
  }

  double _resolveItemStock(ProductModel? p, PurchaseItemModel item) {
    if (p == null) return item.quantity;
    if (item.batchId != null && item.batchId!.isNotEmpty) {
      for (final b in p.batches) {
        if (b.id == item.batchId) return b.currentQty;
      }
    }
    if (item.batchNumber != null && item.batchNumber!.trim().isNotEmpty) {
      final target = item.batchNumber!.trim().toLowerCase();
      for (final b in p.batches) {
        if (b.batchNumber.trim().toLowerCase() == target) return b.currentQty;
      }
    }
    if (item.variantId != null && item.variantId!.isNotEmpty) {
      for (final v in p.variants) {
        if (v.id == item.variantId) return v.stock;
      }
    }
    return p.effectiveStock;
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  double _maxReturnable(PurchaseItemModel item) {
    final curStock = _stockByItemId[item.id] ?? item.quantity;
    return math.max(0.0, math.min(item.quantity, curStock) - item.returnedQty);
  }

  double _round2(double v) => (v * 100).round() / 100.0;

  List<PurchaseReturnItemModel> _buildReturnItems() {
    final List<PurchaseReturnItemModel> result = [];
    final isIncl = widget.purchase.gstMode == GstPricingMode.inclusive;

    for (final item in widget.purchase.items) {
      final q = _qtyByItemId[item.id] ?? 0.0;
      if (q <= 0) continue;
      final r = item.gstRate;

      // Backend pricing_infos.buy_price is stored pre-GST base even for
      // inclusive purchases (matching React PurchaseDetail.tsx).
      final unitBase = item.buyPrice;
      final double baseAmt;
      final double gstAmt;
      final double grossAmt;
      if (isIncl) {
        var unitIncl = r > 0 ? unitBase * (1.0 + r / 100.0) : unitBase;
        if ((unitIncl - unitIncl.roundToDouble()).abs() < 0.01) {
          unitIncl = unitIncl.roundToDouble();
        }
        grossAmt = _round2(q * unitIncl);
        baseAmt = r > 0 ? _round2(grossAmt / (1.0 + r / 100.0)) : grossAmt;
        gstAmt = _round2(math.max(0.0, grossAmt - baseAmt));
      } else {
        baseAmt = _round2(q * unitBase);
        gstAmt = r > 0 ? _round2(baseAmt * (r / 100.0)) : 0.0;
        grossAmt = _round2(baseAmt + gstAmt);
      }

      result.add(
        PurchaseReturnItemModel(
          purchaseItemId: item.id,
          productId: item.productId,
          variantId: item.variantId,
          productName: item.name,
          variantName: item.variantName,
          batchName: item.batchNumber,
          unit: item.unit,
          returnedQty: q,
          unitBuyPrice: _round2(unitBase),
          gstRate: r,
          baseAmount: baseAmt,
          gstAmount: gstAmt,
          lineReturnTotal: grossAmt,
        ),
      );
    }
    return result;
  }

  Future<void> _submit() async {
    final items = _buildReturnItems();
    if (items.isEmpty) {
      setState(() => _errorMsg = 'Select at least 1 item to return.');
      return;
    }

    setState(() {
      _submitting = true;
      _errorMsg = null;
    });

    try {
      final totalValue = _round2(items.fold(0.0, (s, i) => s + i.lineReturnTotal));
      final settlement = PurchaseCalculator.calculateReturnSettlement(
        returnValue: totalValue,
        purchaseOutstanding: widget.purchase.effectiveOutstanding,
      );

      await ref.read(purchaseRepositoryProvider).createPurchaseReturn(
            purchaseId: widget.purchase.id,
            items: items,
            reason: _reason,
            notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
            refundMethod: settlement.cashRefund > 0 ? _refundMethod : null,
          );

      invalidatePurchaseAndSupplierProviders(
        ref,
        supplierId: widget.purchase.supplierId,
        purchaseId: widget.purchase.id,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Purchase return recorded (${_inr.format(totalValue)})')),
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorMsg = e.toString().replaceFirst('Bad state: ', '').replaceFirst('Invalid argument(s): ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loadedStock) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final returnItems = _buildReturnItems();
    final totalReturnValue = _round2(returnItems.fold(0.0, (s, i) => s + i.lineReturnTotal));
    final totalGst = _round2(returnItems.fold(0.0, (s, i) => s + i.gstAmount));
    final settlement = PurchaseCalculator.calculateReturnSettlement(
      returnValue: totalReturnValue,
      purchaseOutstanding: widget.purchase.effectiveOutstanding,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Stepper indicator
          Row(
            children: [
              _stepChip(0, '1. Items'),
              const SizedBox(width: 6),
              _stepChip(1, '2. Reason'),
              const SizedBox(width: 6),
              _stepChip(2, '3. Settlement'),
            ],
          ),
          const SizedBox(height: 14),

          if (_errorMsg != null) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.errorBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(_errorMsg!, style: AppTypography.bodySmall.copyWith(color: AppColors.error)),
            ),
            const SizedBox(height: 10),
          ],

          if (_step == 0) ...[
            ...widget.purchase.items.map((item) {
              final maxRet = _maxReturnable(item);
              final curQty = _qtyByItemId[item.id] ?? 0.0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.name, style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600)),
                            if (item.variantName != null)
                              Text(item.variantName!, style: AppTypography.caption),
                            const SizedBox(height: 2),
                            Text(
                              'Purchased: ${item.quantity.toStringAsFixed(0)} · Returned: ${item.returnedQty.toStringAsFixed(0)} · Max: ${maxRet.toStringAsFixed(0)}',
                              style: AppTypography.caption,
                            ),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                            icon: const Icon(Icons.remove_circle_outline, size: 20),
                            onPressed: curQty <= 0
                                ? null
                                : () => setState(() {
                                      _qtyByItemId[item.id] = math.max(0.0, curQty - 1);
                                      _errorMsg = null;
                                    }),
                          ),
                          SizedBox(
                            width: 28,
                            child: Text(
                              curQty.toStringAsFixed(0),
                              textAlign: TextAlign.center,
                              style: AppTypography.monoBold,
                            ),
                          ),
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                            icon: const Icon(Icons.add_circle_outline, size: 20, color: AppColors.primary),
                            onPressed: curQty >= maxRet
                                ? null
                                : () => setState(() {
                                      _qtyByItemId[item.id] = math.min(maxRet, curQty + 1);
                                      _errorMsg = null;
                                    }),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 6),
            Text(
              'Selected Return Value: ${_inr.format(totalReturnValue)} (incl. GST ${_inr.format(totalGst)})',
              style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600),
              textAlign: TextAlign.right,
            ),
            const SizedBox(height: 14),
            AppButton(
              text: 'Next: Reason',
              isFullWidth: true,
              onPressed: totalReturnValue <= 0
                  ? null
                  : () => setState(() => _step = 1),
            ),
          ] else if (_step == 1) ...[
            Text('Select Return Reason', style: AppTypography.label),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _reasons.map((r) {
                return ChoiceChip(
                  label: Text(r),
                  selected: _reason == r,
                  selectedColor: AppColors.primaryLighter,
                  onSelected: (_) => setState(() => _reason = r),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            AppTextField(
              label: 'Notes (optional)',
              hint: 'Damage details, batch issue...',
              controller: _notesCtrl,
              maxLines: 3,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    text: 'Back',
                    variant: AppButtonVariant.outline,
                    onPressed: () => setState(() => _step = 0),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppButton(
                    text: 'Next: Settlement',
                    onPressed: () => setState(() => _step = 2),
                  ),
                ),
              ],
            ),
          ] else ...[
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  _summaryRow('Total Return Value', _inr.format(totalReturnValue)),
                  const SizedBox(height: 6),
                  _summaryRow(
                    'Adjusted Against Outstanding',
                    '−${_inr.format(settlement.adjustedAgainstOutstanding)}',
                    valueColor: AppColors.warning,
                  ),
                  const Divider(height: 18),
                  _summaryRow(
                    'Cash / Bank Refund Due',
                    _inr.format(settlement.cashRefund),
                    valueColor: AppColors.success,
                    bold: true,
                  ),
                ],
              ),
            ),
            if (settlement.cashRefund > 0) ...[
              const SizedBox(height: 14),
              Text('Refund Method', style: AppTypography.label),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  PurchasePaymentMethod.cash,
                  PurchasePaymentMethod.upi,
                  PurchasePaymentMethod.bank,
                  PurchasePaymentMethod.cheque,
                ].map((m) {
                  return ChoiceChip(
                    label: Text(m.label),
                    selected: _refundMethod == m,
                    selectedColor: AppColors.primaryLighter,
                    onSelected: (_) => setState(() => _refundMethod = m),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    text: 'Back',
                    variant: AppButtonVariant.outline,
                    onPressed: () => setState(() => _step = 1),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppButton(
                    text: 'Confirm Return',
                    isLoading: _submitting,
                    onPressed: _submit,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _stepChip(int idx, String label) {
    final active = _step == idx;
    final done = _step > idx;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? AppColors.primary
              : (done ? AppColors.primaryLighter : AppColors.surfaceMuted),
          borderRadius: BorderRadius.circular(AppRadii.md),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: AppTypography.captionBold.copyWith(
            color: active
                ? Colors.white
                : (done ? AppColors.primary : AppColors.textSecondary),
          ),
        ),
      ),
    );
  }

  Widget _summaryRow(String label, String value, {Color? valueColor, bool bold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(label, style: bold ? AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w700) : AppTypography.bodySmall),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: AppTypography.monoBold.copyWith(
            color: valueColor ?? AppColors.textPrimary,
            fontSize: bold ? 15 : 13,
          ),
        ),
      ],
    );
  }
}
