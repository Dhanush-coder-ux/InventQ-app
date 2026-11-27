import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../data/models/product_model.dart';
import 'barcode_scanner_sheet.dart';

class SerialTrackerView extends StatefulWidget {
  final double openingStock;
  final List<ProductSerialModel> initialSerials;
  final ValueChanged<List<ProductSerialModel>> onSerialsChanged;

  const SerialTrackerView({
    super.key,
    required this.openingStock,
    required this.initialSerials,
    required this.onSerialsChanged,
  });

  @override
  State<SerialTrackerView> createState() => _SerialTrackerViewState();
}

class _SerialTrackerViewState extends State<SerialTrackerView> {
  late List<ProductSerialModel> _serials;
  final TextEditingController _serialInputController = TextEditingController();
  final TextEditingController _bulkInputController = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _serials = List.from(widget.initialSerials);
  }

  void _addSingleSerial(String serial) {
    final clean = serial.trim();
    if (clean.isEmpty) return;

    if (_serials.any((s) => s.serialNumber.toLowerCase() == clean.toLowerCase())) {
      setState(() => _error = 'Serial "$clean" already added!');
      return;
    }

    setState(() {
      _error = null;
      _serials.add(
        ProductSerialModel(
          id: 'ser-${DateTime.now().millisecondsSinceEpoch}-${_serials.length}',
          serialNumber: clean,
          status: SerialStatus.available,
          createdAt: DateTime.now(),
        ),
      );
      _serialInputController.clear();
    });
    widget.onSerialsChanged(_serials);
  }

  void _showBulkAddSheet() {
    _bulkInputController.clear();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
        return Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: SafeArea(
            top: false,
            bottom: bottomInset == 0,
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.85,
              ),
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: const BoxDecoration(
                color: AppColors.background,
                borderRadius: AppRadii.roundedSheet,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Bulk Paste Serials / IMEIs',
                            style: AppTypography.titleMedium.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
            const Divider(),
            Text(
              'Paste serial numbers separated by comma, space or new line:',
              style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              controller: _bulkInputController,
              maxLines: 5,
              decoration: InputDecoration(
                hintText: 'IMEI860124901\nIMEI860124902\nIMEI860124903',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppSpacing.radiusSm)),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            AppButton(
              text: 'Add All Serials',
              variant: ButtonVariant.primary,
              onPressed: () {
                final raw = _bulkInputController.text;
                final tokens = raw
                    .split(RegExp(r'[\n,\s]+'))
                    .map((s) => s.trim())
                    .where((s) => s.isNotEmpty)
                    .toList();

                int added = 0;
                for (final token in tokens) {
                  if (!_serials.any((s) => s.serialNumber.toLowerCase() == token.toLowerCase())) {
                    _serials.add(
                      ProductSerialModel(
                        id: 'ser-${DateTime.now().millisecondsSinceEpoch}-$added',
                        serialNumber: token,
                        status: SerialStatus.available,
                        createdAt: DateTime.now(),
                      ),
                    );
                    added++;
                  }
                }
                setState(() {});
                widget.onSerialsChanged(_serials);
                Navigator.of(ctx).pop();
              },
            ),
          ],
              ),
            ),
          ),
        ),
      );
      },
    );
  }

  void _scanBarcode() async {
    final scanned = await BarcodeScannerSheet.show(context);
    if (scanned != null && scanned.isNotEmpty) {
      _addSingleSerial(scanned);
    }
  }

  void _removeSerial(int index) {
    setState(() {
      _serials.removeAt(index);
    });
    widget.onSerialsChanged(_serials);
  }

  @override
  Widget build(BuildContext context) {
    final targetStock = widget.openingStock.toInt();
    final currentCount = _serials.length;
    final isMatched = currentCount == targetStock;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Counter & Sync Status
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Row(
            children: [
              Icon(
                isMatched ? Icons.check_circle : Icons.info_outline,
                color: isMatched ? AppColors.success : AppColors.warning,
                size: 22,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Serials Registered: $currentCount / $targetStock Target Stock',
                      style: AppTypography.bodySmall.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isMatched ? AppColors.success : AppColors.warning,
                      ),
                    ),
                    Text(
                      isMatched
                          ? 'Serial count perfectly matches opening stock.'
                          : 'Serial count should match opening stock ($targetStock units).',
                      style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _showBulkAddSheet,
                child: const Text('Bulk Paste'),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),

        if (_error != null) ...[
          Text(_error!, style: AppTypography.caption.copyWith(color: AppColors.error)),
          const SizedBox(height: AppSpacing.xxs),
        ],

        // Single entry row with Barcode Scanner trigger
        Row(
          children: [
            Expanded(
              child: AppTextField(
                controller: _serialInputController,
                hint: 'Scan or type serial/IMEI',
                keyboardType: TextInputType.text,
                onSubmitted: _addSingleSerial,
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            IconButton(
              icon: const Icon(Icons.qr_code_scanner, color: AppColors.primary),
              onPressed: _scanBarcode,
            ),
            AppButton(
              text: 'Add',
              variant: ButtonVariant.primary,
              onPressed: () => _addSingleSerial(_serialInputController.text),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),

        // Serials Chip List
        if (_serials.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: _serials.asMap().entries.map((entry) {
              final idx = entry.key;
              final s = entry.value;
              return Chip(
                avatar: const Icon(Icons.tag, size: 14, color: AppColors.primary),
                label: Text(s.serialNumber),
                onDeleted: () => _removeSerial(idx),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: EdgeInsets.zero,
                labelStyle: const TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 11,
                ),
              );
            }).toList(),
          ),
      ],
    );
  }
}
