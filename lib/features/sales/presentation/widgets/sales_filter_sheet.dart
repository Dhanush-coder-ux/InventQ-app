import 'package:flutter/material.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../data/models/sales_filter_model.dart';

class SalesFilterSheet extends StatefulWidget {
  final SalesFilterModel initialFilters;
  final void Function(SalesFilterModel filters) onApply;

  const SalesFilterSheet({
    super.key,
    required this.initialFilters,
    required this.onApply,
  });

  @override
  State<SalesFilterSheet> createState() => _SalesFilterSheetState();
}

class _SalesFilterSheetState extends State<SalesFilterSheet> {
  late SalesFilterModel _filters;

  @override
  void initState() {
    super.initState();
    _filters = widget.initialFilters;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Filter Sales', style: AppTypography.h3)),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              // Origin Filter
              Text('SALES ORIGIN', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _choiceChip('All Origins', _filters.origin == null && !_filters.isReturnFilter, () => setState(() => _filters = _filters.copyWith(clearOrigin: true, returnsOnly: false))),
                  _choiceChip('Offline Orders', _filters.origin == 'OFFLINE', () => setState(() => _filters = _filters.copyWith(origin: 'OFFLINE', returnsOnly: false))),
                  _choiceChip('Online Digital Store', _filters.origin == 'ONLINE', () => setState(() => _filters = _filters.copyWith(origin: 'ONLINE', returnsOnly: false))),
                  _choiceChip('Returns', _filters.isReturnFilter, () => setState(() => _filters = _filters.copyWith(clearOrigin: true, returnsOnly: true))),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              // Payment Mode Filter
              Text('PAYMENT METHOD', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _choiceChip('All Methods', _filters.paymentMethod == null, () => setState(() => _filters = _filters.copyWith(clearPaymentMethod: true))),
                  _choiceChip('Cash', _filters.paymentMethod == 'CASH', () => setState(() => _filters = _filters.copyWith(paymentMethod: 'CASH'))),
                  _choiceChip('UPI', _filters.paymentMethod == 'UPI', () => setState(() => _filters = _filters.copyWith(paymentMethod: 'UPI'))),
                  _choiceChip('Card', _filters.paymentMethod == 'CARD', () => setState(() => _filters = _filters.copyWith(paymentMethod: 'CARD'))),
                  _choiceChip('On Credit', _filters.paymentMethod == 'ON_CREDIT', () => setState(() => _filters = _filters.copyWith(paymentMethod: 'ON_CREDIT'))),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              // Status Filter
              Text('ORDER STATUS', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _choiceChip('All Statuses', _filters.status == null, () => setState(() => _filters = _filters.copyWith(clearStatus: true))),
                  _choiceChip('Completed', _filters.status == 'Completed', () => setState(() => _filters = _filters.copyWith(status: 'Completed'))),
                  _choiceChip('Pending', _filters.status == 'Pending', () => setState(() => _filters = _filters.copyWith(status: 'Pending'))),
                  _choiceChip('Refunded', _filters.status == 'Refunded', () => setState(() => _filters = _filters.copyWith(status: 'Refunded'))),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),

              // Action Buttons
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      text: 'Reset Filters',
                      variant: AppButtonVariant.outline,
                      onPressed: () {
                        final cleared = const SalesFilterModel();
                        widget.onApply(cleared);
                        Navigator.pop(context);
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: AppButton(
                      text: 'Apply Filters',
                      variant: AppButtonVariant.primary,
                      onPressed: () {
                        widget.onApply(_filters);
                        Navigator.pop(context);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _choiceChip(String label, bool isSelected, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => onTap(),
    );
  }
}
