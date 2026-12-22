import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../settings/data/providers/settings_providers.dart';
import '../../data/models/payment_split_model.dart';
import '../../data/providers/pos_controller.dart';
import '../../data/services/document_field_resolver.dart';
import 'attach_customer_sheet.dart';
import 'bill_discount_dialog.dart';

class PosPaymentTab extends ConsumerWidget {
  final VoidCallback onBackToCart;
  final VoidCallback onOrderConfirmed;

  const PosPaymentTab({
    super.key,
    required this.onBackToCart,
    required this.onOrderConfirmed,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final posState = ref.watch(posControllerProvider);
    final posNotifier = ref.read(posControllerProvider.notifier);
    final totals = posState.billTotals;
    final customer = posState.customer;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Customer Card
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'CUSTOMER',
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                    if (!customer.isWalkIn)
                      InkWell(
                        onTap: () => posNotifier.detachCustomer(),
                        child: Text(
                          'Detach',
                          style: AppTypography.caption.copyWith(
                            color: AppColors.error,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: customer.isWalkIn
                          ? AppColors.border
                          : AppColors.primary.withValues(alpha: 0.1),
                      child: Icon(
                        customer.isWalkIn ? Icons.person_outline : Icons.person,
                        color: customer.isWalkIn
                            ? AppColors.textSecondary
                            : AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            customer.name,
                            style: AppTypography.bodyMedium.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            customer.isWalkIn
                                ? 'No credit account attached'
                                : '${customer.phone} · Outstanding: ₹${customer.outstanding.toStringAsFixed(0)}',
                            style: AppTypography.caption.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppButton(
                      text: customer.isWalkIn ? 'Attach' : 'Change',
                      variant: AppButtonVariant.outline,
                      onPressed: () {
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: Colors.transparent,
                          builder: (_) => const AttachCustomerSheet(),
                        );
                      },
                    ),
                  ],
                ),
                if (!customer.isWalkIn) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Credit Limit: ₹${customer.creditLimit.toStringAsFixed(0)}',
                          style: AppTypography.caption,
                        ),
                        Text(
                          'Available: ₹${customer.availableCredit.toStringAsFixed(0)}',
                          style: AppTypography.caption.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.success,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Financial Summary Card
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'BILLING SUMMARY',
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        showDialog(
                          context: context,
                          builder: (_) => BillDiscountDialog(
                            currentSubtotal: totals.subtotal,
                            initialMode: posState.billDiscount.mode,
                            initialValue: posState.billDiscount.value,
                            onApply: posNotifier.setBillDiscount,
                          ),
                        );
                      },
                      child: Row(
                        children: [
                          const Icon(
                            Icons.percent,
                            size: 14,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            posState.billDiscount.value > 0
                                ? 'Edit Bill Discount'
                                : 'Add Bill Discount',
                            style: AppTypography.caption.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _summaryRow(
                  'Base Subtotal (${posState.items.length} items)',
                  '₹${totals.baseSubtotal.toStringAsFixed(2)}',
                ),
                if (totals.productDiscountTotal > 0)
                  _summaryRow(
                    'Product Discounts',
                    '−₹${totals.productDiscountTotal.toStringAsFixed(2)}',
                    isDiscount: true,
                  ),
                if (totals.lineDiscountTotal > 0)
                  _summaryRow(
                    'Line Discounts',
                    '−₹${totals.lineDiscountTotal.toStringAsFixed(2)}',
                    isDiscount: true,
                  ),
                if (totals.billDiscountTotal > 0)
                  _summaryRow(
                    'Bill Discount',
                    '−₹${totals.billDiscountTotal.toStringAsFixed(2)}',
                    isDiscount: true,
                  ),
                _summaryRow(
                  'Taxable Value',
                  '₹${totals.totalTaxable.toStringAsFixed(2)}',
                ),
                _summaryRow(
                  'Estimated GST',
                  '₹${totals.totalGst.toStringAsFixed(2)}',
                ),
                if (totals.roundOff != 0)
                  _summaryRow(
                    'Round Off',
                    '${totals.roundOff >= 0 ? "+" : ""}₹${totals.roundOff.toStringAsFixed(2)}',
                  ),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Grand Total', style: AppTypography.h3),
                    Text(
                      '₹${totals.payable.toStringAsFixed(2)}',
                      style: AppTypography.monoBold.copyWith(
                        fontSize: 20,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                if (totals.totalSavings > 0) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      vertical: 6,
                      horizontal: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Customer Savings: ₹${totals.totalSavings.toStringAsFixed(2)}',
                      textAlign: TextAlign.center,
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.success,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Payment Tender Options
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PAYMENT METHOD',
                  style: AppTypography.caption.copyWith(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 12),

                // Quick full tender toggle chips
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _quickModePill(
                      ref,
                      PaymentMode.cash,
                      'Cash',
                      Icons.payments_outlined,
                    ),
                    _quickModePill(ref, PaymentMode.upi, 'UPI', Icons.qr_code),
                    _quickModePill(
                      ref,
                      PaymentMode.bank,
                      'Bank',
                      Icons.account_balance_outlined,
                    ),
                    _quickModePill(
                      ref,
                      PaymentMode.card,
                      'Card',
                      Icons.credit_card,
                    ),
                    _quickModePill(
                      ref,
                      PaymentMode.credit,
                      'Credit',
                      Icons.account_balance_wallet_outlined,
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Split Tender Rows
                Text(
                  'Tender Breakdown:',
                  style: AppTypography.caption.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                ...List.generate(posState.payments.length, (idx) {
                  final pay = posState.payments[idx];
                  final availableModes = [
                    PaymentMode.cash,
                    PaymentMode.upi,
                    PaymentMode.card,
                    PaymentMode.bank,
                    if (!customer.isWalkIn) PaymentMode.credit,
                  ];
                  final effectiveModes = availableModes.contains(pay.mode)
                      ? availableModes
                      : [...availableModes, pay.mode];
                  return _SplitPaymentRow(
                    key: ValueKey('split-row-$idx'),
                    mode: pay.mode,
                    amount: pay.amount,
                    availableModes: effectiveModes,
                    canRemove: posState.payments.length > 1,
                    onModeChanged: (newMode) =>
                        posNotifier.updatePaymentMode(idx, newMode),
                    onAmountChanged: (amt) =>
                        posNotifier.updatePaymentAmount(idx, amt),
                    onRemove: () => posNotifier.removePaymentSplit(idx),
                  );
                }),

                // Add split tender button (selects first unused mode automatically)
                if (posState.nextAvailableSplitMode != null &&
                    (posState.payments.length < 4 &&
                        (posState.balanceDue > 0 ||
                            posState.payments.length == 1)))
                  TextButton.icon(
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(
                      posState.balanceDue > 0
                          ? 'Add Split Payment (Remaining: ₹${posState.balanceDue.toStringAsFixed(2)})'
                          : 'Add Split Payment (${posState.nextAvailableSplitMode!.displayName})',
                    ),
                    onPressed: () => posNotifier.addSplitPayment(),
                  ),

                const Divider(height: 20),

                // Live Validation Banner
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Total Tendered:', style: AppTypography.caption),
                    Text(
                      '₹${posState.totalTendered.toStringAsFixed(2)}',
                      style: AppTypography.monoBold,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Balance Due:', style: AppTypography.caption),
                    Text(
                      '₹${posState.balanceDue.toStringAsFixed(2)}',
                      style: AppTypography.monoBold.copyWith(
                        color: posState.isPaidInFull
                            ? AppColors.success
                            : AppColors.error,
                      ),
                    ),
                  ],
                ),

                if (!posState.isPaidInFull && posState.items.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Split total (₹${posState.totalTendered.toStringAsFixed(2)}) must equal Grand Total (₹${totals.payable.toStringAsFixed(2)}).',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],

                if (!posState.isCreditTenderValid) ...[
                  const SizedBox(height: 6),
                  Text(
                    customer.isWalkIn
                        ? 'On Credit is unavailable for Walk-in Customers.'
                        : 'Credit tender exceeds available credit limit (₹${customer.availableCredit.toStringAsFixed(2)}).',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],

              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // Primary Actions
          Row(
            children: [
              Expanded(
                child: AppButton(
                  text: 'Generate Invoice',
                  variant: AppButtonVariant.outline,
                  isLoading: posState.isLoading,
                  onPressed: posState.isLoading
                      ? null
                      : () async {
                          final invFields =
                              ref
                                  .read(invoiceTemplateProvider)
                                  .valueOrNull
                                  ?.fields ??
                              const [];
                          final answers = await promptDocumentCustomFields(
                            context,
                            fields: invFields,
                            title: 'Invoice Details',
                          );
                          if (answers == null) return;
                          final sale = await posNotifier.checkoutInvoice(
                            documentCustomFields: answers,
                          );
                          if (sale != null) onOrderConfirmed();
                        },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: AppButton(
                  text: 'Complete Bill',
                  variant: AppButtonVariant.primary,
                  isLoading: posState.isLoading,
                  onPressed: posState.isLoading
                      ? null
                      : () async {
                          final billFields =
                              ref
                                  .read(receiptTemplateProvider)
                                  .valueOrNull
                                  ?.customFields ??
                              const [];
                          final answers = await promptDocumentCustomFields(
                            context,
                            fields: billFields,
                            title: 'Bill / Receipt Details',
                          );
                          if (answers == null) return;
                          final sale = await posNotifier.checkoutBill(
                            documentCustomFields: answers,
                          );
                          if (sale != null) onOrderConfirmed();
                        },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }

  Widget _quickModePill(
    WidgetRef ref,
    PaymentMode mode,
    String label,
    IconData icon,
  ) {
    final posState = ref.watch(posControllerProvider);
    final isSelected =
        posState.payments.length == 1 && posState.payments.first.mode == mode;

    return SizedBox(
      width: 68,
      child: InkWell(
        onTap: () =>
            ref.read(posControllerProvider.notifier).setSinglePaymentMode(mode),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.primary.withValues(alpha: 0.1)
                : AppColors.background,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? AppColors.primary : AppColors.border,
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? AppColors.primary : AppColors.textSecondary,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: AppTypography.caption.copyWith(
                  fontWeight: FontWeight.bold,
                  fontSize: 10,
                  color: isSelected
                      ? AppColors.primary
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryRow(String label, String value, {bool isDiscount = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: AppTypography.bodySmall),
          Text(
            value,
            style: AppTypography.monoMedium.copyWith(
              color: isDiscount ? AppColors.success : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SplitPaymentRow extends StatefulWidget {
  final PaymentMode mode;
  final double amount;
  final List<PaymentMode> availableModes;
  final bool canRemove;
  final ValueChanged<PaymentMode> onModeChanged;
  final ValueChanged<double> onAmountChanged;
  final VoidCallback onRemove;

  const _SplitPaymentRow({
    super.key,
    required this.mode,
    required this.amount,
    required this.availableModes,
    required this.canRemove,
    required this.onModeChanged,
    required this.onAmountChanged,
    required this.onRemove,
  });

  @override
  State<_SplitPaymentRow> createState() => _SplitPaymentRowState();
}

class _SplitPaymentRowState extends State<_SplitPaymentRow> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.amount > 0 ? widget.amount.toStringAsFixed(2) : '',
    );
    _focusNode = FocusNode();
  }

  @override
  void didUpdateWidget(covariant _SplitPaymentRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus) {
      final parsed = double.tryParse(_controller.text.trim()) ?? -1.0;
      if ((parsed - widget.amount).abs() > 0.005) {
        _controller.text =
            widget.amount > 0 ? widget.amount.toStringAsFixed(2) : '';
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          DropdownButtonHideUnderline(
            child: DropdownButton<PaymentMode>(
              value: widget.mode,
              isDense: true,
              style: AppTypography.bodySmall.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
              items: widget.availableModes.map((m) {
                return DropdownMenuItem(value: m, child: Text(m.displayName));
              }).toList(),
              onChanged: (m) {
                if (m != null) widget.onModeChanged(m);
              },
            ),
          ),
          const Spacer(),
          SizedBox(
            width: 105,
            child: TextFormField(
              controller: _controller,
              focusNode: _focusNode,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textAlign: TextAlign.right,
              style: AppTypography.monoBold.copyWith(fontSize: 13),
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 6,
                ),
                prefixText: '₹',
                border: OutlineInputBorder(),
              ),
              onChanged: (val) {
                final amt = double.tryParse(val.trim()) ?? 0.0;
                widget.onAmountChanged(amt);
              },
            ),
          ),
          if (widget.canRemove) ...[
            const SizedBox(width: 6),
            IconButton(
              icon: const Icon(
                Icons.close,
                size: 16,
                color: AppColors.textMuted,
              ),
              onPressed: widget.onRemove,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ],
        ],
      ),
    );
  }
}
