import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../products/presentation/widgets/barcode_scanner_sheet.dart';
import '../../data/models/order_model.dart';
import '../../data/models/order_serial_assignment.dart';
import '../../data/providers/order_providers.dart';

class AcceptOrderSerialSheet extends ConsumerStatefulWidget {
  final OrderModel order;
  final List<SerialAssignmentItemInput> items;

  const AcceptOrderSerialSheet({
    super.key,
    required this.order,
    required this.items,
  });

  static Future<bool?> show({
    required BuildContext context,
    required OrderModel order,
    required List<SerialAssignmentItemInput> items,
  }) {
    return AppBottomSheet.show<bool>(
      context: context,
      title: 'Assign Serial Numbers',
      child: AcceptOrderSerialSheet(order: order, items: items),
    );
  }

  @override
  ConsumerState<AcceptOrderSerialSheet> createState() =>
      _AcceptOrderSerialSheetState();
}

class _AcceptOrderSerialSheetState
    extends ConsumerState<AcceptOrderSerialSheet> {
  final Map<String, List<SerialCandidate>> _selectedByKey = {};
  final Map<String, String> _searchByKey = {};
  final Map<String, TextEditingController> _controllers = {};
  bool _submitting = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    for (final item in widget.items) {
      _controllers[item.key] = TextEditingController();
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> get _allSelectedOwnerMap {
    final map = <String, String>{};
    for (final entry in _selectedByKey.entries) {
      for (final sn in entry.value) {
        map[sn.id] = entry.key;
      }
    }
    return map;
  }

  bool get _allItemsComplete {
    if (widget.items.isEmpty) return false;
    return widget.items.every((item) {
      final picked = _selectedByKey[item.key] ?? const [];
      return picked.length == item.quantity;
    });
  }

  void _toggleSerial(SerialAssignmentItemInput item, SerialCandidate candidate) {
    if (_submitting) return;
    setState(() {
      _errorMsg = null;
      final current = List<SerialCandidate>.from(_selectedByKey[item.key] ?? []);
      final exists = current.any((s) => s.id == candidate.id);
      if (exists) {
        current.removeWhere((s) => s.id == candidate.id);
        _selectedByKey[item.key] = current;
        return;
      }
      if (current.length >= item.quantity) return;
      final owner = _allSelectedOwnerMap[candidate.id];
      if (owner != null && owner != item.key) return;
      current.add(candidate);
      _selectedByKey[item.key] = current;
    });
  }

  void _handleScanOrSubmit(SerialAssignmentItemInput item, String rawQuery) {
    final clean = rawQuery.trim().toLowerCase();
    if (clean.isEmpty) return;

    final match = item.availableSerials.where(
      (s) =>
          s.name.trim().toLowerCase() == clean ||
          s.id.trim().toLowerCase() == clean,
    );

    if (match.isNotEmpty) {
      final candidate = match.first;
      final current = _selectedByKey[item.key] ?? const [];
      final alreadyPicked = current.any((s) => s.id == candidate.id);
      final owner = _allSelectedOwnerMap[candidate.id];
      if (!alreadyPicked &&
          (owner == null || owner == item.key) &&
          current.length < item.quantity) {
        _toggleSerial(item, candidate);
        setState(() {
          _searchByKey[item.key] = '';
          _controllers[item.key]?.clear();
        });
      }
    }
  }

  Future<void> _submit() async {
    if (!_allItemsComplete || _submitting) return;
    setState(() {
      _submitting = true;
      _errorMsg = null;
    });

    final payload = widget.items.map((item) {
      final picked = _selectedByKey[item.key] ?? const [];
      return SerialAssignmentPayload(
        orderItemId: item.orderItemId,
        productId: item.productId,
        variantId: item.variantId,
        batchId: item.batchId,
        serials: picked,
      );
    }).toList();

    final controller = ref.read(orderActionsControllerProvider.notifier);
    final updated = await controller.updateStatus(
      orderId: widget.order.id,
      newStatus: OrderStatus.accepted,
      serialAssignments: payload,
    );

    if (!mounted) return;
    setState(() => _submitting = false);

    if (updated != null) {
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Order ${updated.uiId} accepted with serials assigned.'),
          backgroundColor: AppColors.primary,
        ),
      );
    } else {
      setState(() {
        _errorMsg = ref.read(orderActionsControllerProvider).errorMessage ??
            'Failed to assign serial numbers and accept order.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ownerMap = _allSelectedOwnerMap;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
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
                border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: AppColors.error, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMsg!,
                      style: AppTypography.bodySmall.copyWith(color: AppColors.error),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          for (final item in widget.items) ...[
            _buildItemBlock(item, ownerMap),
            const SizedBox(height: 12),
          ],

          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  text: 'Cancel',
                  variant: AppButtonVariant.outline,
                  onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: AppButton(
                  text: _submitting ? 'Accepting...' : 'Confirm & Accept Order',
                  isLoading: _submitting,
                  onPressed: _allItemsComplete && !_submitting ? _submit : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildItemBlock(
    SerialAssignmentItemInput item,
    Map<String, String> ownerMap,
  ) {
    final picked = _selectedByKey[item.key] ?? const [];
    final query = (_searchByKey[item.key] ?? '').trim().toLowerCase();
    final filteredSerials = item.availableSerials.where(
      (s) => query.isEmpty || s.name.toLowerCase().contains(query),
    ).toList();
    final isComplete = picked.length == item.quantity;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.name, style: AppTypography.h4),
                    if (item.variantLabel != null &&
                        item.variantLabel!.isNotEmpty)
                      Text(item.variantLabel!, style: AppTypography.caption),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isComplete ? AppColors.successBg : AppColors.warningBg,
                  borderRadius: BorderRadius.circular(AppRadii.full),
                ),
                child: Text(
                  '${picked.length} / ${item.quantity}',
                  style: AppTypography.captionBold.copyWith(
                    color: isComplete ? AppColors.success : const Color(0xFFB45309),
                  ),
                ),
              ),
            ],
          ),
          if (item.hasInsufficientStock) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.warningBg,
                borderRadius: BorderRadius.circular(AppRadii.sm),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      size: 16, color: Color(0xFFB45309)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Only ${item.availableSerials.length} available serial(s) found in inventory, but order requires ${item.quantity}.',
                      style: AppTypography.caption.copyWith(
                        color: const Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          AppSearchBar(
            controller: _controllers[item.key],
            hint: 'Search or scan serial number...',
            onChanged: (val) => setState(() => _searchByKey[item.key] = val),
            onSubmitted: (val) => _handleScanOrSubmit(item, val),
            onScanBarcode: () async {
              final scanned = await BarcodeScannerSheet.show(context);
              if (scanned != null && mounted) {
                _handleScanOrSubmit(item, scanned);
              }
            },
          ),
          const SizedBox(height: 10),
          if (filteredSerials.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(AppRadii.md),
              ),
              child: Text(
                item.availableSerials.isEmpty
                    ? 'No available serial numbers in stock.'
                    : 'No serial numbers match your search.',
                style: AppTypography.caption,
                textAlign: TextAlign.center,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: filteredSerials.map((sn) {
                final isSelectedHere = picked.any((p) => p.id == sn.id);
                final ownerKey = ownerMap[sn.id];
                final isUsedElsewhere = ownerKey != null && ownerKey != item.key;
                final isLimitReached =
                    !isSelectedHere && picked.length >= item.quantity;
                final isDisabled =
                    _submitting || isUsedElsewhere || isLimitReached;

                return FilterChip(
                  selected: isSelectedHere,
                  label: Text(
                    sn.name,
                    style: AppTypography.monoSmall.copyWith(
                      color: isSelectedHere
                          ? Colors.white
                          : isUsedElsewhere
                              ? AppColors.textMuted
                              : AppColors.textPrimary,
                      decoration: isUsedElsewhere
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  selectedColor: AppColors.bluePrimary,
                  checkmarkColor: Colors.white,
                  backgroundColor: Colors.white,
                  side: BorderSide(
                    color: isSelectedHere
                        ? AppColors.bluePrimary
                        : AppColors.border,
                  ),
                  onSelected: isDisabled ? null : (_) => _toggleSerial(item, sn),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}
