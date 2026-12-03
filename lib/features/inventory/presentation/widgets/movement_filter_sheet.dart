import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/features/inventory/data/models/inventory_filter_model.dart';
import 'package:mobile_app/features/inventory/data/models/stock_movement_model.dart';
import 'package:mobile_app/core/theme/app_colors.dart';
import 'package:mobile_app/core/theme/app_typography.dart';
import 'package:mobile_app/core/widgets/app_button.dart';

class MovementFilterSheet extends StatefulWidget {
  final MovementFilterModel currentFilter;
  final ValueChanged<MovementFilterModel> onApply;
  final List<String> availableLocations;

  const MovementFilterSheet({
    super.key,
    required this.currentFilter,
    required this.onApply,
    this.availableLocations = const [],
  });

  @override
  State<MovementFilterSheet> createState() => _MovementFilterSheetState();
}

class _MovementFilterSheetState extends State<MovementFilterSheet> {
  late MovementDirection _direction;
  late MovementType? _movementType;
  late String _location;
  DateTime? _fromDate;
  DateTime? _toDate;

  List<String> get _locations => <String>{
        'All Locations',
        if (widget.availableLocations.isEmpty) ...[
          'Warehouse',
          'Store Front',
          'Supplier',
          'Customer',
        ] else
          ...widget.availableLocations.where((l) => l.trim().isNotEmpty),
        if (_location != 'All Locations') _location,
      }.toList();

  @override
  void initState() {
    super.initState();
    _direction = widget.currentFilter.direction;
    _movementType = widget.currentFilter.movementType;
    _location = widget.currentFilter.location;
    _fromDate = widget.currentFilter.fromDate;
    _toDate = widget.currentFilter.toDate;
  }

  void _reset() {
    setState(() {
      _direction = MovementDirection.all;
      _movementType = null;
      _location = 'All Locations';
      _fromDate = null;
      _toDate = null;
    });
  }

  void _apply() {
    final updated = widget.currentFilter.copyWith(
      direction: _direction,
      movementType: _movementType,
      clearType: _movementType == null,
      location: _location,
      fromDate: _fromDate,
      clearFromDate: _fromDate == null,
      toDate: _toDate,
      clearToDate: _toDate == null,
    );
    widget.onApply(updated);
    Navigator.of(context).pop();
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final initial = isFrom
        ? (_fromDate ?? DateTime.now())
        : (_toDate ?? _fromDate ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _fromDate = picked;
        if (_toDate != null && _toDate!.isBefore(picked)) {
          _toDate = picked;
        }
      } else {
        _toDate = picked;
        if (_fromDate != null && _fromDate!.isAfter(picked)) {
          _fromDate = picked;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Filter Stock Movements',
                  style: AppTypography.titleLarge.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const Divider(height: 1),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              children: [
                _sectionTitle('MOVEMENT FLOW DIRECTION'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _chip('All Flows', _direction == MovementDirection.all, () {
                      setState(() => _direction = MovementDirection.all);
                    }),
                    _chip('Inbound (+)', _direction == MovementDirection.inbound, () {
                      setState(() => _direction = MovementDirection.inbound);
                    }),
                    _chip('Outbound (−)', _direction == MovementDirection.outbound, () {
                      setState(() => _direction = MovementDirection.outbound);
                    }),
                  ],
                ),
                const SizedBox(height: 16),

                _sectionTitle('MOVEMENT TYPE'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _chip('All Types', _movementType == null, () {
                      setState(() => _movementType = null);
                    }),
                    ...MovementType.values.map((t) {
                      return _chip(t.label, _movementType == t, () {
                        setState(() => _movementType = t);
                      });
                    }),
                  ],
                ),
                const SizedBox(height: 16),

                _sectionTitle('WAREHOUSE / LOCATION'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _locations.map((loc) {
                    return _chip(loc, _location == loc, () {
                      setState(() => _location = loc);
                    });
                  }).toList(),
                ),
                const SizedBox(height: 16),

                _sectionTitle('DATE RANGE'),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickDate(isFrom: true),
                        icon: const Icon(Icons.calendar_today_outlined, size: 15),
                        label: Text(
                          _fromDate != null
                              ? DateFormat('dd MMM yyyy').format(_fromDate!)
                              : 'From Date',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickDate(isFrom: false),
                        icon: const Icon(Icons.event_outlined, size: 15),
                        label: Text(
                          _toDate != null
                              ? DateFormat('dd MMM yyyy').format(_toDate!)
                              : 'To Date',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _reset,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('Reset', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppButton(
                  text: 'Apply Filters',
                  onPressed: _apply,
                ),
              ),
            ],
          ),
        ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }

  Widget _chip(String label, bool isSelected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.chipSelectedBg : AppColors.chipUnselectedBg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isSelected ? AppColors.chipSelectedBorder : AppColors.chipUnselectedBorder,
            width: isSelected ? 1.2 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isSelected ? AppColors.chipSelectedText : AppColors.chipUnselectedText,
          ),
        ),
      ),
    );
  }
}
