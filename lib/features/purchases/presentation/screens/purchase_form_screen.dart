import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../customers/data/models/custom_field.dart';
import '../../../suppliers/data/models/supplier_model.dart';
import '../../../suppliers/data/repositories/supplier_repository.dart';
import '../../data/models/purchase_model.dart';
import '../../data/providers/purchase_providers.dart';
import '../../data/providers/purchase_sync_helper.dart';
import '../../data/repositories/purchase_repository.dart';
import '../../utils/purchase_calculator.dart';
import '../widgets/purchase_item_picker_sheet.dart';

class PurchaseFormScreen extends ConsumerStatefulWidget {
  final String? purchaseId;
  final String? initialSupplierId;

  const PurchaseFormScreen({
    super.key,
    this.purchaseId,
    this.initialSupplierId,
  });

  @override
  ConsumerState<PurchaseFormScreen> createState() => _PurchaseFormScreenState();
}

class _PurchaseFormScreenState extends ConsumerState<PurchaseFormScreen> {
  final _invoiceCtrl = TextEditingController();
  final _transportCtrl = TextEditingController();
  final _otherChargeCtrl = TextEditingController();
  final _paidAmountCtrl = TextEditingController();
  final _payRefCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  SupplierModel? _supplier;
  String? _originalSupplierId;
  DateTime _purchaseDate = DateTime.now();
  GstPricingMode _gstMode = GstPricingMode.inclusive;
  ChargeAllocationMethod _allocationMethod = ChargeAllocationMethod.byValue;
  PurchasePaymentMethod _paymentMethod = PurchasePaymentMethod.none;
  List<PurchaseItemModel> _items = [];
  final Map<String, String> _customFieldValues = {};

  PurchaseModel? _existing;
  bool _initialized = false;
  bool _submitting = false;

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  bool get _isEdit => widget.purchaseId != null;

  @override
  void initState() {
    super.initState();
    _initIfNeeded();
  }

  Future<void> _initIfNeeded() async {
    if (widget.purchaseId != null) {
      final po = await ref.read(purchaseRepositoryProvider).getPurchaseById(widget.purchaseId!);
      if (po != null) {
        final sup = await ref.read(supplierRepositoryProvider).getSupplierById(po.supplierId);
        if (!mounted) return;
        setState(() {
          _existing = po;
          _supplier = sup;
          _originalSupplierId = po.supplierId;
          _invoiceCtrl.text = po.invoiceNo;
          _purchaseDate = po.purchaseDate;
          _gstMode = po.gstMode;
          _allocationMethod = po.chargeAllocationMethod;
          _transportCtrl.text = po.transportCharge > 0 ? po.transportCharge.toStringAsFixed(2) : '';
          _otherChargeCtrl.text = po.otherCharge > 0 ? po.otherCharge.toStringAsFixed(2) : '';
          _paymentMethod = po.paymentMethod;
          _paidAmountCtrl.text = po.paidAmount > 0 ? po.paidAmount.toStringAsFixed(2) : '';
          _payRefCtrl.text = po.paymentReferenceNo ?? '';
          _notesCtrl.text = po.notes ?? '';
          final isLiveMode = ref.read(appDataModeProvider) == DataSourceMode.live;
          _items = po.items.map((it) {
            if (isLiveMode &&
                po.gstMode == GstPricingMode.inclusive &&
                it.gstRate > 0) {
              var displayCost = it.buyPrice * (1.0 + it.gstRate / 100.0);
              if ((displayCost - displayCost.roundToDouble()).abs() < 0.01) {
                displayCost = displayCost.roundToDouble();
              } else {
                displayCost = (displayCost * 100).round() / 100.0;
              }
              return it.copyWith(buyPrice: displayCost);
            }
            return it;
          }).toList();
          for (final v in po.customFields) {
            _customFieldValues[v.fieldId] = v.value;
          }
          _initialized = true;
        });
        return;
      }
    } else if (widget.initialSupplierId != null && widget.initialSupplierId!.isNotEmpty) {
      final sup = await ref.read(supplierRepositoryProvider).getSupplierById(widget.initialSupplierId!);
      if (mounted) {
        setState(() {
          _supplier = sup;
          _initialized = true;
        });
        return;
      }
    }
    if (mounted) setState(() => _initialized = true);
  }

  @override
  void dispose() {
    for (final c in [
      _invoiceCtrl,
      _transportCtrl,
      _otherChargeCtrl,
      _paidAmountCtrl,
      _payRefCtrl,
      _notesCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _selectSupplier() async {
    final chosen = await pickSupplierSheet(context, ref);
    if (chosen == null || !mounted) return;

    if (_isEdit && _originalSupplierId != null && chosen.id != _originalSupplierId) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Change Supplier?'),
          content: Text(
            'This purchase and its stock & payment entries will move from ${_supplier?.name ?? 'original supplier'} to ${chosen.name}.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Proceed')),
          ],
        ),
      );
      if (proceed != true) return;
    }

    setState(() => _supplier = chosen);
  }

  Future<void> _addItem() async {
    final added = await pickProductForPurchaseSheet(
      context,
      ref,
      existingItems: _items,
      trackedOnly: true,
    );
    if (added == null || !mounted) return;
    final edited = await editPurchaseLineSheet(
      context,
      item: added,
      clearDefaultBuyPrice: added.buyPriceIsDefault,
    );
    if (edited != null && mounted) {
      setState(() => _items.add(edited));
    }
  }

  Future<void> _editItem(int index) async {
    final item = _items[index];
    final edited = await editPurchaseLineSheet(
      context,
      item: item,
      clearDefaultBuyPrice: item.buyPrice == 0,
    );
    if (edited != null && mounted) {
      setState(() => _items[index] = edited);
    }
  }

  Future<void> _save({required bool asDraft}) async {
    final settings = ref.read(purchaseSettingsProvider);
    final summary = PurchaseCalculator.calculateSummary(
      items: _items,
      transportCharge: double.tryParse(_transportCtrl.text.trim()) ?? 0.0,
      otherCharge: double.tryParse(_otherChargeCtrl.text.trim()) ?? 0.0,
      allocationMethod: _allocationMethod,
      gstMode: _gstMode,
      isGstRegistered: settings.isGstRegistered,
      paidAmount: _paymentMethod == PurchasePaymentMethod.none
          ? 0.0
          : (double.tryParse(_paidAmountCtrl.text.trim()) ?? 0.0),
    );

    if (_supplier == null) {
      _showError('Please select a supplier.');
      return;
    }
    if (!asDraft && _invoiceCtrl.text.trim().isEmpty) {
      _showError('Supplier invoice number is required.');
      return;
    }
    if (_items.isEmpty) {
      _showError('Please add at least one product.');
      return;
    }

    final paidAmt = _paymentMethod == PurchasePaymentMethod.none
        ? 0.0
        : (double.tryParse(_paidAmountCtrl.text.trim()) ?? 0.0);
    if (!asDraft &&
        _paymentMethod != PurchasePaymentMethod.none &&
        paidAmt <= 0) {
      _showError(
        'Paid amount is mandatory and must be greater than 0 when a payment method is selected.',
      );
      return;
    }
    if (!asDraft && paidAmt > summary.grandTotal + 0.01) {
      _showError(
        'Paid amount cannot exceed the grand total (₹${summary.grandTotal.toStringAsFixed(2)}).',
      );
      return;
    }

    for (final item in _items) {
      if (item.batchTracking &&
          item.mfgDate != null &&
          item.expDate != null &&
          item.expDate!.isBefore(item.mfgDate!)) {
        _showError(
          'Expiry date cannot be earlier than manufacturing date for "${item.batchNumber?.isNotEmpty == true ? item.batchNumber : item.name}".',
        );
        return;
      }
      if (!asDraft &&
          item.batchTracking &&
          (item.batchId == null || item.batchId!.isEmpty) &&
          (item.batchNumber == null || item.batchNumber!.trim().isEmpty)) {
        _showError(
          'Batch number is required for batch-tracked item "${item.name}".',
        );
        return;
      }
      if (!asDraft && item.serialTracking) {
        final validSerials =
            item.serialNumbers.where((s) => s.trim().isNotEmpty).length;
        if (validSerials < item.quantity.floor()) {
          _showError(
            'Serial-tracked item "${item.name}" requires ${item.quantity.floor()} serial numbers for direct receipt.',
          );
          return;
        }
      }
    }

    // Apply computed sellingPrice & landed cost into rows and check MRP rule
    final finalItems = <PurchaseItemModel>[];
    for (int i = 0; i < _items.length; i++) {
      final rowCalc = summary.rows[i];
      if (rowCalc.isExceedingMrp) {
        _showError(
          'Selling price (₹${rowCalc.sellingPriceInclusive.toStringAsFixed(2)}) cannot exceed MRP for "${_items[i].name}".',
        );
        return;
      }
      finalItems.add(
        _items[i].copyWith(
          sellingPrice: rowCalc.sellingPriceInclusive,
          allocatedCharge: rowCalc.allocTotal,
          landedCostPerUnit: rowCalc.landedCostPerUnit,
        ),
      );
    }

    setState(() => _submitting = true);

    try {
      final defs = await ref.read(purchaseCustomFieldsProvider.future);
      for (final d in defs) {
        if (d.type == CustomFieldType.boolean) {
          _customFieldValues.putIfAbsent(
            d.id,
            () => d.defaultValue.trim().isNotEmpty ? d.defaultValue.trim() : 'false',
          );
        }
        final v = (_customFieldValues[d.id] ?? d.defaultValue).trim();
        if (!asDraft && d.required && v.isEmpty) {
          if (mounted) {
            setState(() => _submitting = false);
            _showError('${d.labelName} is required.');
          }
          return;
        }
        if (v.isNotEmpty) {
          _customFieldValues[d.id] = v;
        }
      }
      final cfValues = defs
          .where((d) => (_customFieldValues[d.id]?.trim() ?? '').isNotEmpty)
          .map((d) => CustomFieldValue(fieldId: d.id, label: d.labelName, value: _customFieldValues[d.id]!.trim()))
          .toList();

      final paidAmt = _paymentMethod == PurchasePaymentMethod.none
          ? 0.0
          : (double.tryParse(_paidAmountCtrl.text.trim()) ?? 0.0);

      final model = PurchaseModel(
        id: _existing?.id ?? '',
        uiId: _existing?.uiId ?? '',
        version: _existing?.version ?? 'v1',
        type: PurchaseRecordType.direct,
        status: asDraft ? PurchaseStatus.draft : PurchaseStatus.completed,
        supplierId: _supplier!.id,
        supplierName: _supplier!.name,
        invoiceNo: _invoiceCtrl.text.trim(),
        purchaseDate: _purchaseDate,
        gstMode: _gstMode,
        isGstRegistered: settings.isGstRegistered,
        chargeAllocationMethod: _allocationMethod,
        transportCharge: double.tryParse(_transportCtrl.text.trim()) ?? 0.0,
        otherCharge: double.tryParse(_otherChargeCtrl.text.trim()) ?? 0.0,
        subtotal: summary.subtotal,
        totalGst: summary.totalGst,
        grandTotal: summary.grandTotal,
        paidAmount: paidAmt,
        paymentMethod: _paymentMethod,
        paymentReferenceNo: _payRefCtrl.text.trim().isEmpty ? null : _payRefCtrl.text.trim(),
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        items: finalItems,
        customFields: cfValues,
        createdAt: _existing?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final repo = ref.read(purchaseRepositoryProvider);
      final saved = _isEdit
          ? await repo.updateDirectPurchase(model)
          : await repo.createDirectPurchase(model);

      invalidatePurchaseAndSupplierProviders(
        ref,
        supplierId: saved.supplierId,
        purchaseId: saved.id,
      );

      if (!mounted) return;
      setState(() => _submitting = false);

      if (_isEdit || asDraft) {
        ToastService.success(asDraft ? 'Saved as draft' : 'Purchase updated');
        context.pop(saved);
      } else {
        await _showSuccessSheet(saved);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        _showError(e.toString().replaceFirst('Bad state: ', '').replaceFirst('Invalid argument(s): ', ''));
      }
    }
  }

  Future<void> _showSuccessSheet(PurchaseModel saved) async {
    await AppBottomSheet.show<void>(
      context: context,
      title: 'Purchase Saved Successfully',
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.check_circle_rounded, size: 48, color: AppColors.success),
            const SizedBox(height: 10),
            AppCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  _kv('Purchase ID', saved.uiId),
                  _kv('Supplier', saved.supplierName),
                  _kv('Invoice', saved.invoiceNo),
                  _kv('Grand Total', _inr.format(saved.grandTotal)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            AppButton(
              text: 'Add Another Purchase',
              isFullWidth: true,
              onPressed: () {
                Navigator.of(context).pop();
                setState(() {
                  _invoiceCtrl.clear();
                  _transportCtrl.clear();
                  _otherChargeCtrl.clear();
                  _paidAmountCtrl.clear();
                  _payRefCtrl.clear();
                  _notesCtrl.clear();
                  _items.clear();
                  _paymentMethod = PurchasePaymentMethod.none;
                });
              },
            ),
            const SizedBox(height: 8),
            AppButton(
              text: 'View Purchase Detail',
              variant: AppButtonVariant.outline,
              isFullWidth: true,
              onPressed: () {
                Navigator.of(context).pop();
                context.pushReplacement('/purchases/${saved.id}');
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showError(String msg) {
    ToastService.error(msg);
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final settings = ref.watch(purchaseSettingsProvider);
    final summary = PurchaseCalculator.calculateSummary(
      items: _items,
      transportCharge: double.tryParse(_transportCtrl.text.trim()) ?? 0.0,
      otherCharge: double.tryParse(_otherChargeCtrl.text.trim()) ?? 0.0,
      allocationMethod: _allocationMethod,
      gstMode: _gstMode,
      isGstRegistered: settings.isGstRegistered,
      paidAmount: _paymentMethod == PurchasePaymentMethod.none
          ? 0.0
          : (double.tryParse(_paidAmountCtrl.text.trim()) ?? 0.0),
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(_isEdit ? 'Edit Purchase' : 'New Direct Purchase')),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton(
                    onPressed: _submitting ? null : () => _save(asDraft: true),
                    child: const Text('Save Draft', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: SizedBox(
                  height: 46,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                    onPressed: _submitting ? null : () => _save(asDraft: false),
                    child: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Text(
                            _isEdit ? 'Update Purchase' : 'Confirm Purchase',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          // 1. Supplier & Invoice Details
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Purchase Details', style: AppTypography.h4),
                const SizedBox(height: 12),
                InkWell(
                  onTap: _selectSupplier,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Supplier *',
                      suffixIcon: Icon(Icons.search_rounded),
                    ),
                    child: Text(
                      _supplier?.name ?? 'Tap to select supplier...',
                      style: _supplier == null
                          ? AppTypography.bodyMedium.copyWith(color: AppColors.textMuted)
                          : AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: 'Supplier Invoice *',
                        hint: 'INV-2026-...',
                        controller: _invoiceCtrl,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _purchaseDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) setState(() => _purchaseDate = picked);
                        },
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Purchase Date *',
                            suffixIcon: Icon(Icons.calendar_today_outlined, size: 16),
                          ),
                          child: Text(DateFormat('dd MMM yy').format(_purchaseDate)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // 2. Additional Charges & Allocation
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Additional Charges & Allocation', style: AppTypography.h4),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: 'Transport (₹)',
                        hint: '0',
                        controller: _transportCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppTextField(
                        label: 'Other Charges (₹)',
                        hint: '0',
                        controller: _otherChargeCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text('Distribute Landed Cost By', style: AppTypography.label),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: ChargeAllocationMethod.values.map((m) {
                    return ChoiceChip(
                      label: Text(m.label),
                      selected: _allocationMethod == m,
                      onSelected: (_) => setState(() => _allocationMethod = m),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // 3. Inventory Items & GST Toggle
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('Inventory Items (${_items.length})', style: AppTypography.h4)),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                      onPressed: _addItem,
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Add Item'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: GstPricingMode.values.map((m) {
                    return ChoiceChip(
                      label: Text(m.label),
                      selected: _gstMode == m,
                      onSelected: (_) => setState(() => _gstMode = m),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                if (_items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: Text('No items added yet. Tap "Add Item".', style: AppTypography.caption),
                    ),
                  )
                else
                  ...List.generate(_items.length, (i) {
                    final item = _items[i];
                    final row = summary.rows[i];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: row.isExceedingMrp ? AppColors.errorBg.withValues(alpha: 0.4) : AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(AppRadii.md),
                        border: Border.all(
                          color: row.isExceedingMrp ? AppColors.error : AppColors.border,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${item.name}${item.variantName != null ? ' (${item.variantName})' : ''}',
                                  style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                onPressed: () => _editItem(i),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.error),
                                onPressed: () => setState(() => _items.removeAt(i)),
                              ),
                            ],
                          ),
                          Text(
                            'Qty: ${item.quantity.toStringAsFixed(0)} ${item.unit} · Buy: ${_inr.format(item.buyPrice)} · GST ${item.gstRate.toStringAsFixed(0)}%',
                            style: AppTypography.caption,
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(child: Text('Landed: ${_inr.format(row.landedCostPerUnit)}/u', style: AppTypography.captionBold)),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Subtotal: ${_inr.format(row.rowGrandTotal)}',
                                  textAlign: TextAlign.right,
                                  style: AppTypography.monoBold,
                                ),
                              ),
                            ],
                          ),
                          if (row.isExceedingMrp)
                            Text(
                              'Selling price ₹${row.sellingPriceInclusive.toStringAsFixed(2)} exceeds MRP ₹${item.mrp?.toStringAsFixed(2)}',
                              style: AppTypography.captionBold.copyWith(color: AppColors.error),
                            ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // 3b. Custom Fields (Configured in Settings)
          _buildCustomFieldsCard(),
          const SizedBox(height: AppSpacing.md),

          // 4. Summary & Payment
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Summary & Payment', style: AppTypography.h4),
                const SizedBox(height: 10),
                _kv('Subtotal (Excl. GST)', _inr.format(summary.subtotal)),
                _kv('Total GST', _inr.format(summary.totalGst)),
                _kv('Add. Charges (Landed)', _inr.format(summary.totalCharges)),
                const Divider(height: 16),
                _kv('Grand Total', _inr.format(summary.grandTotal), bold: true),
                const SizedBox(height: 12),
                Text('Paid By', style: AppTypography.label),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    PurchasePaymentMethod.none,
                    PurchasePaymentMethod.cash,
                    PurchasePaymentMethod.upi,
                    PurchasePaymentMethod.card,
                    PurchasePaymentMethod.bank,
                  ].map((m) {
                    return ChoiceChip(
                      label: Text(m.label),
                      selected: _paymentMethod == m,
                      onSelected: (_) => setState(() {
                        _paymentMethod = m;
                        if (m == PurchasePaymentMethod.none) _paidAmountCtrl.clear();
                      }),
                    );
                  }).toList(),
                ),
                if (_paymentMethod != PurchasePaymentMethod.none) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: AppTextField(
                          label: 'Paid Amount *',
                          hint: '0.00',
                          controller: _paidAmountCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppTextField(
                          label: 'Ref / Txn No.',
                          hint: 'Optional',
                          controller: _payRefCtrl,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                _kv(
                  'Outstanding Due',
                  _inr.format(summary.outstanding),
                  bold: true,
                  color: summary.outstanding > 0.009 ? AppColors.error : AppColors.success,
                ),
                const SizedBox(height: 10),
                AppTextField(
                  label: 'Notes (optional)',
                  hint: 'Purchase notes...',
                  controller: _notesCtrl,
                  maxLines: 2,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomFieldsCard() {
    final defsAsync = ref.watch(purchaseCustomFieldsProvider);
    final defs = defsAsync.valueOrNull ?? const <CustomFieldDefinition>[];
    if (defs.isEmpty) return const SizedBox.shrink();

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Custom Fields (${defs.length})',
                  style: AppTypography.h4,
                ),
              ),
              TextButton.icon(
                onPressed: () => context.push('/settings/custom-fields'),
                icon: const Icon(Icons.settings_outlined, size: 16),
                label: const Text('Manage'),
              ),
            ],
          ),
          ...defs.map((def) {
            final currentVal = _customFieldValues[def.id] ?? def.defaultValue;
            final label = def.required ? '${def.labelName} *' : def.labelName;

            if (def.type == CustomFieldType.boolean) {
              return SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(label, style: AppTypography.bodyMedium),
                activeTrackColor: AppColors.primary,
                value: currentVal.toLowerCase() == 'true',
                onChanged: (v) => setState(
                  () => _customFieldValues[def.id] = v ? 'true' : 'false',
                ),
              );
            }
            if (def.type == CustomFieldType.select && def.options.isNotEmpty) {
              return Padding(
                padding: const EdgeInsets.only(top: 10),
                child: DropdownButtonFormField<String>(
                  initialValue:
                      def.options.contains(currentVal) ? currentVal : null,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: label),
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
            if (def.type == CustomFieldType.date) {
              return Padding(
                padding: const EdgeInsets.only(top: 10),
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
                      labelText: label,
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
            return Padding(
              padding: const EdgeInsets.only(top: 10),
              child: TextFormField(
                key: ValueKey('po_cf_${def.id}_$currentVal'),
                initialValue: currentVal,
                keyboardType: def.type == CustomFieldType.number
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : TextInputType.text,
                decoration: InputDecoration(
                  labelText: label,
                  hintText: 'Enter ${def.labelName}',
                ),
                onChanged: (v) => _customFieldValues[def.id] = v,
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _kv(String label, String val, {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(label, style: bold ? AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w700) : AppTypography.bodySmall),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              val,
              textAlign: TextAlign.right,
              style: AppTypography.monoBold.copyWith(color: color ?? AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
