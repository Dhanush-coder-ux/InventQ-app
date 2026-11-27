import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../billing/data/providers/customer_controller.dart';
import '../../data/models/customer_ledger_model.dart';
import '../../data/models/customer_model.dart';
import '../../data/providers/customer_providers.dart';
import '../../data/repositories/customer_repository.dart';
import '../../data/utils/customer_outstanding_calculator.dart';

class _CollectibleOrder {
  final String orderId;
  final String invoiceNo;
  final DateTime date;
  final double totalAmount;
  final double computedOutstanding;

  const _CollectibleOrder({
    required this.orderId,
    required this.invoiceNo,
    required this.date,
    required this.totalAmount,
    required this.computedOutstanding,
  });
}

class CollectPaymentSheet extends ConsumerStatefulWidget {
  final CustomerModel customer;

  const CollectPaymentSheet({super.key, required this.customer});

  @override
  ConsumerState<CollectPaymentSheet> createState() => _CollectPaymentSheetState();
}

class _CollectPaymentSheetState extends ConsumerState<CollectPaymentSheet> {
  final _searchController = TextEditingController();
  final _amountController = TextEditingController();
  final _notesController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  _CollectibleOrder? _selectedOrder;
  String _paymentMethod = 'CASH';
  bool _submitting = false;
  String? _errorText;

  static const _methods = ['CASH', 'UPI', 'CARD', 'BANK'];

  @override
  void dispose() {
    _searchController.dispose();
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  List<_CollectibleOrder> _buildCollectibleOrders(
    List<dynamic> orders,
    List<CustomerLedgerEntry> history,
  ) {
    final result = <_CollectibleOrder>[];
    final seenInvoices = <String>{};

    for (final o in orders) {
      final due = CustomerOutstandingCalculator.computeOrderOutstanding(
        order: o,
        clearingHistory: history,
        customerMaxOutstanding: widget.customer.outstanding,
      );
      if (due > 0.005) {
        seenInvoices.add(o.uiId.toUpperCase());
        result.add(_CollectibleOrder(
          orderId: o.id,
          invoiceNo: o.uiId,
          date: o.date,
          totalAmount: o.calculationInfos.payable,
          computedOutstanding: due,
        ));
      }
    }

    // Also include open credit invoices from ledger history not present in orders list
    final ledgerRows = CustomerOutstandingCalculator.computeLedgerRows(
      customerOrders: const [],
      clearingHistory: history,
    );
    final latestByInv = <String, ({CustomerLedgerEntry entry, double due})>{};
    for (final h in history) {
      final inv = (h.invoiceNo ?? '').trim().toUpperCase();
      if (inv.isEmpty || seenInvoices.contains(inv)) continue;
      final row = ledgerRows[h.id];
      final due = row?.invoiceOutstanding ?? h.outstandingAfter;
      if (!latestByInv.containsKey(inv)) {
        latestByInv[inv] = (entry: h, due: due);
      }
    }

    for (final item in latestByInv.values) {
      final capped = min(item.due, widget.customer.outstanding);
      if (capped > 0.005) {
        result.add(_CollectibleOrder(
          orderId: item.entry.entityId ?? item.entry.id,
          invoiceNo: item.entry.invoiceNo ?? 'GENERAL',
          date: item.entry.createdAt,
          totalAmount: item.entry.totalAmount ?? capped,
          computedOutstanding: CustomerOutstandingCalculator.round2(capped),
        ));
      }
    }

    // Fallback: if customer has outstanding balance but no itemized order matched
    if (result.isEmpty && widget.customer.hasOutstanding) {
      result.add(_CollectibleOrder(
        orderId: 'general-${widget.customer.id}',
        invoiceNo: 'ACCOUNT-DUE',
        date: DateTime.now(),
        totalAmount: widget.customer.outstanding,
        computedOutstanding: CustomerOutstandingCalculator.round2(widget.customer.outstanding),
      ));
    }

    final q = _searchController.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      return result
          .where((o) =>
              o.invoiceNo.toLowerCase().contains(q) ||
              o.orderId.toLowerCase().contains(q))
          .toList();
    }
    return result;
  }

  double get _maxAllowed {
    if (_selectedOrder == null) return widget.customer.outstanding;
    return CustomerOutstandingCalculator.round2(
      max(0.0, min(_selectedOrder!.computedOutstanding, widget.customer.outstanding)),
    );
  }

  Future<void> _submitPayment() async {
    if (_selectedOrder == null) return;
    setState(() => _errorText = null);

    if (!_formKey.currentState!.validate()) return;

    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) {
      setState(() => _errorText = 'Please enter a valid payment amount');
      return;
    }
    if (amount > _maxAllowed) {
      setState(() {
        _errorText =
            'Payment amount cannot exceed ₹${_maxAllowed.toStringAsFixed(2)}';
      });
      return;
    }

    setState(() => _submitting = true);
    try {
      await ref.read(customerRepositoryProvider).recordPayment(
            PaymentCollectionRequest(
              customerId: widget.customer.id,
              orderId: _selectedOrder!.orderId,
              invoiceNo: _selectedOrder!.invoiceNo,
              amount: amount,
              paymentMethod: _paymentMethod,
              notes: _notesController.text.trim(),
              orderOutstanding: _selectedOrder!.computedOutstanding,
            ),
          );

      // Refresh all customer & POS search providers
      ref.invalidate(customerDetailProvider(widget.customer.id));
      ref.invalidate(customerLedgerProvider(widget.customer.id));
      ref.invalidate(customersListProvider);
      ref.invalidate(customerDirectoryStatsProvider);
      ref.invalidate(customerSearchResultsProvider);

      if (mounted) {
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Collected ₹${amount.toStringAsFixed(2)} via $_paymentMethod',
            ),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorText = e.toString().replaceFirst('Invalid argument(s): ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ordersAsync = ref.watch(customerOrdersProvider(widget.customer.id));
    final ledgerAsync = ref.watch(customerLedgerProvider(widget.customer.id));
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom;
    final maxH = (media.size.height - bottomInset) * 0.85;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        bottom: bottomInset == 0,
        child: Container(
          constraints: BoxConstraints(
            maxHeight: maxH > 260 ? maxH : media.size.height * 0.85,
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _selectedOrder == null ? 'Select Order to Clear' : 'Record Payment',
                          style: AppTypography.h3,
                        ),
                        Text(
                          '${widget.customer.name} · Total Due: ₹${widget.customer.outstanding.toStringAsFixed(2)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption.copyWith(color: AppColors.error),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20, color: AppColors.textSecondary),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
          const SizedBox(height: AppSpacing.md),
          if (_selectedOrder == null) ...[
            AppTextField(
              controller: _searchController,
              hint: 'Search invoice or order ID...',
              prefixIcon: const Icon(Icons.search, size: 20, color: AppColors.textMuted),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: AppSpacing.md),
            Expanded(
              child: ordersAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(child: Text('Failed to load orders: $err')),
                data: (orders) => ledgerAsync.when(
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (err, _) => Center(child: Text('Failed to load ledger: $err')),
                  data: (history) {
                    final list = _buildCollectibleOrders(orders, history);
                    if (list.isEmpty) {
                      return Center(
                        child: Text(
                          'No pending dues found for this customer.',
                          style: AppTypography.bodyMedium.copyWith(color: AppColors.textMuted),
                        ),
                      );
                    }
                    return ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (context, idx) {
                        final item = list[idx];
                        return InkWell(
                          onTap: () {
                            setState(() {
                              _selectedOrder = item;
                              _amountController.text =
                                  item.computedOutstanding.toStringAsFixed(2);
                              _errorText = null;
                            });
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.background,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.invoiceNo,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.monoBold.copyWith(
                                          color: AppColors.primary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Bill Total: ₹${item.totalAmount.toStringAsFixed(2)}',
                                        style: AppTypography.caption,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '₹${item.computedOutstanding.toStringAsFixed(2)}',
                                      style: AppTypography.monoBold.copyWith(
                                        color: AppColors.error,
                                      ),
                                    ),
                                    Text('Due', style: AppTypography.caption),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ] else ...[
            Expanded(
              child: SingleChildScrollView(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLighter,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Selected Invoice', style: AppTypography.caption),
                                  Text(
                                    _selectedOrder!.invoiceNo,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.h4,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text('Max Payable', style: AppTypography.caption),
                                Text(
                                  '₹${_maxAllowed.toStringAsFixed(2)}',
                                  style: AppTypography.monoBold.copyWith(color: AppColors.error),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppTextField(
                        controller: _amountController,
                        label: 'Payment Amount (₹) *',
                        hint: '0.00',
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        validator: (v) {
                          final parsed = double.tryParse(v?.trim() ?? '');
                          if (parsed == null || parsed <= 0) {
                            return 'Enter a valid amount greater than 0';
                          }
                          if (parsed > _maxAllowed) {
                            return 'Cannot exceed ₹${_maxAllowed.toStringAsFixed(2)}';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: 8,
                        children: [
                          ActionChip(
                            label: Text('Full Due (₹${_maxAllowed.toStringAsFixed(0)})'),
                            onPressed: () {
                              _amountController.text = _maxAllowed.toStringAsFixed(2);
                            },
                          ),
                          if (_maxAllowed >= 1000)
                            ActionChip(
                              label: const Text('50%'),
                              onPressed: () {
                                _amountController.text =
                                    (_maxAllowed / 2).toStringAsFixed(2);
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Payment Method',
                        style: AppTypography.label.copyWith(color: AppColors.textPrimary),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: 8,
                        children: _methods.map((m) {
                          final selected = _paymentMethod == m;
                          return ChoiceChip(
                            label: Text(m),
                            selected: selected,
                            onSelected: (_) => setState(() => _paymentMethod = m),
                            selectedColor: AppColors.primaryLighter,
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppTextField(
                        controller: _notesController,
                        label: 'Notes (Optional)',
                        hint: 'Reference number or remarks',
                        maxLines: 2,
                      ),
                      if (_errorText != null) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          _errorText!,
                          style: AppTypography.bodySmall.copyWith(color: AppColors.error),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      Row(
                        children: [
                          Expanded(
                            child: AppButton(
                              text: 'Change Order',
                              variant: AppButtonVariant.outline,
                              onPressed: _submitting
                                  ? null
                                  : () => setState(() {
                                        _selectedOrder = null;
                                        _errorText = null;
                                      }),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: AppButton(
                              text: _submitting ? 'Saving...' : 'Confirm Payment',
                              variant: AppButtonVariant.primary,
                              onPressed: _submitting ? null : _submitPayment,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
          ),
        ),
      ),
    );
  }
}
