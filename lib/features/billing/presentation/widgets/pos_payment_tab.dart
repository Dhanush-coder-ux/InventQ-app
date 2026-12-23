import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../settings/data/models/settings_model.dart';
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
    // Eagerly keep receipt/invoice templates warm so checkout reflects saved settings immediately
    final invTpl = ref.watch(invoiceTemplateProvider).valueOrNull;
    final billTpl = ref.watch(receiptTemplateProvider).valueOrNull;
    final invAskCount = invTpl == null
        ? 0
        : DocumentFieldResolver.askableFields(invTpl.fields).length;
    final billAskCount = billTpl == null
        ? 0
        : DocumentFieldResolver.askableFields(billTpl.customFields).length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Back to Items shortcut (mirrors React BillingHeader mobile bar)
          InkWell(
            onTap: onBackToCart,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.arrow_back_rounded,
                    size: 16,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Back to Items (${posState.items.length})',
                    style: AppTypography.bodySmall.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'STEP 2: PAY & SETTLE',
                    style: AppTypography.caption.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textSecondary,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
            ),
          ),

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
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Credit limit', style: AppTypography.caption),
                            Text(
                              '₹${customer.creditLimit.toStringAsFixed(2)}',
                              style: AppTypography.caption.copyWith(
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Already owed', style: AppTypography.caption),
                            Text(
                              '₹${customer.outstanding.toStringAsFixed(2)}',
                              style: AppTypography.caption.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Available to use',
                              style: AppTypography.caption.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '₹${customer.availableCredit.toStringAsFixed(2)}',
                              style: AppTypography.caption.copyWith(
                                fontWeight: FontWeight.bold,
                                color: AppColors.success,
                              ),
                            ),
                          ],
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
                  'Items count',
                  '${posState.items.length} items (${posState.totalUnits % 1 == 0 ? posState.totalUnits.toStringAsFixed(0) : posState.totalUnits.toStringAsFixed(2)} units)',
                ),
                _summaryRow(
                  'Base Subtotal',
                  '₹${totals.baseSubtotal.toStringAsFixed(2)}',
                ),
                if (totals.productDiscountTotal > 0)
                  _summaryRow(
                    'Discount Offer',
                    '−₹${totals.productDiscountTotal.toStringAsFixed(2)}',
                    isDiscount: true,
                  ),
                if (totals.lineDiscountTotal > 0)
                  _summaryRow(
                    'Item Discounts',
                    '−₹${totals.lineDiscountTotal.toStringAsFixed(2)}',
                    isDiscount: true,
                  ),
                if (totals.billDiscountTotal > 0) ...[
                  _summaryRow(
                    'Bill Discount Applied',
                    '−₹${totals.billDiscountTotal.toStringAsFixed(2)}',
                    isDiscount: true,
                  ),
                  if (totals.lines.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SPLIT ACROSS ITEMS (BY VALUE)',
                            style: AppTypography.caption.copyWith(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          ...totals.lines.map(
                            (ln) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 1),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${ln.name} · ${ln.gstRate % 1 == 0 ? ln.gstRate.toStringAsFixed(0) : ln.gstRate.toStringAsFixed(1)}% GST',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.caption.copyWith(
                                        fontSize: 10.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '−₹${ln.billDiscountShare.toStringAsFixed(2)}',
                                    style: AppTypography.caption.copyWith(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.success,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                _summaryRow(
                  'Taxable Value',
                  '₹${totals.totalTaxable.toStringAsFixed(2)}',
                ),
                if (totals.taxGroups.isNotEmpty)
                  ...totals.taxGroups.map(
                    (g) => Padding(
                      padding: const EdgeInsets.only(left: 8, top: 2, bottom: 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'GST ${g.rate % 1 == 0 ? g.rate.toStringAsFixed(0) : g.rate.toStringAsFixed(1)}% (CGST ${g.cgst.toStringAsFixed(2)} + SGST ${g.sgst.toStringAsFixed(2)})',
                              style: AppTypography.caption.copyWith(
                                fontSize: 10.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                          Text(
                            '+₹${g.gstAmount.toStringAsFixed(2)}',
                            style: AppTypography.caption.copyWith(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (posState.includeGst)
                  _summaryRow(
                    'Tax / GST',
                    '+₹${totals.totalGst.toStringAsFixed(2)}',
                  ),
                const SizedBox(height: 6),
                _ManualRoundOffControl(
                  roundOffType: posState.roundOffType,
                  roundOffAmount: posState.roundOffAmount,
                  maxNegative: posState.maxNegativeRoundOff,
                  onChanged: posNotifier.setRoundOff,
                ),
                if (totals.roundOff.abs() > 0.001)
                  _summaryRow(
                    'Round Off Applied',
                    '${totals.roundOff >= 0 ? "+" : "−"}₹${totals.roundOff.abs().toStringAsFixed(2)}',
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
                      style: AppTypography.monoBold.copyWith(
                        color: posState.isOverpaid
                            ? AppColors.error
                            : AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      posState.isOverpaid ? 'Exceeded By:' : 'Balance Due:',
                      style: AppTypography.caption.copyWith(
                        color: posState.isOverpaid
                            ? AppColors.error
                            : AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      posState.isOverpaid
                          ? '+₹${(posState.totalTendered - totals.payable).toStringAsFixed(2)}'
                          : '₹${posState.balanceDue.toStringAsFixed(2)}',
                      style: AppTypography.monoBold.copyWith(
                        color: posState.isPaidInFull
                            ? AppColors.success
                            : AppColors.error,
                      ),
                    ),
                  ],
                ),

                if (posState.isOverpaid && posState.items.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      'Total paid amount (₹${posState.totalTendered.toStringAsFixed(2)}) cannot exceed the bill amount (₹${totals.payable.toStringAsFixed(2)}).',
                      style: AppTypography.caption.copyWith(
                        color: AppColors.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ] else if (!posState.isPaidInFull && posState.items.isNotEmpty) ...[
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
          if (customer.isWalkIn && posState.items.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'Attach a customer above to enable Tax Invoice generation.',
                style: AppTypography.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
          if ((billAskCount > 0 || invAskCount > 0) &&
              posState.items.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                [
                  if (billAskCount > 0)
                    '$billAskCount bill field${billAskCount == 1 ? '' : 's'}',
                  if (invAskCount > 0 && !customer.isWalkIn)
                    '$invAskCount invoice field${invAskCount == 1 ? '' : 's'}',
                ].join(' · ') +
                    ' will be requested at checkout.',
                style: AppTypography.caption.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          Row(
            children: [
              Expanded(
                child: AppButton(
                  text: 'Generate Invoice',
                  variant: AppButtonVariant.outline,
                  isLoading: posState.isLoading,
                  onPressed: posState.isLoading ||
                          posState.items.isEmpty ||
                          customer.isWalkIn ||
                          !posState.isPaidInFull ||
                          !posState.isCreditTenderValid
                      ? null
                      : () async {
                          final invCfg = await ref
                              .read(invoiceTemplateProvider.future)
                              .catchError(
                                (_) => const InvoiceTemplateSettingsData(),
                              );
                          if (!context.mounted) return;
                          final answers = await promptDocumentCustomFields(
                            context,
                            fields: invCfg.fields,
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
                  onPressed: posState.isLoading ||
                          posState.items.isEmpty ||
                          !posState.isPaidInFull ||
                          !posState.isCreditTenderValid
                      ? null
                      : () async {
                          final billCfg = await ref
                              .read(receiptTemplateProvider.future)
                              .catchError((_) => const ReceiptTemplateConfig());
                          if (!context.mounted) return;
                          final answers = await promptDocumentCustomFields(
                            context,
                            fields: billCfg.customFields,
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

class _ManualRoundOffControl extends StatefulWidget {
  final String roundOffType;
  final double roundOffAmount;
  final double maxNegative;
  final void Function(String type, double amount) onChanged;

  const _ManualRoundOffControl({
    required this.roundOffType,
    required this.roundOffAmount,
    required this.maxNegative,
    required this.onChanged,
  });

  @override
  State<_ManualRoundOffControl> createState() =>
      _ManualRoundOffControlState();
}

class _ManualRoundOffControlState extends State<_ManualRoundOffControl> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.roundOffAmount > 0
          ? widget.roundOffAmount.toStringAsFixed(2)
          : '',
    );
    _focusNode = FocusNode();
  }

  @override
  void didUpdateWidget(covariant _ManualRoundOffControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus) {
      final parsed = double.tryParse(_controller.text.trim()) ?? 0.0;
      if ((parsed - widget.roundOffAmount).abs() > 0.005) {
        _controller.text = widget.roundOffAmount > 0
            ? widget.roundOffAmount.toStringAsFixed(2)
            : '';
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
    final hasValue =
        widget.roundOffType != 'NONE' || widget.roundOffAmount > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Text(
            'Round Off',
            style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold),
          ),
          if (hasValue) ...[
            const SizedBox(width: 4),
            InkWell(
              onTap: () {
                _controller.clear();
                widget.onChanged('NONE', 0.0);
              },
              child: const Icon(
                Icons.close,
                size: 14,
                color: AppColors.textMuted,
              ),
            ),
          ],
          const Spacer(),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  onTap: () {
                    final clamped = widget.roundOffAmount.clamp(
                      0.0,
                      widget.maxNegative,
                    );
                    final nextType =
                        widget.roundOffType == '-' && clamped > 0 ? 'NONE' : '-';
                    widget.onChanged(
                      nextType,
                      nextType == 'NONE' ? 0.0 : clamped,
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: widget.roundOffType == '-'
                          ? AppColors.error.withValues(alpha: 0.12)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Icon(
                      Icons.remove,
                      size: 14,
                      color: widget.roundOffType == '-'
                          ? AppColors.error
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () {
                    final nextType =
                        widget.roundOffType == '+' &&
                                widget.roundOffAmount > 0
                            ? 'NONE'
                            : '+';
                    widget.onChanged(
                      nextType,
                      nextType == 'NONE' ? 0.0 : widget.roundOffAmount,
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: widget.roundOffType == '+'
                          ? AppColors.success.withValues(alpha: 0.12)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Icon(
                      Icons.add,
                      size: 14,
                      color: widget.roundOffType == '+'
                          ? AppColors.success
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 80,
            child: TextFormField(
              controller: _controller,
              focusNode: _focusNode,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textAlign: TextAlign.right,
              style: AppTypography.monoBold.copyWith(fontSize: 12),
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 5,
                ),
                prefixText: '₹',
                hintText: '0.00',
                border: OutlineInputBorder(),
              ),
              onChanged: (val) {
                final trimmed = val.trim();
                if (trimmed.isEmpty) {
                  widget.onChanged('NONE', 0.0);
                  return;
                }
                final parsed = double.tryParse(trimmed);
                if (parsed == null || !parsed.isFinite || parsed < 0) return;
                final activeType = widget.roundOffType == '-' ? '-' : '+';
                widget.onChanged(activeType, parsed);
              },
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
