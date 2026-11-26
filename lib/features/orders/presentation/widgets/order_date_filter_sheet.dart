import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';

typedef DateFilterResult = ({
  DateTime? startDate,
  DateTime? endDate,
  String? presetLabel,
});

class OrderDateFilterSheet extends StatefulWidget {
  final DateTime? initialStart;
  final DateTime? initialEnd;
  final String? initialPreset;

  const OrderDateFilterSheet({
    super.key,
    this.initialStart,
    this.initialEnd,
    this.initialPreset,
  });

  static Future<DateFilterResult?> show({
    required BuildContext context,
    DateTime? initialStart,
    DateTime? initialEnd,
    String? initialPreset,
  }) {
    return AppBottomSheet.show<DateFilterResult>(
      context: context,
      title: 'Filter by Date',
      child: OrderDateFilterSheet(
        initialStart: initialStart,
        initialEnd: initialEnd,
        initialPreset: initialPreset,
      ),
    );
  }

  @override
  State<OrderDateFilterSheet> createState() => _OrderDateFilterSheetState();
}

class _OrderDateFilterSheetState extends State<OrderDateFilterSheet> {
  DateTime? _start;
  DateTime? _end;
  String? _preset;

  @override
  void initState() {
    super.initState();
    _start = widget.initialStart;
    _end = widget.initialEnd;
    _preset = widget.initialPreset;
  }

  List<({String label, DateTime start, DateTime end})> _buildPresets() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    return [
      (label: 'Today', start: today, end: today),
      (label: 'Yesterday', start: yesterday, end: yesterday),
      (
        label: 'Last 7 days',
        start: today.subtract(const Duration(days: 6)),
        end: today,
      ),
      (
        label: 'Last 30 days',
        start: today.subtract(const Duration(days: 29)),
        end: today,
      ),
      (
        label: 'This month',
        start: DateTime(now.year, now.month, 1),
        end: DateTime(now.year, now.month + 1, 0),
      ),
      (
        label: 'Last month',
        start: DateTime(now.year, now.month - 1, 1),
        end: DateTime(now.year, now.month, 0),
      ),
    ];
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2023),
      lastDate: now.add(const Duration(days: 1)),
      initialDateRange: (_start != null && _end != null)
          ? DateTimeRange(start: _start!, end: _end!)
          : null,
    );
    if (picked != null && mounted) {
      setState(() {
        _start = picked.start;
        _end = picked.end;
        _preset = 'Custom';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final presets = _buildPresets();
    final fmt = DateFormat('dd MMM yyyy');

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Quick Presets', style: AppTypography.label),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: presets.map((p) {
              final selected = _preset == p.label;
              return ChoiceChip(
                selected: selected,
                label: Text(p.label),
                selectedColor: AppColors.primaryLighter,
                labelStyle: AppTypography.bodySmall.copyWith(
                  color: selected ? AppColors.primary : AppColors.textPrimary,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
                onSelected: (_) {
                  setState(() {
                    _start = p.start;
                    _end = p.end;
                    _preset = p.label;
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _pickCustomRange,
            icon: const Icon(Icons.date_range_outlined, size: 18),
            label: Text(
              (_start != null && _end != null)
                  ? '${fmt.format(_start!)} – ${fmt.format(_end!)}'
                  : 'Pick Custom Date Range',
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  text: 'Clear',
                  variant: AppButtonVariant.outline,
                  onPressed: () {
                    Navigator.of(context).pop((
                      startDate: null,
                      endDate: null,
                      presetLabel: null,
                    ));
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: AppButton(
                  text: 'Apply Filter',
                  onPressed: (_start != null && _end != null)
                      ? () => Navigator.of(context).pop((
                            startDate: _start,
                            endDate: _end,
                            presetLabel: _preset,
                          ))
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
