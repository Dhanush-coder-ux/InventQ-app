import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../products/data/models/product_model.dart';
import '../../../products/data/repositories/product_repository.dart';
import '../../data/models/purchase_model.dart';
import '../../data/providers/purchase_providers.dart';
import '../../data/providers/purchase_sync_helper.dart';
import '../../data/repositories/purchase_repository.dart';
import '../../utils/purchase_calculator.dart';

class _ReceiveLineState {
  final PurchaseItemModel poItem;
  double receiveNow;
  bool isNewBatch;
  String? batchId;
  String batchNum;
  DateTime? mfgDate;
  DateTime? expDate;
  List<String> serials;
  List<ProductBatchModel> availableBatches;

  _ReceiveLineState({
    required this.poItem,
    this.availableBatches = const [],
  })  : receiveNow = 0,
        isNewBatch = false,
        batchNum = '',
        serials = const [];

  double get remaining => poItem.remainingToReceive;
}

/// Goods Receipt Note (PO_UPDATE) screen matching React `ReceiveGoodsForm.tsx`.
class ReceiveGoodsScreen extends ConsumerStatefulWidget {
  final String? poId;

  const ReceiveGoodsScreen({super.key, this.poId});

  @override
  ConsumerState<ReceiveGoodsScreen> createState() => _ReceiveGoodsScreenState();
}

class _ReceiveGoodsScreenState extends ConsumerState<ReceiveGoodsScreen> {
  static const List<String> _warehouses = [
    'Main Warehouse',
    'Secondary Warehouse',
    'Shop Floor',
  ];

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  PurchaseModel? _po;
  List<_ReceiveLineState> _lines = [];
  String _warehouse = _warehouses.first;
  DateTime _receiptDate = DateTime.now();
  PurchaseStatus? _manualStatusOverride;
  PurchasePaymentMethod _paymentMethod = PurchasePaymentMethod.cash;

  final _invoiceCtrl = TextEditingController();
  final _receivedByCtrl = TextEditingController(text: 'Store Admin');
  final _paidAmountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.poId != null && widget.poId!.isNotEmpty) {
      _loadPo(widget.poId!);
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    for (final c in [_invoiceCtrl, _receivedByCtrl, _paidAmountCtrl, _notesCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadPo(String id) async {
    setState(() => _loading = true);
    final po = await ref.read(purchaseRepositoryProvider).getPurchaseById(id);
    if (po == null || !mounted) {
      setState(() => _loading = false);
      return;
    }

    final prodRepo = ref.read(productRepositoryProvider);
    final lines = <_ReceiveLineState>[];
    for (final item in po.items) {
      final prod = await prodRepo.getProductById(item.productId);
      lines.add(
        _ReceiveLineState(
          poItem: item,
          availableBatches: prod?.batches ?? const [],
        ),
      );
    }

    if (mounted) {
      setState(() {
        _po = po;
        _lines = lines;
        _loading = false;
      });
    }
  }

  Future<void> _pickPoSheet() async {
    final pos = await ref.read(purchaseRepositoryProvider).getPurchaseOrders();
    final openPos = pos.where((p) => p.canReceiveGoods).toList();
    if (!mounted) return;

    final chosen = await AppBottomSheet.show<PurchaseModel>(
      context: context,
      title: 'Select Open Purchase Order',
      child: openPos.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No pending or partial Purchase Orders available.'),
            )
          : ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              itemCount: openPos.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (ctx, i) {
                final po = openPos[i];
                return AppCard(
                  onTap: () => Navigator.of(ctx).pop(po),
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(po.poReference ?? po.uiId, style: AppTypography.monoBold),
                            Text(po.supplierName, style: AppTypography.bodySmall),
                          ],
                        ),
                      ),
                      AppBadge(
                        label: po.status.label,
                        type: po.status == PurchaseStatus.partial ? AppBadgeType.info : AppBadgeType.warning,
                      ),
                    ],
                  ),
                );
              },
            ),
    );

    if (chosen != null) {
      await _loadPo(chosen.id);
    }
  }

  void _receiveAll() {
    setState(() {
      for (final line in _lines) {
        line.receiveNow = line.remaining;
      }
    });
  }

  Future<void> _openBatchModal(_ReceiveLineState line) async {
    bool isNew = line.isNewBatch || line.availableBatches.isEmpty;
    String? selectedId = line.batchId;
    final batchCtrl = TextEditingController(text: line.batchNum);
    DateTime? mfg = line.mfgDate;
    DateTime? exp = line.expDate;

    await AppBottomSheet.show<void>(
      context: context,
      title: 'Batch Selection · ${line.poItem.name}',
      child: StatefulBuilder(
        builder: (ctx, setModalState) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Existing Batch'),
                      selected: !isNew,
                      onSelected: (_) => setModalState(() => isNew = false),
                    ),
                    ChoiceChip(
                      label: const Text('New Batch'),
                      selected: isNew,
                      onSelected: (_) => setModalState(() => isNew = true),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (isNew) ...[
                  AppTextField(
                    label: 'Batch Number *',
                    hint: 'e.g. BATCH-2026-01',
                    controller: batchCtrl,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: ctx,
                              initialDate: mfg ?? DateTime.now(),
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2040),
                            );
                            if (d != null) setModalState(() => mfg = d);
                          },
                          child: Text(mfg != null ? 'Mfg: ${DateFormat('dd/MM/yy').format(mfg!)}' : 'Mfg Date'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: ctx,
                              initialDate: exp ?? DateTime.now().add(const Duration(days: 180)),
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2045),
                            );
                            if (d != null) setModalState(() => exp = d);
                          },
                          child: Text(exp != null ? 'Exp: ${DateFormat('dd/MM/yy').format(exp!)}' : 'Exp Date'),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  if (line.availableBatches.isEmpty)
                    Text('No existing batches found. Switch to "New Batch".', style: AppTypography.bodySmall)
                  else
                    ...line.availableBatches.map((b) {
                      final active = selectedId == b.id;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          onTap: () => setModalState(() => selectedId = b.id),
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            children: [
                              Icon(
                                active ? Icons.radio_button_checked : Icons.radio_button_off,
                                color: active ? AppColors.primary : AppColors.textMuted,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${b.batchNumber} (Exp: ${DateFormat('dd/MM/yy').format(b.expDate)})',
                                  style: AppTypography.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
                const SizedBox(height: 16),
                AppButton(
                  text: 'Confirm Batch',
                  isFullWidth: true,
                  onPressed: () {
                    setState(() {
                      line.isNewBatch = isNew;
                      if (isNew) {
                        line.batchId = null;
                        line.batchNum = batchCtrl.text.trim();
                        line.mfgDate = mfg;
                        line.expDate = exp;
                      } else {
                        line.batchId = selectedId;
                        final found = line.availableBatches.where((b) => b.id == selectedId).firstOrNull;
                        line.batchNum = found?.batchNumber ?? '';
                      }
                    });
                    Navigator.pop(ctx);
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openBulkSerialModal(_ReceiveLineState line) async {
    final req = line.receiveNow.round();
    final ctrl = TextEditingController(text: line.serials.join('\n'));
    String? errText;

    await AppBottomSheet.show<void>(
      context: context,
      title: 'Bulk Import Serials (Req: $req)',
      child: StatefulBuilder(
        builder: (ctx, setModalState) {
          final parsed = ctrl.text
              .split(RegExp(r'[\n,\s]+'))
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toSet()
              .toList();
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Paste serial numbers separated by newlines, commas, or spaces.', style: AppTypography.caption),
                const SizedBox(height: 10),
                AppTextField(
                  label: 'Serial Numbers',
                  hint: 'SN1001\nSN1002\n...',
                  controller: ctrl,
                  maxLines: 6,
                  errorText: errText,
                  onChanged: (_) => setModalState(() => errText = null),
                ),
                const SizedBox(height: 8),
                Text(
                  '${parsed.length} / $req detected',
                  style: AppTypography.captionBold.copyWith(
                    color: parsed.length == req ? AppColors.success : AppColors.warning,
                  ),
                ),
                const SizedBox(height: 14),
                AppButton(
                  text: 'Save Serials',
                  isFullWidth: true,
                  onPressed: () {
                    if (parsed.length > req) {
                      setModalState(() => errText = 'You can only enter up to $req serial numbers.');
                      return;
                    }
                    setState(() => line.serials = parsed);
                    Navigator.pop(ctx);
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _submitReceipt() async {
    if (_po == null) return;

    final receivingLines = _lines.where((l) => l.receiveNow > 0).toList();
    if (receivingLines.isEmpty) {
      _showError('Enter received quantity for at least one item.');
      return;
    }

    for (final line in receivingLines) {
      if (line.poItem.batchTracking &&
          !((line.batchId != null && !line.isNewBatch) ||
              (line.isNewBatch && line.batchNum.trim().isNotEmpty))) {
        _showError('Select or create a batch for "${line.poItem.name}".');
        return;
      }
      if (line.poItem.serialTracking && line.serials.length != line.receiveNow.round()) {
        _showError('Enter ${line.receiveNow.round()} serial numbers for "${line.poItem.name}".');
        return;
      }
    }

    final receiptItems = receivingLines
        .map(
          (l) => l.poItem.copyWith(
            quantity: l.receiveNow,
            receivedQty: l.receiveNow,
            batchId: l.batchId,
            batchNumber: l.batchNum.trim().isEmpty ? null : l.batchNum.trim(),
            mfgDate: l.mfgDate,
            expDate: l.expDate,
            serialNumbers: l.serials,
            storageLocation: _warehouse,
          ),
        )
        .toList();

    final receiptSummary = PurchaseCalculator.calculateSummary(
      items: receiptItems,
      gstMode: GstPricingMode.exclusive,
      isGstRegistered: ref.read(purchaseSettingsProvider).isGstRegistered,
      paidAmount: double.tryParse(_paidAmountCtrl.text.trim()) ?? 0.0,
      includeChargesInGrandTotal: true,
    );

    setState(() => _submitting = true);
    try {
      final receiptLog = GrnReceiptLogModel(
        id: '',
        grnNumber: '',
        poId: _po!.id,
        receiptDate: _receiptDate,
        warehouse: _warehouse,
        receivedBy: _receivedByCtrl.text.trim().isEmpty ? 'Store Admin' : _receivedByCtrl.text.trim(),
        invoiceNo: _invoiceCtrl.text.trim().isEmpty ? null : _invoiceCtrl.text.trim(),
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        items: receiptItems,
        subtotal: receiptSummary.subtotal,
        gstAmount: receiptSummary.totalGst,
        grandTotal: receiptSummary.grandTotal,
        paymentMethod: _paymentMethod,
        paidAmount: double.tryParse(_paidAmountCtrl.text.trim()) ?? 0.0,
      );

      final updatedPo = await ref.read(purchaseRepositoryProvider).receiveGoodsReceipt(
            poId: _po!.id,
            receipt: receiptLog,
            manualStatusOverride: _manualStatusOverride,
          );

      invalidatePurchaseAndSupplierProviders(
        ref,
        supplierId: updatedPo.supplierId,
        purchaseId: updatedPo.id,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Goods receipt recorded (${updatedPo.status.label})')),
        );
        context.pop(updatedPo);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        _showError(e.toString().replaceFirst('Bad state: ', '').replaceFirst('Invalid argument(s): ', ''));
      }
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppColors.error),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final receivingNowMap = {for (final l in _lines) l.poItem.id: l.receiveNow};
    final liveStatus = _po != null
        ? (_manualStatusOverride ??
            PurchaseCalculator.derivePoStatus(_po!.items, receivingNowByItemId: receivingNowMap))
        : PurchaseStatus.pending;

    final double receiptSubtotal = _lines.fold(0.0, (s, l) => s + l.receiveNow * l.poItem.buyPrice);
    final double receiptGst = _lines.fold(
      0.0,
      (s, l) => s + (l.receiveNow * l.poItem.buyPrice * (l.poItem.gstRate / 100.0)),
    );
    final double receiptGrandTotal = (receiptSubtotal + receiptGst).roundToDouble();
    final double paid = double.tryParse(_paidAmountCtrl.text.trim()) ?? 0.0;
    final double receiptOutstanding = math.max(0.0, receiptGrandTotal - paid);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(_po != null ? 'Receive Goods · ${_po!.poReference ?? _po!.uiId}' : 'Receive Goods (GRN)')),
      bottomNavigationBar: _po == null
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: AppButton(
                  text: 'Record Receipt (${_inr.format(receiptGrandTotal)})',
                  isFullWidth: true,
                  isLoading: _submitting,
                  onPressed: _submitReceipt,
                ),
              ),
            ),
      body: _po == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: AppButton(
                  text: 'Select Open Purchase Order',
                  onPressed: _pickPoSheet,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(_po!.supplierName, style: AppTypography.h4)),
                          AppBadge(
                            label: liveStatus.label,
                            type: liveStatus == PurchaseStatus.completed
                                ? AppBadgeType.success
                                : (liveStatus == PurchaseStatus.partial ? AppBadgeType.info : AppBadgeType.warning),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: AppTextField(
                              label: 'Supplier Invoice No',
                              hint: 'INV-2026-...',
                              controller: _invoiceCtrl,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: InkWell(
                              onTap: () async {
                                final d = await showDatePicker(
                                  context: context,
                                  initialDate: _receiptDate,
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2035),
                                );
                                if (d != null) setState(() => _receiptDate = d);
                              },
                              child: InputDecorator(
                                decoration: const InputDecoration(labelText: 'Receipt Date *'),
                                child: Text(DateFormat('dd MMM yy').format(_receiptDate)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: AppTextField(
                              label: 'Received By',
                              hint: 'Store Admin',
                              controller: _receivedByCtrl,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: DropdownButtonFormField<PurchaseStatus?>(
                              initialValue: _manualStatusOverride,
                              decoration: const InputDecoration(
                                labelText: 'Status Override',
                                isDense: true,
                              ),
                              items: const [
                                DropdownMenuItem<PurchaseStatus?>(
                                  value: null,
                                  child: Text('Auto-detect'),
                                ),
                                DropdownMenuItem<PurchaseStatus?>(
                                  value: PurchaseStatus.pending,
                                  child: Text('Pending'),
                                ),
                                DropdownMenuItem<PurchaseStatus?>(
                                  value: PurchaseStatus.partial,
                                  child: Text('Partial'),
                                ),
                                DropdownMenuItem<PurchaseStatus?>(
                                  value: PurchaseStatus.completed,
                                  child: Text('Completed'),
                                ),
                              ],
                              onChanged: (v) => setState(() => _manualStatusOverride = v),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text('Warehouse *', style: AppTypography.label),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        children: _warehouses.map((w) {
                          return ChoiceChip(
                            label: Text(w),
                            selected: _warehouse == w,
                            selectedColor: AppColors.primaryLighter,
                            onSelected: (_) => setState(() => _warehouse = w),
                          );
                        }).toList(),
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
                          Expanded(child: Text('Items to Receive', style: AppTypography.h4)),
                          TextButton(
                            onPressed: _receiveAll,
                            child: const Text('Receive All'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ..._lines.map((line) {
                        final item = line.poItem;
                        final rem = line.remaining;
                        final needsBatch = item.batchTracking &&
                            line.receiveNow > 0 &&
                            !((line.batchId != null && !line.isNewBatch) ||
                                (line.isNewBatch && line.batchNum.trim().isNotEmpty));
                        final needsSerials = item.serialTracking &&
                            line.receiveNow > 0 &&
                            line.serials.length != line.receiveNow.round();

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: (needsBatch || needsSerials)
                                ? AppColors.errorBg.withValues(alpha: 0.35)
                                : AppColors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(AppRadii.md),
                            border: Border.all(
                              color: (needsBatch || needsSerials) ? AppColors.error : AppColors.border,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(item.name, style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600)),
                                        if (item.variantName != null) Text(item.variantName!, style: AppTypography.caption),
                                        Text(
                                          'Ordered: ${item.quantity.toStringAsFixed(0)} · Prev: ${item.receivedQty.toStringAsFixed(0)} · Left: ${rem.toStringAsFixed(0)}',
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
                                        onPressed: line.receiveNow <= 0
                                            ? null
                                            : () => setState(() {
                                                  line.receiveNow = math.max(0.0, line.receiveNow - 1);
                                                  if (line.serials.length > line.receiveNow.round()) {
                                                    line.serials = line.serials.sublist(0, line.receiveNow.round());
                                                  }
                                                }),
                                      ),
                                      SizedBox(
                                        width: 28,
                                        child: Text(line.receiveNow.toStringAsFixed(0), textAlign: TextAlign.center, style: AppTypography.monoBold),
                                      ),
                                      IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                                        icon: const Icon(Icons.add_circle_outline, size: 20, color: AppColors.primary),
                                        onPressed: line.receiveNow >= rem
                                            ? null
                                            : () => setState(() => line.receiveNow = math.min(rem, line.receiveNow + 1)),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              if (line.receiveNow > 0 && (item.batchTracking || item.serialTracking)) ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    if (item.batchTracking)
                                      ActionChip(
                                        label: Text(line.batchNum.isNotEmpty ? 'Batch: ${line.batchNum}' : 'Set Batch *'),
                                        onPressed: () => _openBatchModal(line),
                                      ),
                                    if (item.serialTracking)
                                      ActionChip(
                                        label: Text('${line.serials.length} / ${line.receiveNow.round()} Serials *'),
                                        onPressed: () => _openBulkSerialModal(line),
                                      ),
                                  ],
                                ),
                              ],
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
                      Text('Receipt Payment & Notes', style: AppTypography.h4),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(child: Text('Receipt Subtotal', style: AppTypography.bodySmall)),
                          Text(_inr.format(receiptSubtotal), style: AppTypography.monoBold),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(child: Text('Receipt GST', style: AppTypography.bodySmall)),
                          Text(_inr.format(receiptGst), style: AppTypography.monoBold),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text('Receipt Balance Due', style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w700)),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _inr.format(receiptOutstanding),
                            style: AppTypography.monoBold.copyWith(
                              color: receiptOutstanding > 0.009 ? AppColors.error : AppColors.success,
                            ),
                          ),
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
                        label: 'Amount Paid (₹)',
                        hint: '0.00',
                        controller: _paidAmountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 10),
                      AppTextField(
                        label: 'Notes (optional)',
                        hint: 'Observations...',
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
}
