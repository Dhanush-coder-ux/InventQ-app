import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../data/models/order_model.dart';
import '../../data/models/return_request_model.dart';
import '../../data/providers/order_providers.dart';
import '../../utils/order_detail_parser.dart';
import 'order_status_ui.dart';

class CreateReturnRequestSheet extends ConsumerStatefulWidget {
  final OrderModel order;

  const CreateReturnRequestSheet({super.key, required this.order});

  static Future<bool?> show({
    required BuildContext context,
    required OrderModel order,
  }) {
    return AppBottomSheet.show<bool>(
      context: context,
      title: 'Submit Return Request',
      child: CreateReturnRequestSheet(order: order),
    );
  }

  @override
  ConsumerState<CreateReturnRequestSheet> createState() =>
      _CreateReturnRequestSheetState();
}

class _CreateReturnRequestSheetState
    extends ConsumerState<CreateReturnRequestSheet> {
  final Map<String, double> _selectedQtyByItemId = {};
  final TextEditingController _descController = TextEditingController();
  bool _submitting = false;
  String? _errorMsg;

  @override
  void dispose() {
    _descController.dispose();
    super.dispose();
  }

  bool get _isBlocked => isReturnDisallowedStatus(widget.order.status.apiValue);

  void _toggleItem(OrderItemModel item) {
    setState(() {
      _errorMsg = null;
      if (_selectedQtyByItemId.containsKey(item.id)) {
        _selectedQtyByItemId.remove(item.id);
      } else {
        _selectedQtyByItemId[item.id] = item.quantity;
      }
    });
  }

  void _adjustQty(OrderItemModel item, double delta) {
    final current = _selectedQtyByItemId[item.id] ?? item.quantity;
    final next = (current + delta).clamp(1.0, item.quantity);
    setState(() => _selectedQtyByItemId[item.id] = next);
  }

  Future<void> _submit() async {
    if (_isBlocked || _submitting) return;
    if (_selectedQtyByItemId.isEmpty) {
      setState(() =>
          _errorMsg = 'Please select at least one item from this order to return.');
      return;
    }
    if (_descController.text.trim().isEmpty) {
      setState(() => _errorMsg =
          'Please provide a detailed description explaining the return reason.');
      return;
    }

    setState(() {
      _submitting = true;
      _errorMsg = null;
    });

    final chosen = _selectedQtyByItemId.entries.map((e) {
      final item = widget.order.items.firstWhere((it) => it.id == e.key);
      return CustomerReturnRequestItem(
        orderItemId: item.id,
        productId: item.productId,
        productName: cleanVariantText(item.name),
        variantName: item.variantName,
        quantity: e.value,
        price: item.inclusivePrice,
        totalAmount: item.inclusivePrice * e.value,
        unit: item.unit,
      );
    }).toList();

    try {
      await ref
          .read(orderActionsControllerProvider.notifier)
          .createReturnRequest(
            orderId: widget.order.id,
            items: chosen,
            description: _descController.text.trim(),
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Return request submitted successfully!'),
          backgroundColor: AppColors.primary,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorMsg = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isBlocked) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.errorBg,
                borderRadius: BorderRadius.circular(AppRadii.card),
                border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.block_rounded, color: AppColors.error),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Return Request Not Allowed',
                          style: AppTypography.h4.copyWith(color: AppColors.error),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'This order has status ${widget.order.status.displayLabel}. Cancelled orders cannot have return requests submitted.',
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            AppButton(
              text: 'Close',
              variant: AppButtonVariant.outline,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Order ${widget.order.uiId} • ${widget.order.customerName}',
            style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),

          if (_errorMsg != null) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.errorBg,
                borderRadius: BorderRadius.circular(AppRadii.md),
              ),
              child: Text(
                _errorMsg!,
                style: AppTypography.bodySmall.copyWith(color: AppColors.error),
              ),
            ),
            const SizedBox(height: 12),
          ],

          Text(
            'Choose Items to Return (${_selectedQtyByItemId.length} selected)',
            style: AppTypography.label,
          ),
          const SizedBox(height: 8),

          for (final item in widget.order.items) ...[
            _buildItemTile(item),
            const SizedBox(height: 8),
          ],

          const SizedBox(height: 10),
          AppTextField(
            controller: _descController,
            label: 'Detailed Return Description *',
            hint: 'Explain why the customer is requesting a return...',
            maxLines: 3,
            onChanged: (_) {
              if (_errorMsg != null) setState(() => _errorMsg = null);
            },
          ),
          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                child: AppButton(
                  text: 'Cancel',
                  variant: AppButtonVariant.outline,
                  onPressed:
                      _submitting ? null : () => Navigator.of(context).pop(false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: AppButton(
                  text: _submitting ? 'Submitting...' : 'Submit Return Request',
                  isLoading: _submitting,
                  onPressed: _submitting ? null : _submit,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildItemTile(OrderItemModel item) {
    final isChecked = _selectedQtyByItemId.containsKey(item.id);
    final selectedQty = _selectedQtyByItemId[item.id] ?? item.quantity;

    return InkWell(
      onTap: () => _toggleItem(item),
      borderRadius: BorderRadius.circular(AppRadii.md),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isChecked ? AppColors.blueLighter : Colors.white,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(
            color: isChecked ? AppColors.bluePrimary : AppColors.border,
          ),
        ),
        child: Row(
          children: [
            Checkbox(
              value: isChecked,
              onChanged: (_) => _toggleItem(item),
              activeColor: AppColors.bluePrimary,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cleanVariantText(item.name),
                    style: AppTypography.bodyMedium.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'Ordered: ${item.quantity.toStringAsFixed(item.quantity == item.quantity.truncateToDouble() ? 0 : 1)} ${item.unit} • ${formatOrderCurrency(item.inclusivePrice)}',
                    style: AppTypography.caption,
                  ),
                ],
              ),
            ),
            if (isChecked)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline, size: 18),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    onPressed: selectedQty > 1 ? () => _adjustQty(item, -1) : null,
                  ),
                  Text(
                    selectedQty.toStringAsFixed(
                      selectedQty == selectedQty.truncateToDouble() ? 0 : 1,
                    ),
                    style: AppTypography.monoBold,
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    onPressed: selectedQty < item.quantity
                        ? () => _adjustQty(item, 1)
                        : null,
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
