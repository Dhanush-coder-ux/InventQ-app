import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../suppliers/data/models/supplier_model.dart';
import '../../../suppliers/data/repositories/supplier_repository.dart';
import '../../data/models/purchase_model.dart';
import '../../data/providers/purchase_providers.dart';
import '../../data/providers/purchase_sync_helper.dart';
import '../../data/repositories/purchase_repository.dart';
import '../../utils/purchase_calculator.dart';
import '../widgets/purchase_item_picker_sheet.dart';

/// Purchase Order (PO_CREATE) Create / Edit screen matching React `GrnForm.tsx`.
class PurchaseOrderFormScreen extends ConsumerStatefulWidget {
  final String? poId;

  const PurchaseOrderFormScreen({super.key, this.poId});

  @override
  ConsumerState<PurchaseOrderFormScreen> createState() =>
      _PurchaseOrderFormScreenState();
}

class _PurchaseOrderFormScreenState
    extends ConsumerState<PurchaseOrderFormScreen> {
  final _invoiceCtrl = TextEditingController();
  final _transportCtrl = TextEditingController();
  final _otherChargeCtrl = TextEditingController();
  final _paidAmountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  SupplierModel? _supplier;
  DateTime _poDate = DateTime.now();
  GstPricingMode _gstMode = GstPricingMode.inclusive;
  ChargeAllocationMethod _allocationMethod = ChargeAllocationMethod.byValue;
  PurchasePaymentMethod _paymentMethod = PurchasePaymentMethod.cash;
  List<PurchaseItemModel> _items = [];

  PurchaseModel? _existing;
  bool _initialized = false;
  bool _submitting = false;

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  bool get _isEdit => widget.poId != null;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    if (widget.poId != null) {
      final po = await ref.read(purchaseRepositoryProvider).getPurchaseById(widget.poId!);
      if (po != null) {
        final sup = await ref.read(supplierRepositoryProvider).getSupplierById(po.supplierId);
        if (!mounted) return;
        setState(() {
          _existing = po;
          _supplier = sup;
          _invoiceCtrl.text = po.invoiceNo;
          _poDate = po.purchaseDate;
          _gstMode = po.gstMode;
          _allocationMethod = po.chargeAllocationMethod;
          _transportCtrl.text = po.transportCharge > 0 ? po.transportCharge.toStringAsFixed(2) : '';
          _otherChargeCtrl.text = po.otherCharge > 0 ? po.otherCharge.toStringAsFixed(2) : '';
          _paymentMethod = po.paymentMethod == PurchasePaymentMethod.none
              ? PurchasePaymentMethod.cash
              : po.paymentMethod;
          _paidAmountCtrl.text = po.paidAmount > 0 ? po.paidAmount.toStringAsFixed(2) : '';
          _notesCtrl.text = po.notes ?? '';
          _items = List<PurchaseItemModel>.from(po.items);
          _initialized = true;
        });
        return;
      }
    }
    if (mounted) setState(() => _initialized = true);
  }

  @override
  void dispose() {
    for (final c in [_invoiceCtrl, _transportCtrl, _otherChargeCtrl, _paidAmountCtrl, _notesCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _addItem() async {
    final added = await pickProductForPurchaseSheet(
      context,
      ref,
      existingItems: _items,
      isPoMode: true,
    );
    if (added == null || !mounted) return;
    final edited = await editPurchaseLineSheet(context, item: added, isPoMode: true);
    if (edited != null && mounted) {
      setState(() => _items.add(edited));
    }
  }

  Future<void> _savePo() async {
    if (_supplier == null) {
      _showError('Please select a supplier.');
      return;
    }
    if (_items.isEmpty) {
      _showError('Please add at least one product to the PO.');
      return;
    }

    final settings = ref.read(purchaseSettingsProvider);
    final summary = PurchaseCalculator.calculateSummary(
      items: _items,
      transportCharge: double.tryParse(_transportCtrl.text.trim()) ?? 0.0,
      otherCharge: double.tryParse(_otherChargeCtrl.text.trim()) ?? 0.0,
      allocationMethod: _allocationMethod,
      gstMode: _gstMode,
      isGstRegistered: settings.isGstRegistered,
      paidAmount: double.tryParse(_paidAmountCtrl.text.trim()) ?? 0.0,
      includeChargesInGrandTotal: true,
    );

    setState(() => _submitting = true);
    try {
      final paid = double.tryParse(_paidAmountCtrl.text.trim()) ?? 0.0;
      final model = PurchaseModel(
        id: _existing?.id ?? '',
        uiId: _existing?.uiId ?? '',
        poReference: _existing?.poReference,
        type: PurchaseRecordType.poCreate,
        status: _existing?.status ?? PurchaseStatus.pending,
        supplierId: _supplier!.id,
        supplierName: _supplier!.name,
        invoiceNo: _invoiceCtrl.text.trim(),
        purchaseDate: _poDate,
        gstMode: _gstMode,
        isGstRegistered: settings.isGstRegistered,
        chargeAllocationMethod: _allocationMethod,
        transportCharge: double.tryParse(_transportCtrl.text.trim()) ?? 0.0,
        otherCharge: double.tryParse(_otherChargeCtrl.text.trim()) ?? 0.0,
        subtotal: summary.subtotal,
        totalGst: summary.totalGst,
        grandTotal: summary.grandTotal,
        paidAmount: paid,
        paymentMethod: paid > 0 ? _paymentMethod : PurchasePaymentMethod.none,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        items: _items,
        createdAt: _existing?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final repo = ref.read(purchaseRepositoryProvider);
      final saved = _isEdit ? await repo.updatePurchaseOrder(model) : await repo.createPurchaseOrder(model);
      invalidatePurchaseAndSupplierProviders(ref, supplierId: saved.supplierId, purchaseId: saved.id);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_isEdit ? 'PO updated' : 'PO ${saved.poReference ?? saved.uiId} created')),
        );
        context.pop(saved);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        _showError('$e');
      }
    }
  }

  Future<void> _saveDraftPo() async {
    final summary = PurchaseCalculator.calculateSummary(
      items: _items,
      transportCharge: double.tryParse(_transportCtrl.text.trim()) ?? 0.0,
      otherCharge: double.tryParse(_otherChargeCtrl.text.trim()) ?? 0.0,
      allocationMethod: _allocationMethod,
      gstMode: _gstMode,
      isGstRegistered: ref.read(purchaseSettingsProvider).isGstRegistered,
      paidAmount: double.tryParse(_paidAmountCtrl.text.trim()) ?? 0.0,
      includeChargesInGrandTotal: true,
    );
    final now = DateTime.now();
    final draft = PurchaseLocalDraft(
      id: 'po-draft-${now.microsecondsSinceEpoch}',
      displayName: _supplier?.name ?? 'Draft PO (${_items.length} items)',
      savedAt: now,
      purchase: PurchaseModel(
        id: '',
        type: PurchaseRecordType.poCreate,
        status: PurchaseStatus.draft,
        supplierId: _supplier?.id ?? '',
        supplierName: _supplier?.name ?? 'Draft Supplier',
        invoiceNo: _invoiceCtrl.text.trim(),
        purchaseDate: _poDate,
        gstMode: _gstMode,
        chargeAllocationMethod: _allocationMethod,
        transportCharge: double.tryParse(_transportCtrl.text.trim()) ?? 0.0,
        otherCharge: double.tryParse(_otherChargeCtrl.text.trim()) ?? 0.0,
        subtotal: summary.subtotal,
        totalGst: summary.totalGst,
        grandTotal: summary.grandTotal,
        paidAmount: double.tryParse(_paidAmountCtrl.text.trim()) ?? 0.0,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        items: _items,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await ref.read(purchaseRepositoryProvider).saveLocalDraft(draft);
    ref.invalidate(purchaseDraftsProvider);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('PO saved as local draft.')),
    );
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppColors.error),
    );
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
      paidAmount: double.tryParse(_paidAmountCtrl.text.trim()) ?? 0.0,
      includeChargesInGrandTotal: true,
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit Purchase Order' : 'New Purchase Order (PO)'),
        actions: [
          TextButton.icon(
            onPressed: _saveDraftPo,
            icon: const Icon(Icons.save_outlined, size: 17),
            label: const Text('Draft'),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: AppButton(
            text: _isEdit ? 'Update PO' : 'Confirm PO',
            isFullWidth: true,
            isLoading: _submitting,
            onPressed: _savePo,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Order Header', style: AppTypography.h4),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () async {
                    final sup = await pickSupplierSheet(context, ref);
                    if (sup != null && mounted) setState(() => _supplier = sup);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Supplier *',
                      suffixIcon: Icon(Icons.search_rounded),
                    ),
                    child: Text(
                      _supplier?.name ?? 'Select supplier...',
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
                        label: 'Invoice / Ref (optional)',
                        hint: 'Optional',
                        controller: _invoiceCtrl,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate: _poDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (d != null) setState(() => _poDate = d);
                        },
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Order Date *',
                            suffixIcon: Icon(Icons.calendar_today_outlined, size: 16),
                          ),
                          child: Text(DateFormat('dd MMM yy').format(_poDate)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('Ordered Items (${_items.length})', style: AppTypography.h4)),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                      onPressed: _addItem,
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Add Item'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Batch & serial tracking numbers are assigned during physical Goods Receipt (GRN).',
                  style: AppTypography.caption,
                ),
                const SizedBox(height: 10),
                ...List.generate(_items.length, (i) {
                  final item = _items[i];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${item.name}${item.variantName != null ? ' (${item.variantName})' : ''}',
                                style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600),
                              ),
                              Text(
                                'Qty: ${item.quantity.toStringAsFixed(0)} × ${_inr.format(item.buyPrice)} · GST ${item.gstRate.toStringAsFixed(0)}%',
                                style: AppTypography.caption,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          onPressed: () async {
                            final edited = await editPurchaseLineSheet(
                              context,
                              item: item,
                              isPoMode: true,
                            );
                            if (edited != null && mounted) setState(() => _items[i] = edited);
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.error),
                          onPressed: () => setState(() => _items.removeAt(i)),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Charges & Advance Payment', style: AppTypography.h4),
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
                Text('Charge Allocation', style: AppTypography.label),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: ChargeAllocationMethod.values.map((m) {
                    return ChoiceChip(
                      label: Text(m.label),
                      selected: _allocationMethod == m,
                      selectedColor: AppColors.primaryLighter,
                      onSelected: (_) => setState(() => _allocationMethod = m),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Text('GST Mode', style: AppTypography.label),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: GstPricingMode.values.map((mode) {
                    return ChoiceChip(
                      label: Text(mode.label),
                      selected: _gstMode == mode,
                      selectedColor: AppColors.primaryLighter,
                      onSelected: (_) => setState(() => _gstMode = mode),
                    );
                  }).toList(),
                ),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: Text('Subtotal', style: AppTypography.bodySmall)),
                    Text(_inr.format(summary.subtotal), style: AppTypography.monoBold),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: Text('GST', style: AppTypography.bodySmall)),
                    Text(_inr.format(summary.totalGst), style: AppTypography.monoBold),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Order Total (Incl. Charges)',
                        style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(_inr.format(summary.grandTotal), style: AppTypography.monoBold),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    PurchasePaymentMethod.cash,
                    PurchasePaymentMethod.upi,
                    PurchasePaymentMethod.card,
                    PurchasePaymentMethod.bank,
                  ].map((m) {
                    return ChoiceChip(
                      label: Text(m.label),
                      selected: _paymentMethod == m,
                      selectedColor: AppColors.primaryLighter,
                      onSelected: (_) => setState(() => _paymentMethod = m),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                AppTextField(
                  label: 'Advance Paid (optional)',
                  hint: '0.00',
                  controller: _paidAmountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
