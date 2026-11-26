import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/return_request_model.dart';
import '../../data/models/sale_record_model.dart';
import '../../data/providers/return_controller.dart';
import '../../data/providers/sales_list_controller.dart';
import '../../../billing/data/models/payment_split_model.dart';

class ReturnOrderScreen extends ConsumerWidget {
  final String saleId;

  const ReturnOrderScreen({super.key, required this.saleId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saleAsync = ref.watch(saleDetailProvider(saleId));

    return saleAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (err, _) => Scaffold(body: Center(child: Text('Error: $err'))),
      data: (sale) {
        if (sale == null) {
          return const Scaffold(body: Center(child: Text('Sale record not found')));
        }
        return _ReturnWizardBody(sale: sale);
      },
    );
  }
}

class _ReturnWizardBody extends ConsumerWidget {
  final SaleRecordModel sale;

  const _ReturnWizardBody({required this.sale});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wizardState = ref.watch(returnWizardProvider(sale));
    final wizardNotifier = ref.read(returnWizardProvider(sale).notifier);
    final currentStep = wizardState.currentStep;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Return: ${sale.uiId}', style: AppTypography.h3),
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
                        onPressed: () => wizardNotifier.setStep(currentStep - 1),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                  Expanded(
                    child: AppButton(
                      text: currentStep == 4 ? 'Confirm & Process Return' : 'Next Step',
                      variant: AppButtonVariant.primary,
                      isLoading: wizardState.isSubmitting,
                      onPressed: () async {
                        if (currentStep < 4) {
                          if (currentStep == 1 && wizardState.selectedItems.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Please select at least one item to return')),
                            );
                            return;
                          }
                          wizardNotifier.setStep(currentStep + 1);
                        } else {
                          final updated = await wizardNotifier.submitReturn();
                          if (updated != null && context.mounted) {
                            ref.invalidate(salesListProvider);
                            ref.invalidate(saleDetailProvider(sale.id));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Return processed successfully!')),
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
    switch (state.currentStep) {
      case 1:
        // Step 1: Select Items & Quantities
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('SELECT ITEMS TO RETURN', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1)),
            const SizedBox(height: 10),
            ...sale.items.map((item) {
              final isSelected = state.selectedItems.containsKey(item.id);
              final sel = state.selectedItems[item.id];
              final available = item.availableForReturn;

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary.withValues(alpha: 0.05) : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: isSelected ? AppColors.primary : AppColors.border),
                ),
                child: CheckboxListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  value: isSelected,
                  onChanged: available <= 0 ? null : (_) => notifier.toggleItem(item),
                  title: Text(item.name, style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Eligible for Return: $available / ${item.quantity} ${item.unit}', style: AppTypography.caption),
                      if (isSelected && sel != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text('Return Qty: ', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold)),
                            IconButton.filledTonal(
                              icon: const Icon(Icons.remove, size: 14),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                              onPressed: () => notifier.updateItemQty(item.id, sel.returnQty - 1),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Text(sel.returnQty.toStringAsFixed(0), style: AppTypography.monoBold),
                            ),
                            IconButton.filledTonal(
                              icon: const Icon(Icons.add, size: 14),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                              onPressed: () => notifier.updateItemQty(item.id, sel.returnQty + 1),
                            ),
                          ],
                        ),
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
            Text('REASONS FOR RETURN', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1)),
            const SizedBox(height: 10),
            ...state.selectedItems.values.map((sel) {
              final orig = sale.items.firstWhere((i) => i.id == sel.itemId);
              return AppCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(orig.name, style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold)),
                    Text('Returning ${sel.returnQty} ${orig.unit}', style: AppTypography.caption),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<ReturnReason>(
                      initialValue: sel.reason,
                      decoration: const InputDecoration(
                        labelText: 'Select Reason',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: ReturnReason.values.map((r) {
                        return DropdownMenuItem(value: r, child: Text(r.displayName));
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) notifier.updateItemReason(sel.itemId, val);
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
              Text('RETURN SETTLEMENT MODE', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1)),
              const SizedBox(height: 12),
              InkWell(
                onTap: () => notifier.setReturnMode(ReturnMode.refund),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: state.mode == ReturnMode.refund ? AppColors.primary.withValues(alpha: 0.05) : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: state.mode == ReturnMode.refund ? AppColors.primary : AppColors.border),
                  ),
                  child: Row(
                    children: [
                      const Radio<ReturnMode>(
                        value: ReturnMode.refund,
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Direct Refund', style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.bold)),
                            Text('Refund total returned value (₹${state.totalReturnValue.toStringAsFixed(2)}) to buyer via Cash/UPI', style: AppTypography.caption),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              InkWell(
                onTap: () => notifier.setReturnMode(ReturnMode.exchange),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: state.mode == ReturnMode.exchange ? AppColors.primary.withValues(alpha: 0.05) : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: state.mode == ReturnMode.exchange ? AppColors.primary : AppColors.border),
                  ),
                  child: Row(
                    children: [
                      const Radio<ReturnMode>(
                        value: ReturnMode.exchange,
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Product Exchange', style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.bold)),
                            Text('Replace with other store inventory and settle the difference', style: AppTypography.caption),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );

      case 4:
      default:
        // Step 4: Settlement & Review
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('RETURN SETTLEMENT SUMMARY', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1)),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Return Credit Value:', style: AppTypography.bodySmall),
                      Text('₹${state.totalReturnValue.toStringAsFixed(2)}', style: AppTypography.monoBold),
                    ],
                  ),
                  if (state.mode == ReturnMode.exchange) ...[
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Exchange Items Value:', style: AppTypography.bodySmall),
                        Text('₹${state.totalExchangeValue.toStringAsFixed(2)}', style: AppTypography.monoBold),
                      ],
                    ),
                    const Divider(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          state.netDifference >= 0 ? 'Customer Pays Extra:' : 'Shop Refunds Customer:',
                          style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '₹${state.netDifference.abs().toStringAsFixed(2)}',
                          style: AppTypography.monoBold.copyWith(
                            fontSize: 16,
                            color: state.netDifference >= 0 ? AppColors.warning : AppColors.success,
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
            Text('REFUND / SETTLEMENT METHOD', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1)),
            const SizedBox(height: 8),
            Row(
              children: [
                _settleChip(notifier, PaymentMode.cash, 'Cash', state.settlementPayments.first.mode == PaymentMode.cash),
                const SizedBox(width: 8),
                _settleChip(notifier, PaymentMode.upi, 'UPI', state.settlementPayments.first.mode == PaymentMode.upi),
                const SizedBox(width: 8),
                _settleChip(notifier, PaymentMode.credit, 'Store Credit', state.settlementPayments.first.mode == PaymentMode.credit),
              ],
            ),
          ],
        );
    }
  }

  Widget _settleChip(ReturnWizardController notifier, PaymentMode mode, String label, bool isSelected) {
    return Expanded(
      child: ChoiceChip(
        label: Text(label, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold)),
        selected: isSelected,
        onSelected: (_) => notifier.setSettlementPayment(mode),
      ),
    );
  }

  Widget _stepIndicator(int stepNum, String label, bool isDone, bool isCurrent) {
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
              : Text('$stepNum', style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold)),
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
