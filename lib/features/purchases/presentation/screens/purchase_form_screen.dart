import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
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
  bool _isGstExpanded = false;
  String? _editFinancialError;

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  bool get _isEdit => widget.purchaseId != null;
  bool get _isExistingDraft =>
      _isEdit && _existing?.status == PurchaseStatus.draft;
  bool get _showDraftButton => !_isEdit || _isExistingDraft;
  bool get _isTerminalStatus =>
      _isEdit &&
      (_existing?.status == PurchaseStatus.cancelled ||
          _existing?.hasReturns == true);

  PurchaseModel _buildCandidateModel(
    PurchaseSettingsState settings,
    PurchaseSummaryCalculation summary,
  ) {
    final paidAmt = _paymentMethod == PurchasePaymentMethod.none
        ? 0.0
        : (double.tryParse(_paidAmountCtrl.text.trim()) ?? 0.0);
    return PurchaseModel(
      id: _existing?.id ?? '',
      uiId: _existing?.uiId ?? '',
      version: _existing?.version ?? 'v1',
      type: PurchaseRecordType.direct,
      status: _existing?.status ?? PurchaseStatus.completed,
      supplierId: _supplier?.id ?? _existing?.supplierId ?? '',
      supplierName: _supplier?.name ?? _existing?.supplierName ?? '',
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
      paymentReferenceNo: _payRefCtrl.text.trim().isEmpty
          ? null
          : _payRefCtrl.text.trim(),
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      items: _items,
      createdAt: _existing?.createdAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  String? _computeEditBlockedReason(
    PurchaseSettingsState settings,
    PurchaseSummaryCalculation summary,
  ) {
    if (!_isEdit || _existing == null || _isExistingDraft) return null;
    if (_existing!.isEditBlockedOnce) {
      return 'Purchase can only be edited once.';
    }
    if (_existing!.status == PurchaseStatus.cancelled) {
      return 'Cannot edit a CANCELLED purchase.';
    }
    if (_existing!.hasReturns) {
      return 'Cannot edit a RETURNED purchase.';
    }
    final plan = PurchaseCalculator.planSafePurchaseEdit(
      original: _existing!,
      next: _buildCandidateModel(settings, summary),
    );
    return plan.allowed ? null : plan.reason;
  }

  @override
  void initState() {
    super.initState();
    _initIfNeeded();
  }

  Future<void> _initIfNeeded() async {
    if (widget.purchaseId != null) {
      final po = await ref
          .read(purchaseRepositoryProvider)
          .getPurchaseById(widget.purchaseId!);
      if (po != null) {
        final sup = await ref
            .read(supplierRepositoryProvider)
            .getSupplierById(po.supplierId);
        if (!mounted) return;
        setState(() {
          _existing = po;
          _supplier = sup;
          _originalSupplierId = po.supplierId;
          _invoiceCtrl.text = po.invoiceNo;
          _purchaseDate = po.purchaseDate;
          _gstMode = po.gstMode;
          _allocationMethod = po.chargeAllocationMethod;
          _transportCtrl.text = po.transportCharge > 0
              ? po.transportCharge.toStringAsFixed(2)
              : '';
          _otherChargeCtrl.text = po.otherCharge > 0
              ? po.otherCharge.toStringAsFixed(2)
              : '';
          _paymentMethod = po.paymentMethod;
          _paidAmountCtrl.text = po.paidAmount > 0
              ? po.paidAmount.toStringAsFixed(2)
              : '';
          _payRefCtrl.text = po.paymentReferenceNo ?? '';
          _notesCtrl.text = po.notes ?? '';
          // Backend stores buy_price verbatim in the selected gst_type.
          // Never multiply an INCLUSIVE buy_price by (1 + gstRate/100) again.
          _items = List<PurchaseItemModel>.from(po.items);
          for (final v in po.customFields) {
            _customFieldValues[v.fieldId] = v.value;
          }
          _initialized = true;
        });
        return;
      }
    } else if (widget.initialSupplierId != null &&
        widget.initialSupplierId!.isNotEmpty) {
      final sup = await ref
          .read(supplierRepositoryProvider)
          .getSupplierById(widget.initialSupplierId!);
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

    if (_isEdit &&
        _originalSupplierId != null &&
        chosen.id != _originalSupplierId) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Change Supplier?'),
          content: Text(
            'This purchase and its stock & payment entries will move from ${_supplier?.name ?? 'original supplier'} to ${chosen.name}.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Proceed'),
            ),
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
      clearDefaultBuyPrice: false,
    );
    if (edited != null && mounted) {
      setState(() => _items[index] = edited);
    }
  }

  Future<void> _save({required bool asDraft}) async {
    if (_submitting) return;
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

    if (!asDraft && _isEdit && !_isExistingDraft && _existing != null) {
      if (_existing!.isEditBlockedOnce) {
        setState(
          () => _editFinancialError = 'Purchase can only be edited once.',
        );
        _showError('Purchase can only be edited once.');
        return;
      }
      final plan = PurchaseCalculator.planSafePurchaseEdit(
        original: _existing!,
        next: _buildCandidateModel(settings, summary),
      );
      if (!plan.allowed) {
        setState(() => _editFinancialError = plan.reason);
        _showError(plan.reason ?? 'Edit blocked to protect GST totals.');
        return;
      }
      if (_editFinancialError != null) {
        setState(() => _editFinancialError = null);
      }
    }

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
    if (!asDraft) {
      for (final item in _items) {
        if (item.quantity <= 0) {
          _showError('Quantity must be greater than 0 for "${item.name}".');
          return;
        }
        if (item.sellingPrice <= 0) {
          _showError(
            'Selling price must be greater than 0 for "${item.name}".',
          );
          return;
        }
      }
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
        final validSerials = item.serialNumbers
            .where((s) => s.trim().isNotEmpty)
            .length;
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
            () => d.defaultValue.trim().isNotEmpty
                ? d.defaultValue.trim()
                : 'false',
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
          .map(
            (d) => CustomFieldValue(
              fieldId: d.id,
              label: d.labelName,
              value: _customFieldValues[d.id]!.trim(),
            ),
          )
          .toList();

      final paidAmt = _paymentMethod == PurchasePaymentMethod.none
          ? 0.0
          : (double.tryParse(_paidAmountCtrl.text.trim()) ?? 0.0);

      final rawNotes = _notesCtrl.text.trim();
      final rawRef = _payRefCtrl.text.trim();
      final mergedNote = rawNotes.isNotEmpty
          ? rawNotes
          : (rawRef.isNotEmpty ? rawRef : null);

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
        paymentReferenceNo: rawRef.isEmpty ? null : rawRef,
        notes: mergedNote,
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
        _showError(
          e
              .toString()
              .replaceFirst('Bad state: ', '')
              .replaceFirst('Invalid argument(s): ', ''),
        );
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
            const Icon(
              Icons.check_circle_rounded,
              size: 48,
              color: AppColors.success,
            ),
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
    final maxPayable = (summary.grandTotal * 100).round() / 100.0;
    final currentPaidText = _paidAmountCtrl.text.trim();
    final currentPaidVal = double.tryParse(currentPaidText);
    if (_paymentMethod != PurchasePaymentMethod.none &&
        currentPaidVal != null &&
        currentPaidVal > maxPayable + 0.005) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final clamped = maxPayable > 0 ? maxPayable.toStringAsFixed(2) : '';
        if (_paidAmountCtrl.text.trim() != clamped) {
          setState(() => _paidAmountCtrl.text = clamped);
        }
      });
    }
    final hasMrpError = summary.rows.any((r) => r.isExceedingMrp);
    final editBlockedReason = _computeEditBlockedReason(settings, summary);
    final sagaBanner = _buildSagaBanner();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit Purchase' : 'New Direct Purchase'),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Row(
            children: [
              if (_showDraftButton) ...[
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 46,
                    child: OutlinedButton(
                      onPressed: (_submitting || hasMrpError)
                          ? null
                          : () => _save(asDraft: true),
                      child: Text(
                        _isExistingDraft ? 'Update Draft' : 'Save Draft',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                flex: 3,
                child: SizedBox(
                  height: 46,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                    ),
                    onPressed:
                        (_submitting ||
                            hasMrpError ||
                            _isTerminalStatus ||
                            editBlockedReason != null)
                        ? null
                        : () => _save(asDraft: false),
                    child: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            (_isEdit && !_isExistingDraft)
                                ? 'Update Purchase'
                                : (_isEdit
                                      ? 'Update Purchase'
                                      : 'Confirm Purchase'),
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
        cacheExtent: 1200,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          if ((_editFinancialError ?? editBlockedReason) != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warningBg,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PURCHASE EDIT GST PROTECTION',
                          style: AppTypography.captionBold.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _editFinancialError ?? editBlockedReason!,
                          style: AppTypography.caption.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (sagaBanner != null) ...[sagaBanner, const SizedBox(height: 12)],
          // 1. Supplier & Invoice Details
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('Purchase Details', style: AppTypography.h4),
                    ),
                    if (_isEdit)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _existing?.status == PurchaseStatus.edited
                              ? AppColors.warningBg
                              : AppColors.primaryLighter,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          (_existing?.status == PurchaseStatus.edited
                                  ? 'EDITED'
                                  : (_existing?.version ?? 'v1'))
                              .toUpperCase(),
                          style: AppTypography.captionBold.copyWith(
                            color: _existing?.status == PurchaseStatus.edited
                                ? AppColors.warning
                                : AppColors.primary,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: _isEdit ? null : _selectSupplier,
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Supplier *',
                      suffixIcon: Icon(
                        _isEdit
                            ? Icons.lock_outline_rounded
                            : Icons.search_rounded,
                        size: 18,
                      ),
                    ),
                    child: Text(
                      _supplier?.name ?? 'Tap to select supplier...',
                      style: _supplier == null
                          ? AppTypography.bodyMedium.copyWith(
                              color: AppColors.textMuted,
                            )
                          : AppTypography.bodyMedium.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                    ),
                  ),
                ),
                if (_supplier != null) ...[
                  const SizedBox(height: 6),
                  _buildSupplierSummaryStrip(_supplier!),
                ],
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: 'Supplier Invoice *',
                        hint: 'INV-2026-...',
                        controller: _invoiceCtrl,
                        enabled: !_isEdit,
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
                          if (picked != null) {
                            setState(() => _purchaseDate = picked);
                          }
                        },
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Purchase Date *',
                            suffixIcon: Icon(
                              Icons.calendar_today_outlined,
                              size: 16,
                            ),
                          ),
                          child: Text(
                            DateFormat('dd MMM yy').format(_purchaseDate),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_isEdit) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Supplier and invoice number are locked after creation.',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // 2. Additional Charges & Allocation
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Additional Charges & Allocation',
                  style: AppTypography.h4,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: 'Transport (₹)',
                        hint: '0',
                        controller: _transportCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppTextField(
                        label: 'Other Charges (₹)',
                        hint: '0',
                        controller: _otherChargeCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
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
                  runSpacing: 6,
                  children: ChargeAllocationMethod.values.map((m) {
                    final label = m == ChargeAllocationMethod.byValue
                        ? '${m.label} (Rec.)'
                        : m.label;
                    return ChoiceChip(
                      label: Text(label),
                      selected: _allocationMethod == m,
                      onSelected: (_) => setState(() => _allocationMethod = m),
                    );
                  }).toList(),
                ),
                if (summary.totalGst > 0) ...[
                  const SizedBox(height: 12),
                  _buildGstBreakdownCard(summary),
                ],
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
                    Expanded(
                      child: Text(
                        'Inventory Items (${_items.length})',
                        style: AppTypography.h4,
                      ),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                      ),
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
                      onSelected: _isEdit
                          ? null
                          : (_) => setState(() => _gstMode = m),
                    );
                  }).toList(),
                ),
                if (_isEdit) ...[
                  const SizedBox(height: 4),
                  Text(
                    'GST mode is locked after creation.',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                if (_items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: Text(
                        'No items added yet. Tap "Add Item".',
                        style: AppTypography.caption,
                      ),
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
                        color: row.isExceedingMrp
                            ? AppColors.errorBg.withValues(alpha: 0.4)
                            : AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(AppRadii.md),
                        border: Border.all(
                          color: row.isExceedingMrp
                              ? AppColors.error
                              : AppColors.border,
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
                                  style: AppTypography.bodyMedium.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                onPressed: () => _editItem(i),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: AppColors.error,
                                ),
                                onPressed: () =>
                                    setState(() => _items.removeAt(i)),
                              ),
                            ],
                          ),
                          Text(
                            'Qty: ${item.quantity.toStringAsFixed(0)} ${item.unit} · Buy: ${_inr.format(item.buyPrice)} · GST ${item.gstRate == item.gstRate.roundToDouble() ? item.gstRate.toInt() : item.gstRate}%'
                            '${item.sellingPrice > 0 ? ' · SP: ${_inr.format(item.sellingPrice)}' : ''}'
                            '${item.mrp != null && item.mrp! > 0 ? ' · MRP: ${_inr.format(item.mrp!)}' : ''}',
                            style: AppTypography.caption,
                          ),
                          const SizedBox(height: 4),
                          if (item.batchTracking || item.serialTracking) ...[
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                if (item.batchTracking &&
                                    (item.batchNumber ?? '').isNotEmpty)
                                  Text(
                                    'Batch: ${item.batchNumber}',
                                    style: AppTypography.caption.copyWith(
                                      color: AppColors.primary,
                                    ),
                                  ),
                                if (item.serialTracking)
                                  Text(
                                    'Serials: ${item.serialNumbers.length}/${item.quantity.floor()}',
                                    style: AppTypography.caption.copyWith(
                                      color: AppColors.primary,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 3),
                          ],
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Text(
                                  'Landed: ${_inr.format(row.landedCostPerUnit)}/u'
                                  '${row.allocTotal > 0 ? ' (+${_inr.format(row.allocTotal)} chg)' : ''}',
                                  style: AppTypography.captionBold,
                                ),
                              ),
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
                          if (row.sellingPriceInclusive > 0) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Est. Profit: ${_inr.format(row.profitAmount)}/u (${row.marginPercent.toStringAsFixed(1)}%)',
                              style: AppTypography.caption.copyWith(
                                color: row.profitAmount >= 0
                                    ? AppColors.success
                                    : AppColors.error,
                              ),
                            ),
                          ],
                          if (row.isExceedingMrp)
                            Text(
                              'Selling price ₹${row.sellingPriceInclusive.toStringAsFixed(2)} exceeds MRP ₹${item.mrp?.toStringAsFixed(2)}',
                              style: AppTypography.captionBold.copyWith(
                                color: AppColors.error,
                              ),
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
                  children:
                      [
                        PurchasePaymentMethod.none,
                        PurchasePaymentMethod.cash,
                        PurchasePaymentMethod.upi,
                        PurchasePaymentMethod.card,
                        PurchasePaymentMethod.bank,
                      ].map((m) {
                        return ChoiceChip(
                          label: Text(
                            m == PurchasePaymentMethod.none
                                ? 'Unpaid'
                                : m.label,
                          ),
                          selected: _paymentMethod == m,
                          onSelected: (_) => setState(() {
                            _paymentMethod = m;
                            if (m == PurchasePaymentMethod.none) {
                              _paidAmountCtrl.clear();
                              _payRefCtrl.clear();
                            }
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
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (raw) {
                            final numVal = double.tryParse(raw.trim());
                            if (numVal != null && numVal > maxPayable) {
                              final clamped = maxPayable > 0
                                  ? maxPayable.toStringAsFixed(2)
                                  : '';
                              _paidAmountCtrl.value = TextEditingValue(
                                text: clamped,
                                selection: TextSelection.collapsed(
                                  offset: clamped.length,
                                ),
                              );
                              ToastService.warning(
                                maxPayable > 0
                                    ? 'Paid amount cannot exceed Grand Total (${_inr.format(maxPayable)}).'
                                    : 'Please add items with a valid amount before entering payment.',
                              );
                            }
                            setState(() {});
                          },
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
                  color: summary.outstanding > 0.009
                      ? AppColors.error
                      : AppColors.success,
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

  Widget? _buildSagaBanner() {
    final raw = _existing?.sagaStatus?.trim().toUpperCase();
    if (raw == null || raw.isEmpty || raw == 'COMPLETED') return null;
    final isDanger =
        raw == 'RECOVERY_REQUIRED' ||
        raw == 'COMPENSATION_FAILED' ||
        raw == 'COMPENSATED';
    final label = switch (raw) {
      'COMPENSATED' => 'Rolled Back (Compensated)',
      'RECOVERY_REQUIRED' => 'Recovery Required (DLQ)',
      'COMPENSATION_FAILED' => 'Compensation Failed',
      'COMPENSATING' => 'Rolling Back',
      'PENDING' => 'Pending',
      _ => 'Processing',
    };
    final msg = switch (raw) {
      'COMPENSATED' =>
        'Transaction failed and all prior steps were compensated.',
      'RECOVERY_REQUIRED' =>
        'Forward step and compensation failed. Manual DLQ resolution is required.',
      'COMPENSATION_FAILED' =>
        'Rollback compensation failed. Inspect transaction logs before retrying.',
      'COMPENSATING' => 'Transaction failed and is currently compensating.',
      _ => 'Distributed transaction in progress.',
    };
    final fg = isDanger ? AppColors.error : AppColors.info;
    final bg = isDanger ? AppColors.errorBg : AppColors.infoBg;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: fg.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  style: AppTypography.captionBold.copyWith(color: fg),
                ),
                const SizedBox(height: 2),
                Text(
                  msg,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSupplierSummaryStrip(SupplierModel s) {
    final addr = s.address.fullAddress.trim().isNotEmpty
        ? s.address.fullAddress.trim()
        : (s.address.city.trim().isNotEmpty ? s.address.city.trim() : '');
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 6,
        children: [
          if (s.phone.trim().isNotEmpty)
            _miniInfo(Icons.phone_outlined, 'Phone', s.phone.trim()),
          if ((s.email ?? '').trim().isNotEmpty)
            _miniInfo(
              Icons.mail_outline_rounded,
              'Email',
              (s.email ?? '').trim(),
            ),
          if ((s.gstNumber ?? '').trim().isNotEmpty)
            _miniInfo(
              Icons.description_outlined,
              'GST',
              s.gstNumber!.trim().toUpperCase(),
            ),
          if (addr.isNotEmpty)
            _miniInfo(Icons.location_on_outlined, 'Address', addr),
        ],
      ),
    );
  }

  Widget _miniInfo(IconData icon, String label, String value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppColors.textMuted),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            '$label: $value',
            style: AppTypography.caption.copyWith(
              color: AppColors.textSecondary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildGstBreakdownCard(PurchaseSummaryCalculation summary) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _isGstExpanded = !_isGstExpanded),
            borderRadius: BorderRadius.circular(AppRadii.md),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'GST Rate Breakdown',
                      style: AppTypography.captionBold.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  Text(
                    'Total GST: ${_inr.format(summary.totalGst)}',
                    style: AppTypography.captionBold,
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    _isGstExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: AppColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (_isGstExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(height: 12),
                  ...summary.gstBreakdown.entries.map((entry) {
                    final rate = entry.key;
                    final amt = entry.value;
                    final baseForRate = _items.fold<double>(0.0, (acc, p) {
                      if ((p.gstRate - rate).abs() < 0.001) {
                        return acc + (p.quantity * p.buyPrice);
                      }
                      return acc;
                    });
                    final rateLabel = rate == rate.roundToDouble()
                        ? rate.toInt().toString()
                        : rate.toString();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'GST $rateLabel% (on ${_inr.format(baseForRate)})',
                            style: AppTypography.caption,
                          ),
                          Text(
                            _inr.format(amt),
                            style: AppTypography.captionBold,
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 4),
                  Text(
                    'Product base: ${_inr.format(summary.subtotal)} + GST: ${_inr.format(summary.totalGst)} = ${_inr.format(summary.subtotal + summary.totalGst)} with GST',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.textMuted,
                      fontStyle: FontStyle.italic,
                    ),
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
                  initialValue: def.options.contains(currentVal)
                      ? currentVal
                      : null,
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
                        () => _customFieldValues[def.id] = DateFormat(
                          'yyyy-MM-dd',
                        ).format(picked),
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
            child: Text(
              label,
              style: bold
                  ? AppTypography.bodyMedium.copyWith(
                      fontWeight: FontWeight.w700,
                    )
                  : AppTypography.bodySmall,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              val,
              textAlign: TextAlign.right,
              style: AppTypography.monoBold.copyWith(
                color: color ?? AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
