import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../purchases/data/models/purchase_model.dart';
import '../../../purchases/data/providers/purchase_providers.dart';
import '../../../purchases/data/providers/purchase_sync_helper.dart';
import '../../../purchases/data/repositories/purchase_repository.dart';
import '../../data/repositories/supplier_repository.dart';

class SupplierRecordPaymentSheet extends ConsumerStatefulWidget {
  final String supplierId;
  final String supplierName;
  final String? initialPurchaseId;

  const SupplierRecordPaymentSheet({
    super.key,
    required this.supplierId,
    required this.supplierName,
    this.initialPurchaseId,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String supplierId,
    required String supplierName,
    String? initialPurchaseId,
  }) {
    return AppBottomSheet.show<bool>(
      context: context,
      title: 'Record Supplier Payment',
      child: SupplierRecordPaymentSheet(
        supplierId: supplierId,
        supplierName: supplierName,
        initialPurchaseId: initialPurchaseId,
      ),
    );
  }

  @override
  ConsumerState<SupplierRecordPaymentSheet> createState() =>
      _SupplierRecordPaymentSheetState();
}

class _SupplierRecordPaymentSheetState
    extends ConsumerState<SupplierRecordPaymentSheet> {
  final _amountCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String? _selectedPurchaseId;
  PurchasePaymentMethod _method = PurchasePaymentMethod.cash;
  bool _submitting = false;
  String? _errorText;

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹');

  @override
  void initState() {
    super.initState();
    _selectedPurchaseId = widget.initialPurchaseId;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _refCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(PurchaseModel selected) async {
    final raw = double.tryParse(_amountCtrl.text.trim()) ?? 0.0;
    final due = selected.effectiveOutstanding;

    if (raw <= 0) {
      setState(() => _errorText = 'Enter a valid payment amount greater than ₹0.');
      return;
    }
    if (raw > due + 0.01) {
      setState(() => _errorText = 'Amount cannot exceed invoice balance (${_inr.format(due)}).');
      return;
    }

    setState(() {
      _errorText = null;
      _submitting = true;
    });

    try {
      final invLabel = selected.invoiceNo.isNotEmpty
          ? selected.invoiceNo
          : (selected.uiId.isNotEmpty ? selected.uiId : selected.id);
      final notesText = _notesCtrl.text.trim().isNotEmpty
          ? _notesCtrl.text.trim()
          : 'Payment for purchase $invLabel';
      final supplierRepo = ref.read(supplierRepositoryProvider);

      if (supplierRepo is! MockSupplierRepository) {
        await supplierRepo.updateOutstanding(
          supplierId: widget.supplierId,
          mode: 'DECREMENT',
          amount: raw,
          notes: notesText,
          entityName: 'PURCHASE',
          entityId: selected.id,
          invoiceNo: invLabel,
          paymentMethod: _method.apiValue,
          clearedAmount: raw,
          outstandingAmount: math.max(0.0, due - raw),
        );
        try {
          await ref.read(purchaseRepositoryProvider).recordPayment(
                supplierId: widget.supplierId,
                purchaseId: selected.id,
                amount: raw,
                method: _method,
                referenceNo:
                    _refCtrl.text.trim().isEmpty ? null : _refCtrl.text.trim(),
                notes: notesText,
              );
        } catch (_) {
          // Matches React non-fatal purchase payment secondary call.
        }
      } else {
        await ref.read(purchaseRepositoryProvider).recordPayment(
              supplierId: widget.supplierId,
              purchaseId: selected.id,
              amount: raw,
              method: _method,
              referenceNo:
                  _refCtrl.text.trim().isEmpty ? null : _refCtrl.text.trim(),
              notes: notesText,
            );
      }
      invalidatePurchaseAndSupplierProviders(
        ref,
        supplierId: widget.supplierId,
        purchaseId: selected.id,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Recorded ${_inr.format(raw)} payment to ${widget.supplierName}')),
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorText = e.toString().replaceFirst('Bad state: ', '').replaceFirst('Invalid argument(s): ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncPurchases = ref.watch(purchasesBySupplierProvider(widget.supplierId));

    return asyncPurchases.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text('Error loading supplier invoices: $err'),
      ),
      data: (list) {
        final unpaid = list.where((p) => p.effectiveOutstanding > 0.009).toList();
        if (unpaid.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.check_circle_outline_rounded, size: 42, color: AppColors.success),
                const SizedBox(height: 10),
                Text('All invoices cleared!', style: AppTypography.h4),
                const SizedBox(height: 4),
                Text(
                  'No unpaid or partially paid purchases remain for ${widget.supplierName}.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodySmall,
                ),
                const SizedBox(height: 16),
              ],
            ),
          );
        }

        final selected = unpaid.firstWhere(
          (p) => p.id == _selectedPurchaseId,
          orElse: () => unpaid.first,
        );
        if (_selectedPurchaseId != selected.id) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              setState(() {
                _selectedPurchaseId = selected.id;
                if (_amountCtrl.text.isEmpty) {
                  _amountCtrl.text = selected.effectiveOutstanding.toStringAsFixed(2);
                }
              });
            }
          });
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('1. Select Outstanding Purchase', style: AppTypography.label),
              const SizedBox(height: 8),
              ...unpaid.map((po) {
                final isSelected = po.id == selected.id;
                final refLabel = po.invoiceNo.isNotEmpty ? '${po.uiId} · ${po.invoiceNo}' : po.uiId;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    onTap: () {
                      setState(() {
                        _selectedPurchaseId = po.id;
                        _amountCtrl.text = po.effectiveOutstanding.toStringAsFixed(2);
                        _errorText = null;
                      });
                    },
                    padding: const EdgeInsets.all(12),
                    child: Container(
                      decoration: isSelected
                          ? BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.primary, width: 1.5),
                              color: AppColors.primaryLighter.withValues(alpha: 0.4),
                            )
                          : null,
                      padding: isSelected ? const EdgeInsets.all(8) : EdgeInsets.zero,
                      child: Row(
                        children: [
                          Icon(
                            isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                            size: 18,
                            color: isSelected ? AppColors.primary : AppColors.textMuted,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(refLabel, style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600)),
                                Text(
                                  '${DateFormat('dd MMM yyyy').format(po.purchaseDate)} · Paid ${_inr.format(po.paidAmount)} of ${_inr.format(po.effectiveNetTotal)}',
                                  style: AppTypography.caption,
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                _inr.format(po.effectiveOutstanding),
                                style: AppTypography.monoBold.copyWith(color: AppColors.error),
                              ),
                              const AppBadge(label: 'Due', type: AppBadgeType.warning, showDot: false),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(height: AppSpacing.md),
              Text('2. Payment Method & Amount', style: AppTypography.label),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  PurchasePaymentMethod.cash,
                  PurchasePaymentMethod.upi,
                  PurchasePaymentMethod.card,
                  PurchasePaymentMethod.bank,
                ].map((m) {
                  final active = _method == m;
                  return ChoiceChip(
                    label: Text(m.label),
                    selected: active,
                    selectedColor: AppColors.primaryLighter,
                    labelStyle: AppTypography.buttonSmall.copyWith(
                      color: active ? AppColors.primary : AppColors.textSecondary,
                    ),
                    onSelected: (_) => setState(() => _method = m),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: AppTextField(
                      label: 'Amount to Pay (Max ${_inr.format(selected.effectiveOutstanding)})',
                      hint: '0.00',
                      controller: _amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      errorText: _errorText,
                      onChanged: (_) {
                        if (_errorText != null) setState(() => _errorText = null);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: EdgeInsets.only(bottom: _errorText != null ? 22 : 0),
                    child: TextButton(
                      onPressed: () {
                        setState(() {
                          _amountCtrl.text = selected.effectiveOutstanding.toStringAsFixed(2);
                          _errorText = null;
                        });
                      },
                      child: const Text('Pay Full'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              AppTextField(
                label: 'Reference / Txn No. (optional)',
                hint: 'NEFT / UTR / Cheque #',
                controller: _refCtrl,
              ),
              const SizedBox(height: 10),
              AppTextField(
                label: 'Notes (optional)',
                hint: 'Payment remarks',
                controller: _notesCtrl,
                maxLines: 2,
              ),
              const SizedBox(height: 16),
              AppButton(
                text: 'Confirm Payment',
                isFullWidth: true,
                isLoading: _submitting,
                onPressed: () => _submit(selected),
              ),
            ],
          ),
        );
      },
    );
  }
}
