import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Shared multi-select action bar used by Customers, Suppliers, and Products
/// when bulk deletion mode is active.
class BulkSelectionBar extends StatelessWidget {
  final int selectedCount;
  final int totalCount;
  final String entityPluralLabel;
  final bool isDeleting;
  final VoidCallback onSelectAll;
  final VoidCallback onClearSelection;
  final VoidCallback onDeleteSelected;
  final VoidCallback onExitSelectionMode;

  const BulkSelectionBar({
    super.key,
    required this.selectedCount,
    required this.totalCount,
    required this.entityPluralLabel,
    this.isDeleting = false,
    required this.onSelectAll,
    required this.onClearSelection,
    required this.onDeleteSelected,
    required this.onExitSelectionMode,
  });

  @override
  Widget build(BuildContext context) {
    final allSelected = totalCount > 0 && selectedCount >= totalCount;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.primaryLighter,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.checklist_rtl_rounded,
                  size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                '$selectedCount of $totalCount $entityPluralLabel selected',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                onPressed: isDeleting
                    ? null
                    : (allSelected ? onClearSelection : onSelectAll),
                child: Text(allSelected ? 'Clear' : 'Select All'),
              ),
              const SizedBox(width: 4),
              FilledButton.icon(
                onPressed:
                    isDeleting || selectedCount == 0 ? null : onDeleteSelected,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.error,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                icon: isDeleting
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text('Delete ($selectedCount)'),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 18),
                tooltip: 'Done',
                onPressed: isDeleting ? null : onExitSelectionMode,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shared confirmation dialog helper for bulk deletion.
Future<bool> confirmBulkDeleteDialog(
  BuildContext context, {
  required int count,
  required String entityLabel,
  String? note,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Delete $count $entityLabel?'),
      content: Text(
        note ??
            'Are you sure you want to permanently delete the selected $count $entityLabel? This action cannot be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.error),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return confirmed == true;
}
