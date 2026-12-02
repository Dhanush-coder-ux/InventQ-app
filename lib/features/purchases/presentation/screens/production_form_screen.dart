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
import '../../data/models/purchase_model.dart';
import '../../data/providers/purchase_providers.dart';
import '../../data/providers/purchase_sync_helper.dart';
import '../../data/repositories/purchase_repository.dart';
import '../widgets/purchase_item_picker_sheet.dart';

/// Standalone Production Entry screen matching React `ProductionForm.tsx` (`/production-entry/add`).
class ProductionFormScreen extends ConsumerStatefulWidget {
  const ProductionFormScreen({super.key});

  @override
  ConsumerState<ProductionFormScreen> createState() =>
      _ProductionFormScreenState();
}

class _ProductionFormScreenState extends ConsumerState<ProductionFormScreen> {
  final _locationCtrl = TextEditingController(text: 'Main Workshop');
  final _supervisorCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  final _batchCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  final _laborCtrl = TextEditingController();
  final _overheadCtrl = TextEditingController();
  final _packagingCtrl = TextEditingController();
  final _equipmentCtrl = TextEditingController();
  final _otherProdCtrl = TextEditingController();
  final _transportCtrl = TextEditingController();
  final _otherChargeCtrl = TextEditingController();
  final _paidAmountCtrl = TextEditingController();

  DateTime _productionDate = DateTime.now();
  String _productionStatus = 'Completed';
  ChargeAllocationMethod _allocationMethod = ChargeAllocationMethod.byValue;
  PurchasePaymentMethod _paymentMethod = PurchasePaymentMethod.cash;
  final List<PurchaseItemModel> _items = [];
  bool _submitting = false;

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _refCtrl.text = 'PRD-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    for (final c in [
      _locationCtrl,
      _supervisorCtrl,
      _refCtrl,
      _batchCtrl,
      _notesCtrl,
      _laborCtrl,
      _overheadCtrl,
      _packagingCtrl,
      _equipmentCtrl,
      _otherProdCtrl,
      _transportCtrl,
      _otherChargeCtrl,
      _paidAmountCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, double> get _productionCosts => {
        'labor': double.tryParse(_laborCtrl.text.trim()) ?? 0.0,
        'overhead': double.tryParse(_overheadCtrl.text.trim()) ?? 0.0,
        'packaging': double.tryParse(_packagingCtrl.text.trim()) ?? 0.0,
        'equipment': double.tryParse(_equipmentCtrl.text.trim()) ?? 0.0,
        'other': double.tryParse(_otherProdCtrl.text.trim()) ?? 0.0,
      };

  double get _totalProductionCosts =>
      _productionCosts.values.fold<double>(0.0, (a, b) => a + b);

  double get _transportCharge => double.tryParse(_transportCtrl.text.trim()) ?? 0.0;
  double get _otherCharge => double.tryParse(_otherChargeCtrl.text.trim()) ?? 0.0;

  double get _totalAllocatedPool =>
      _totalProductionCosts + _transportCharge + _otherCharge;

  double _allocatedCostPerUnit(PurchaseItemModel item) {
    final pool = _totalAllocatedPool;
    if (pool <= 0 || item.quantity <= 0) return 0.0;
    final totalQty = _items.fold<double>(0.0, (a, i) => a + i.quantity);
    final totalVal = _items.fold<double>(0.0, (a, i) => a + i.quantity * i.buyPrice);
    switch (_allocationMethod) {
      case ChargeAllocationMethod.byValue:
        if (totalVal <= 0) return 0.0;
        return (((item.quantity * item.buyPrice) / totalVal) * pool) / item.quantity;
      case ChargeAllocationMethod.byUnit:
        if (totalQty <= 0) return 0.0;
        return pool / totalQty;
      case ChargeAllocationMethod.equally:
        if (_items.isEmpty) return 0.0;
        return (pool / _items.length) / item.quantity;
      case ChargeAllocationMethod.none:
        return 0.0;
    }
  }

  Future<void> _addItem() async {
    final added = await pickProductForPurchaseSheet(
      context,
      ref,
      existingItems: _items,
    );
    if (added == null || !mounted) return;
    final edited = await editPurchaseLineSheet(context, item: added);
    if (edited != null && mounted) {
      setState(() => _items.add(edited));
    }
  }

  PurchaseModel _buildModel({bool asDraft = false}) {
    final now = DateTime.now();
    final baseSubtotal = _items.fold<double>(0.0, (s, i) => s + i.quantity * i.buyPrice);
    final grandTotal = baseSubtotal + _totalAllocatedPool;
    final paid = double.tryParse(_paidAmountCtrl.text.trim()) ?? 0.0;
    return PurchaseModel(
      id: '',
      type: PurchaseRecordType.production,
      status: asDraft ? PurchaseStatus.draft : PurchaseStatus.completed,
      supplierId: 'INTERNAL_PRODUCTION',
      supplierName: 'Internal Workshop',
      invoiceNo: _refCtrl.text.trim(),
      purchaseDate: _productionDate,
      gstMode: GstPricingMode.exclusive,
      isGstRegistered: ref.read(purchaseSettingsProvider).isGstRegistered,
      chargeAllocationMethod: _allocationMethod,
      transportCharge: _transportCharge,
      otherCharge: _otherCharge,
      subtotal: baseSubtotal,
      totalGst: 0,
      grandTotal: grandTotal,
      paidAmount: paid,
      paymentMethod: paid > 0 ? _paymentMethod : PurchasePaymentMethod.none,
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      items: List<PurchaseItemModel>.from(_items),
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> _saveDraft() async {
    final now = DateTime.now();
    final draft = PurchaseLocalDraft(
      id: 'prd-draft-${now.microsecondsSinceEpoch}',
      displayName: _batchCtrl.text.trim().isNotEmpty
          ? 'Production · ${_batchCtrl.text.trim()}'
          : 'Production Draft (${_items.length} items)',
      savedAt: now,
      purchase: _buildModel(asDraft: true),
    );
    await ref.read(purchaseRepositoryProvider).saveLocalDraft(draft);
    ref.invalidate(purchaseDraftsProvider);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Production entry saved as draft.')),
    );
  }

  Future<void> _submit() async {
    if (_batchCtrl.text.trim().isEmpty) {
      _showError('Production batch number is required.');
      return;
    }
    if (_items.isEmpty) {
      _showError('Add at least one finished product.');
      return;
    }

    setState(() => _submitting = true);
    try {
      final created = await ref.read(purchaseRepositoryProvider).createProductionEntry(
            _buildModel(),
            location: _locationCtrl.text.trim(),
            supervisor: _supervisorCtrl.text.trim(),
            referenceNo: _refCtrl.text.trim(),
            batchNo: _batchCtrl.text.trim(),
            productionStatus: _productionStatus,
            productionCosts: _productionCosts,
          );
      invalidatePurchaseAndSupplierProviders(ref, purchaseId: created.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Production entry recorded and finished stock updated.'),
          backgroundColor: AppColors.success,
        ),
      );
      context.pop(created);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _showError(e.toString());
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppColors.error),
    );
  }

  @override
  Widget build(BuildContext context) {
    final baseSubtotal = _items.fold<double>(0.0, (s, i) => s + i.quantity * i.buyPrice);
    final grandTotal = baseSubtotal + _totalAllocatedPool;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Production Entry'),
        actions: [
          TextButton.icon(
            onPressed: _saveDraft,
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
            text: 'Record Production (${_inr.format(grandTotal)})',
            isFullWidth: true,
            isLoading: _submitting,
            onPressed: _submit,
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
                Text('1. Production Batch Details', style: AppTypography.h4),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: 'Batch Number *',
                        hint: 'BATCH-2026-01',
                        controller: _batchCtrl,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppTextField(
                        label: 'Reference No',
                        hint: 'PRD-001',
                        controller: _refCtrl,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: 'Workshop / Location',
                        hint: 'Main Workshop',
                        controller: _locationCtrl,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppTextField(
                        label: 'Supervisor',
                        hint: 'Floor lead',
                        controller: _supervisorCtrl,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final d = await showDatePicker(
                            context: context,
                            initialDate: _productionDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (d != null) setState(() => _productionDate = d);
                        },
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Production Date *',
                            suffixIcon: Icon(Icons.calendar_today_outlined, size: 16),
                          ),
                          child: Text(DateFormat('dd MMM yy').format(_productionDate)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _productionStatus,
                        decoration: const InputDecoration(labelText: 'Stage'),
                        items: const [
                          DropdownMenuItem(value: 'In Progress', child: Text('In Progress')),
                          DropdownMenuItem(value: 'Quality Check', child: Text('Quality Check')),
                          DropdownMenuItem(value: 'Completed', child: Text('Completed')),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _productionStatus = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                AppTextField(
                  label: 'Notes (optional)',
                  hint: 'Raw materials & shift remarks',
                  controller: _notesCtrl,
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
                    Expanded(
                      child: Text('2. Finished Goods (${_items.length})', style: AppTypography.h4),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                      onPressed: _addItem,
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Add Product'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_items.isEmpty)
                  Text(
                    'Select finished inventory items produced in this batch.',
                    style: AppTypography.caption,
                  )
                else
                  ...List.generate(_items.length, (i) {
                    final item = _items[i];
                    final netUnitCost = item.buyPrice + _allocatedCostPerUnit(item);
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
                                Text(item.name, style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600)),
                                Text(
                                  'Qty: ${item.quantity.toStringAsFixed(0)} · Base: ${_inr.format(item.buyPrice)} · Net/Unit: ${_inr.format(netUnitCost)} · Sell: ${_inr.format(item.sellingPrice)}',
                                  style: AppTypography.caption,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () async {
                              final edited = await editPurchaseLineSheet(context, item: item);
                              if (edited != null && mounted) {
                                setState(() => _items[i] = edited);
                              }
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
                Text('3. Production Overheads & Allocation', style: AppTypography.h4),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: 'Labor (₹)',
                        hint: '0',
                        controller: _laborCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppTextField(
                        label: 'Overhead (₹)',
                        hint: '0',
                        controller: _overheadCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: 'Packaging (₹)',
                        hint: '0',
                        controller: _packagingCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppTextField(
                        label: 'Equipment (₹)',
                        hint: '0',
                        controller: _equipmentCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: 'Other Prod Cost (₹)',
                        hint: '0',
                        controller: _otherProdCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppTextField(
                        label: 'Transport (₹)',
                        hint: '0',
                        controller: _transportCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                AppTextField(
                  label: 'Other Charges (₹)',
                  hint: '0',
                  controller: _otherChargeCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                Text('Cost Allocation Method', style: AppTypography.label),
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
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Total Overheads & Charges', style: AppTypography.bodySmall),
                    Text(_inr.format(_totalAllocatedPool), style: AppTypography.monoBold),
                  ],
                ),
                const SizedBox(height: 6),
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
                const SizedBox(height: 8),
                AppTextField(
                  label: 'Amount Paid (optional)',
                  hint: '0.00',
                  controller: _paidAmountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
