import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/device_file_ops.dart';
import '../../data/models/product_filter.dart';
import '../../data/models/product_model.dart';
import '../../data/repositories/product_repository.dart';

/// Product catalog export sheet (`/inventories/export/download`) supporting
/// Excel (`.xlsx`), `.csv`, and All / Visible / Custom Range scopes.
class ProductExportSheet extends ConsumerStatefulWidget {
  final ProductFilter activeFilter;
  final List<ProductModel> visibleProducts;

  const ProductExportSheet({
    super.key,
    required this.activeFilter,
    required this.visibleProducts,
  });

  static Future<void> show(
    BuildContext context, {
    required ProductFilter activeFilter,
    required List<ProductModel> visibleProducts,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ProductExportSheet(
        activeFilter: activeFilter,
        visibleProducts: visibleProducts,
      ),
    );
  }

  @override
  ConsumerState<ProductExportSheet> createState() => _ProductExportSheetState();
}

class _ProductExportSheetState extends ConsumerState<ProductExportSheet> {
  String _format = 'xlsx';
  String _scope = 'all';
  final _startCtrl = TextEditingController(text: '1');
  final _endCtrl = TextEditingController(text: '100');
  bool _exporting = false;
  String? _errorText;

  @override
  void dispose() {
    _startCtrl.dispose();
    _endCtrl.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    setState(() {
      _exporting = true;
      _errorText = null;
    });
    try {
      final start = (int.tryParse(_startCtrl.text.trim()) ?? 1).clamp(1, 100000);
      final end = (int.tryParse(_endCtrl.text.trim()) ?? 100).clamp(start, 100000);
      final bytes = await ref.read(productRepositoryProvider).exportProducts(
            format: _format,
            scope: _scope,
            filter: widget.activeFilter,
            visibleProducts: widget.visibleProducts,
            startIndex: start - 1,
            endIndex: end,
          );
      if (bytes.isEmpty) {
        throw StateError('Empty file returned from export.');
      }

      final dateTag = DateTime.now().toIso8601String().split('T').first;
      final fileName = 'products_export_$dateTag.$_format';
      final mimeType = _format == 'csv'
          ? 'text/csv'
          : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

      await DeviceFileOps.shareBytes(
        fileName: fileName,
        bytes: bytes,
        mimeType: mimeType,
        subject: 'inventQ Product Catalog Export',
      );

      if (!mounted) return;
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Exported $fileName'),
          backgroundColor: AppColors.primary,
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _errorText = 'Export failed: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.download_rounded, color: AppColors.primary),
              const SizedBox(width: 8),
              Text('Export Products', style: AppTypography.h4),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text('File Format', style: AppTypography.label),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Excel (.xlsx)'),
                selected: _format == 'xlsx',
                onSelected: (_) => setState(() => _format = 'xlsx'),
              ),
              ChoiceChip(
                label: const Text('CSV (.csv)'),
                selected: _format == 'csv',
                onSelected: (_) => setState(() => _format = 'csv'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text('Export Scope', style: AppTypography.label),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: const Text('All Matching'),
                selected: _scope == 'all',
                onSelected: (_) => setState(() => _scope = 'all'),
              ),
              ChoiceChip(
                label: Text('Visible (${widget.visibleProducts.length})'),
                selected: _scope == 'visible',
                onSelected: (_) => setState(() => _scope = 'visible'),
              ),
              ChoiceChip(
                label: const Text('Custom Range'),
                selected: _scope == 'custom',
                onSelected: (_) => setState(() => _scope = 'custom'),
              ),
            ],
          ),
          if (_scope == 'custom') ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _startCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'From Row',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _endCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'To Row',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (_errorText != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorText!,
              style: AppTypography.bodySmall.copyWith(color: AppColors.error),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _exporting ? null : _export,
              icon: _exporting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.ios_share_rounded),
              label: Text(_exporting ? 'Preparing Export...' : 'Export & Share'),
            ),
          ),
        ],
      ),
    );
  }
}
