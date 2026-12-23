import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../billing/data/models/payment_split_model.dart';
import '../../../billing/presentation/widgets/product_selection_wizard.dart';
import '../../../inventory/data/models/stock_item_model.dart';
import '../../../products/data/models/product_filter.dart';
import '../../../products/data/models/product_model.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../../data/models/return_request_model.dart';
import '../../data/models/sale_record_model.dart';
import '../../data/providers/return_controller.dart';
import '../../data/providers/sales_list_controller.dart';

class ReturnOrderScreen extends ConsumerWidget {
  final String saleId;

  const ReturnOrderScreen({super.key, required this.saleId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saleAsync = ref.watch(saleDetailProvider(saleId));

    return saleAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (err, _) => Scaffold(body: Center(child: Text('Error: $err'))),
      data: (sale) {
        if (sale == null) {
          return const Scaffold(
            body: Center(child: Text('Sale record not found')),
          );
        }
        if (!sale.isReturnable) {
          return Scaffold(
            appBar: AppBar(title: Text(sale.uiId)),
            body: const Center(
              child: Text(
                'This sale is not eligible for processing a return or exchange.',
              ),
            ),
          );
        }
        return _ReturnWizardBody(sale: sale);
      },
    );
  }
}

class _ReturnWizardBody extends ConsumerStatefulWidget {
  final SaleRecordModel sale;

  const _ReturnWizardBody({required this.sale});

  @override
  ConsumerState<_ReturnWizardBody> createState() => _ReturnWizardBodyState();
}

class _ReturnWizardBodyState extends ConsumerState<_ReturnWizardBody> {
  final _replacementSearchCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  List<ProductModel> _replacementResults = [];
  bool _searchingReplacements = false;

  @override
  void dispose() {
    _replacementSearchCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _searchReplacementProducts(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _replacementResults = [];
        _searchingReplacements = false;
      });
      return;
    }
    setState(() => _searchingReplacements = true);
    try {
      final list = await ref
          .read(productRepositoryProvider)
          .getProducts(filter: ProductFilter(query: trimmed));
      if (!mounted) return;
      setState(() {
        _replacementResults = list;
        _searchingReplacements = false;
      });
    } catch (_) {
      if (mounted) setState(() => _searchingReplacements = false);
    }
  }

  void _openReplacementWizard(
    ProductModel prod,
    ReturnWizardState state,
    ReturnWizardController notifier,
  ) {
    if (prod.isOutOfStock) {
      ToastService.error('${prod.name} is out of stock (0 available).');
      return;
    }
    final usedSerials = state.replacementItems
        .expand((i) => i.serialNumbers)
        .toSet();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ProductSelectionWizard(
        product: StockItemModel.fromProductModel(prod),
        excludedSerialNumbers: usedSerials,
        onAddToCart: (selected) {
          notifier.addReplacementItem(selected);
          setState(() {
            _replacementResults = [];
            _replacementSearchCtrl.clear();
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sale = widget.sale;
    final wizardState = ref.watch(returnWizardProvider(sale));
    ref.listen(
      returnWizardProvider(sale).select((state) => state.errorMessage),
      (_, error) {
        if (error != null) ToastService.error(error);
      },
    );
    final wizardNotifier = ref.read(returnWizardProvider(sale).notifier);
    final currentStep = wizardState.currentStep;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Return & Exchange: ${sale.uiId}', style: AppTypography.h3),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: Column(
        children: [
          // Step Progress Bar
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                _stepIndicator(1, 'Items', currentStep >= 1, currentStep == 1),
                _stepDivider(currentStep > 1),
                _stepIndicator(2, 'Reason', currentStep >= 2, currentStep == 2),
                _stepDivider(currentStep > 2),
                _stepIndicator(3, 'Mode', currentStep >= 3, currentStep == 3),
                _stepDivider(currentStep > 3),
                _stepIndicator(4, 'Settle', currentStep >= 4, currentStep == 4),
              ],
            ),
          ),

          // Main Step Content
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: _buildStepBody(context, ref, wizardState, wizardNotifier),
            ),
          ),

          // Bottom Navigation Controls
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: SafeArea(
              child: Row(
                children: [
                  if (currentStep > 1) ...[
                    Expanded(
                      child: AppButton(
                        text: 'Back',
                        variant: AppButtonVariant.outline,
                        onPressed: () =>
                            wizardNotifier.setStep(currentStep - 1),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  Expanded(
                    child: AppButton(
                      text: currentStep == 4
                          ? (wizardState.mode == ReturnMode.exchange
                                ? 'Confirm & Process Exchange'
                                : 'Confirm & Process Return')
                          : 'Next Step',
                      variant: AppButtonVariant.primary,
                      isLoading: wizardState.isSubmitting,
                      onPressed: () async {
                        if (currentStep < 4) {
                          final err = wizardNotifier.validateBeforeStep(
                            currentStep + 1,
                          );
                          if (err != null) {
                            ToastService.error(err);
                            return;
                          }
                          wizardNotifier.setStep(currentStep + 1);
                        } else {
                          final updated = await wizardNotifier.submitReturn();
                          if (updated != null && context.mounted) {
                            ref.invalidate(salesListProvider);
                            ref.invalidate(salesKpisProvider);
                            ref.invalidate(saleDetailProvider(sale.id));
                            ToastService.success(
                              wizardState.mode == ReturnMode.exchange
                                  ? 'Exchange processed successfully!'
                                  : 'Return processed successfully!',
                            );
                            Navigator.pop(context);
                          }
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepBody(
    BuildContext context,
    WidgetRef ref,
    ReturnWizardState state,
    ReturnWizardController notifier,
  ) {
    final sale = widget.sale;
    switch (state.currentStep) {
      case 1:
        // Step 1: Select Items & Quantities
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SELECT ITEMS TO RETURN',
              style: AppTypography.caption.copyWith(
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 10),
            ...sale.items.map((item) {
              final isSelected = state.selectedItems.containsKey(item.id);
              final sel = state.selectedItems[item.id];
              final available = item.availableForReturn;

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.primary.withValues(alpha: 0.05)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected ? AppColors.primary : AppColors.border,
                  ),
                ),
                child: CheckboxListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  value: isSelected,
                  onChanged: available <= 0
                      ? null
                      : (_) => notifier.toggleItem(item),
                  title: Text(
                    item.name,
                    style: AppTypography.bodySmall.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          'Eligible: ${available.toStringAsFixed(available % 1 == 0 ? 0 : 2)} / ${item.quantity.toStringAsFixed(item.quantity % 1 == 0 ? 0 : 2)} ${item.unit}',
                          '₹${item.unitPrice.toStringAsFixed(2)}/${item.unit}',
                          if (item.gstRate > 0)
                            'GST ${item.gstRate.toStringAsFixed(0)}%',
                        ].join(' · '),
                        style: AppTypography.caption,
                      ),
                      if ((item.variantName ?? '').isNotEmpty ||
                          (item.batchName ?? '').isNotEmpty ||
                          item.barcode.isNotEmpty ||
                          item.returnedQuantity > 0) ...[
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 6,
                          runSpacing: 2,
                          children: [
                            if (item.barcode.isNotEmpty)
                              Text(
                                'SKU: ${item.barcode}',
                                style: AppTypography.caption.copyWith(
                                  fontSize: 10,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            if ((item.variantName ?? '').isNotEmpty)
                              Text(
                                item.variantName!,
                                style: AppTypography.caption.copyWith(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.info,
                                ),
                              ),
                            if ((item.batchName ?? '').isNotEmpty)
                              Text(
                                'B: ${item.batchName!}',
                                style: AppTypography.caption.copyWith(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primary,
                                ),
                              ),
                            if (item.returnedQuantity > 0)
                              Text(
                                'Returned: ${item.returnedQuantity.toStringAsFixed(item.returnedQuantity % 1 == 0 ? 0 : 2)} ${item.unit}',
                                style: AppTypography.caption.copyWith(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.error,
                                ),
                              ),
                          ],
                        ),
                      ],
                      if (isSelected && sel != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text(
                              'Return Qty: ',
                              style: AppTypography.caption.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            IconButton.filledTonal(
                              icon: const Icon(Icons.remove, size: 14),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 28,
                                minHeight: 28,
                              ),
                              onPressed: () => notifier.updateItemQty(
                                item.id,
                                sel.returnQty - 1,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              child: Text(
                                sel.returnQty
                                    .toStringAsFixed(4)
                                    .replaceFirst(RegExp(r'\.?0+$'), ''),
                                style: AppTypography.monoBold,
                              ),
                            ),
                            IconButton.filledTonal(
                              icon: const Icon(Icons.add, size: 14),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 28,
                                minHeight: 28,
                              ),
                              onPressed: () => notifier.updateItemQty(
                                item.id,
                                sel.returnQty + 1,
                              ),
                            ),
                          ],
                        ),
                        if (item.serialNumbers.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Select Returned Serials (${sel.selectedSerials.length}/${sel.returnQty.round()}):',
                            style: AppTypography.caption.copyWith(
                              fontWeight: FontWeight.bold,
                              color:
                                  sel.selectedSerials.length ==
                                      sel.returnQty.round()
                                  ? AppColors.success
                                  : AppColors.warning,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: item.serialNumbers.map((sn) {
                              final picked = sel.selectedSerials.contains(sn);
                              return FilterChip(
                                label: Text(
                                  sn,
                                  style: AppTypography.caption.copyWith(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                selected: picked,
                                onSelected: (_) =>
                                    notifier.toggleSerial(item.id, sn),
                              );
                            }).toList(),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              );
            }),
          ],
        );

      case 2:
        // Step 2: Assign Return Reasons
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'REASONS FOR RETURN',
              style: AppTypography.caption.copyWith(
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 10),
            ...state.selectedItems.values.map((sel) {
              final orig = sale.items.firstWhere((i) => i.id == sel.itemId);
              return AppCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      orig.name,
                      style: AppTypography.bodySmall.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      [
                        'Returning ${sel.returnQty.toStringAsFixed(sel.returnQty % 1 == 0 ? 0 : 2)} ${orig.unit}',
                        'Credit: ₹${((orig.finalInclusive / (orig.quantity > 0 ? orig.quantity : 1)) * sel.returnQty).toStringAsFixed(2)}',
                        if ((orig.variantName ?? '').isNotEmpty)
                          orig.variantName!,
                        if ((orig.batchName ?? '').isNotEmpty)
                          'B: ${orig.batchName!}',
                      ].join(' · '),
                      style: AppTypography.caption,
                    ),
                    if (sel.selectedSerials.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'Serials: ${sel.selectedSerials.join(", ")}',
                          style: AppTypography.caption.copyWith(
                            fontSize: 10,
                            color: AppColors.info,
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<ReturnReason>(
                      initialValue: sel.reason,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Select Reason',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: ReturnReason.values.map((r) {
                        return DropdownMenuItem(
                          value: r,
                          child: Text(r.displayName),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          notifier.updateItemReason(sel.itemId, val);
                        }
                      },
                    ),
                  ],
                ),
              );
            }),
          ],
        );

      case 3:
        // Step 3: Choose Mode (Refund vs Exchange)
        return RadioGroup<ReturnMode>(
          groupValue: state.mode,
          onChanged: (val) {
            if (val != null) notifier.setReturnMode(val);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'RETURN SETTLEMENT MODE',
                style: AppTypography.caption.copyWith(
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 12),
              if (sale.canRefund)
                InkWell(
                  onTap: () => notifier.setReturnMode(ReturnMode.refund),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: state.mode == ReturnMode.refund
                          ? AppColors.primary.withValues(alpha: 0.05)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: state.mode == ReturnMode.refund
                            ? AppColors.primary
                            : AppColors.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        const Radio<ReturnMode>(value: ReturnMode.refund),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Direct Refund',
                                style: AppTypography.bodyMedium.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Refund total returned value (₹${state.totalReturnValue.toStringAsFixed(2)}) to buyer via Cash/UPI',
                                style: AppTypography.caption,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (sale.canRefund && sale.canExchange)
                const SizedBox(height: 10),
              if (sale.canExchange)
                InkWell(
                  onTap: () => notifier.setReturnMode(ReturnMode.exchange),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: state.mode == ReturnMode.exchange
                          ? AppColors.primary.withValues(alpha: 0.05)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: state.mode == ReturnMode.exchange
                            ? AppColors.primary
                            : AppColors.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        const Radio<ReturnMode>(value: ReturnMode.exchange),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Product Exchange',
                                style: AppTypography.bodyMedium.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Replace with other store inventory and settle the difference',
                                style: AppTypography.caption,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (state.mode == ReturnMode.exchange) ...[
                const SizedBox(height: 16),
                Text(
                  'SELECT REPLACEMENT PRODUCTS (${state.replacementItems.length})',
                  style: AppTypography.caption.copyWith(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _replacementSearchCtrl,
                  decoration: InputDecoration(
                    hintText:
                        'Search store product for exchange replacement...',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                  ),
                  onChanged: _searchReplacementProducts,
                ),
                if (_searchingReplacements)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                if (_replacementResults.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    constraints: const BoxConstraints(maxHeight: 210),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _replacementResults.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (ctx, idx) {
                        final p = _replacementResults[idx];
                        final outOfStock = p.isOutOfStock;
                        return ListTile(
                          dense: true,
                          enabled: !outOfStock,
                          title: Text(
                            p.name,
                            style: AppTypography.bodySmall.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Text(
                            outOfStock
                                ? 'Out of Stock'
                                : 'Stock: ${p.trackStock ? p.effectiveStock.toStringAsFixed(0) : "∞"} ${p.unitName}',
                            style: AppTypography.caption.copyWith(
                              color: outOfStock
                                  ? AppColors.error
                                  : AppColors.textSecondary,
                            ),
                          ),
                          trailing: Text(
                            outOfStock
                                ? 'OUT'
                                : '₹${p.sellingPrice.toStringAsFixed(2)}',
                            style: AppTypography.monoBold.copyWith(
                              color: outOfStock
                                  ? AppColors.error
                                  : AppColors.textPrimary,
                            ),
                          ),
                          onTap: outOfStock
                              ? null
                              : () =>
                                    _openReplacementWizard(p, state, notifier),
                        );
                      },
                    ),
                  ),
                if (state.replacementItems.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      'Add at least one replacement item with variant/batch/serial selection before proceeding.',
                      style: AppTypography.caption.copyWith(
                        color: AppColors.warning,
                      ),
                    ),
                  )
                else ...[
                  const SizedBox(height: 10),
                  ...state.replacementItems.map((rep) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  rep.name,
                                  style: AppTypography.bodySmall.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  [
                                    'Qty: ${rep.qty.toStringAsFixed(0)} ${rep.unit}',
                                    if (rep.variantName != null)
                                      rep.variantName!,
                                    if (rep.batchNumber != null)
                                      'Batch: ${rep.batchNumber}',
                                    if (rep.serialNumbers.isNotEmpty)
                                      'SN: ${rep.serialNumbers.join(", ")}',
                                  ].join(' · '),
                                  style: AppTypography.caption,
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '₹${(rep.price * rep.qty).toStringAsFixed(2)}',
                            style: AppTypography.monoBold,
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 18,
                              color: AppColors.error,
                            ),
                            onPressed: () =>
                                notifier.removeReplacementItem(rep.id),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ],
          ),
        );

      case 4:
      default:
        // Step 4: Settlement & Review
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              state.mode == ReturnMode.exchange
                  ? 'RETURN & EXCHANGE SUMMARY'
                  : 'RETURN SETTLEMENT SUMMARY',
              style: AppTypography.caption.copyWith(
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Order: ${sale.uiId}',
                        style: AppTypography.monoBold.copyWith(fontSize: 12),
                      ),
                      Text(
                        state.mode == ReturnMode.exchange
                            ? 'EXCHANGE'
                            : 'REFUND',
                        style: AppTypography.captionBold.copyWith(
                          color: state.mode == ReturnMode.exchange
                              ? AppColors.info
                              : AppColors.error,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Customer: ${sale.customer?.name ?? "Walk-in Customer"} · Paid via: ${sale.primaryPaymentMode}',
                    style: AppTypography.caption,
                  ),
                  const Divider(height: 16),
                  Text(
                    'Returned Items (${state.selectedItems.length})',
                    style: AppTypography.caption.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.error,
                    ),
                  ),
                  const SizedBox(height: 4),
                  ...state.selectedItems.values.map((sel) {
                    final orig = sale.items.firstWhere(
                      (i) => i.id == sel.itemId,
                    );
                    final lineCredit =
                        (orig.finalInclusive /
                            (orig.quantity > 0 ? orig.quantity : 1)) *
                        sel.returnQty;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${orig.name} × ${sel.returnQty.toStringAsFixed(sel.returnQty % 1 == 0 ? 0 : 2)} ${orig.unit} (${sel.reason.displayName})',
                              style: AppTypography.caption,
                            ),
                          ),
                          Text(
                            '₹${lineCredit.toStringAsFixed(2)}',
                            style: AppTypography.captionBold,
                          ),
                        ],
                      ),
                    );
                  }),
                  if (state.mode == ReturnMode.exchange &&
                      state.replacementItems.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Replacement Items (${state.replacementItems.length})',
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.success,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ...state.replacementItems.map((rep) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${rep.name} × ${rep.qty.toStringAsFixed(rep.qty % 1 == 0 ? 0 : 2)} ${rep.unit}',
                                style: AppTypography.caption,
                              ),
                            ),
                            Text(
                              '₹${(rep.price * rep.qty).toStringAsFixed(2)}',
                              style: AppTypography.captionBold,
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Return Credit Value:',
                          style: AppTypography.bodySmall,
                        ),
                      ),
                      Text(
                        '₹${state.totalReturnValue.toStringAsFixed(2)}',
                        style: AppTypography.monoBold,
                      ),
                    ],
                  ),
                  if (state.mode == ReturnMode.exchange) ...[
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Exchange Items Value:',
                            style: AppTypography.bodySmall,
                          ),
                        ),
                        Text(
                          '₹${state.totalExchangeValue.toStringAsFixed(2)}',
                          style: AppTypography.monoBold,
                        ),
                      ],
                    ),
                    const Divider(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            state.netDifference > 0.01
                                ? 'Customer Pays Extra:'
                                : state.netDifference < -0.01
                                ? 'Shop Refunds Customer:'
                                : 'Even Value Exchange:',
                            style: AppTypography.bodyMedium.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '₹${state.netDifference.abs().toStringAsFixed(2)}',
                          style: AppTypography.monoBold.copyWith(
                            fontSize: 16,
                            color: state.netDifference > 0.01
                                ? AppColors.warning
                                : state.netDifference < -0.01
                                ? AppColors.success
                                : AppColors.info,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Settlement Payment Mode
            Text(
              'REFUND / SETTLEMENT METHOD',
              style: AppTypography.caption.copyWith(
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _settleChip(
                  notifier,
                  PaymentMode.cash,
                  'Cash',
                  state.settlementPayments.first.mode == PaymentMode.cash,
                ),
                _settleChip(
                  notifier,
                  PaymentMode.upi,
                  'UPI',
                  state.settlementPayments.first.mode == PaymentMode.upi,
                ),
                _settleChip(
                  notifier,
                  PaymentMode.bank,
                  'Bank',
                  state.settlementPayments.first.mode == PaymentMode.bank,
                ),
                _settleChip(
                  notifier,
                  PaymentMode.card,
                  'Card',
                  state.settlementPayments.first.mode == PaymentMode.card,
                ),
                if (sale.customer != null && !sale.customer!.isWalkIn)
                  _settleChip(
                    notifier,
                    PaymentMode.credit,
                    'Store Credit',
                    state.settlementPayments.first.mode == PaymentMode.credit,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _notesCtrl,
              decoration: InputDecoration(
                labelText: 'Return / Exchange Notes (optional)',
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
              onChanged: notifier.setNotes,
            ),
          ],
        );
    }
  }

  Widget _settleChip(
    ReturnWizardController notifier,
    PaymentMode mode,
    String label,
    bool isSelected,
  ) {
    return ChoiceChip(
      label: Text(
        label,
        style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold),
      ),
      selected: isSelected,
      onSelected: (_) => notifier.setSettlementPayment(mode),
    );
  }

  Widget _stepIndicator(
    int stepNum,
    String label,
    bool isDone,
    bool isCurrent,
  ) {
    return Column(
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: isCurrent
              ? AppColors.primary
              : isDone
              ? AppColors.success
              : AppColors.border,
          child: isDone && !isCurrent
              ? const Icon(Icons.check, size: 14, color: Colors.white)
              : Text(
                  '$stepNum',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: AppTypography.caption.copyWith(
            fontSize: 9,
            fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
            color: isCurrent ? AppColors.primary : AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _stepDivider(bool isDone) {
    return Expanded(
      child: Container(
        height: 2,
        margin: const EdgeInsets.only(bottom: 12),
        color: isDone ? AppColors.success : AppColors.border,
      ),
    );
  }
}
