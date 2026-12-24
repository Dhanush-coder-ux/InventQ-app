import 'package:mobile_app/core/notifications/toast_service.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/customers/data/providers/customer_providers.dart';
import '../../features/customers/data/repositories/customer_repository.dart';
import '../../features/inventory/data/providers/inventory_controller.dart';
import '../../features/inventory/data/repositories/inventory_repository.dart';
import '../../features/products/data/repositories/product_repository.dart';
import '../../features/products/presentation/controllers/product_controller.dart';
import '../../features/suppliers/data/providers/supplier_providers.dart';
import '../../features/suppliers/data/repositories/supplier_repository.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/device_file_ops.dart';
import '../utils/spreadsheet_codec.dart';

enum ImportEntityType {
  products(
    title: 'Import Products (Excel / CSV)',
    entityLabel: 'Products',
    headers: [
      'name',
      'brand',
      'category',
      'unit',
      'sku',
      'barcode',
      'hsn_code',
      'mrp',
      'sell_price',
      'buy_price',
      'gst',
      'opening_stock',
      'reorder_point',
    ],
    sampleRow: [
      'Sample Basmati Rice 5kg',
      'India Gate',
      'Groceries',
      'Bag',
      'RICE-5KG-01',
      '8901234567890',
      '1006',
      '620',
      '560',
      '470',
      '5',
      '20',
      '5',
    ],
  ),
  customers(
    title: 'Import Customers (Excel / CSV)',
    entityLabel: 'Customers',
    headers: [
      'name',
      'mobile_number',
      'email',
      'company',
      'customer_type',
      'gst_number',
      'credit_limit',
      'address',
      'city',
      'state',
      'zipcode',
    ],
    sampleRow: [
      'Meenakshi Traders',
      '9876543210',
      'billing@meenakshitraders.in',
      'Meenakshi Retail LLP',
      'Wholesale',
      '29AABCM1234F1Z5',
      '50000',
      '42 MG Road',
      'Bengaluru',
      'Karnataka',
      '560001',
    ],
  ),
  suppliers(
    title: 'Import Suppliers (Excel / CSV)',
    entityLabel: 'Suppliers',
    headers: [
      'name',
      'mobile_number',
      'email',
      'type',
      'gst_number',
      'address',
      'city',
      'state',
      'zipcode',
    ],
    sampleRow: [
      'Apex Wholesale Agencies',
      '9845011223',
      'orders@apexwholesale.in',
      'Distributor',
      '29AABCA8891K1Z2',
      'Plot 19 Industrial Area',
      'Bengaluru',
      'Karnataka',
      '560022',
    ],
  ),
  inventory(
    title: 'Import Inventory & Stock (Excel / CSV)',
    entityLabel: 'Inventory Items',
    headers: [
      'name',
      'brand',
      'category',
      'unit',
      'mrp',
      'qty',
      'buy_price',
      'offline_sell_price',
      'offline_rop',
      'gst_percent',
      'storage_location',
    ],
    sampleRow: [
      'Sample Basmati Rice 5kg',
      'India Gate',
      'general',
      'pcs',
      '620',
      '25',
      '470',
      '560',
      '5',
      '5',
      'Rack A1',
    ],
  );

  final String title;
  final String entityLabel;
  final List<String> headers;
  final List<String> sampleRow;

  const ImportEntityType({
    required this.title,
    required this.entityLabel,
    required this.headers,
    required this.sampleRow,
  });
}

/// Shared Excel / CSV bulk import sheet for Products, Customers, and Suppliers.
class ExcelImportSheet extends ConsumerStatefulWidget {
  final ImportEntityType entityType;

  const ExcelImportSheet({super.key, required this.entityType});

  static Future<void> show(
    BuildContext context, {
    required ImportEntityType entityType,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ExcelImportSheet(entityType: entityType),
    );
  }

  @override
  ConsumerState<ExcelImportSheet> createState() => _ExcelImportSheetState();
}

class _ExcelImportSheetState extends ConsumerState<ExcelImportSheet> {
  final _csvPasteCtrl = TextEditingController();
  bool _showPasteBox = false;
  bool _loadingFile = false;
  bool _submitting = false;
  String? _selectedFileName;
  List<Map<String, String>> _parsedRows = const [];
  String? _errorText;

  @override
  void dispose() {
    _csvPasteCtrl.dispose();
    super.dispose();
  }

  Future<void> _downloadTemplate({required bool asXlsx}) async {
    final ext = asXlsx ? 'xlsx' : 'csv';
    final fileName =
        'inventq_${widget.entityType.entityLabel.toLowerCase()}_template.$ext';
    final bytes = asXlsx
        ? SpreadsheetCodec.encodeXlsx(
            widget.entityType.headers,
            [widget.entityType.sampleRow],
            sheetName: '${widget.entityType.entityLabel} Template',
          )
        : SpreadsheetCodec.encodeCsv(
            widget.entityType.headers,
            [widget.entityType.sampleRow],
          );

    try {
      await DeviceFileOps.shareBytes(
        fileName: fileName,
        bytes: bytes,
        mimeType: asXlsx
            ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
            : 'text/csv',
        subject: '${widget.entityType.entityLabel} Import Template',
      );
      if (mounted) {
        ToastService.info('Template ready: $fileName');
      }
    } catch (e) {
      if (mounted) {
        ToastService.error('Could not share template: $e');
      }
    }
  }

  Future<void> _pickFile() async {
    setState(() {
      _loadingFile = true;
      _errorText = null;
    });
    try {
      final picked = await DeviceFileOps.pickSpreadsheet();
      if (picked == null || !mounted) {
        setState(() => _loadingFile = false);
        return;
      }
      final rows = SpreadsheetCodec.parseSpreadsheet(picked.name, picked.bytes);
      setState(() {
        _selectedFileName = picked.name;
        _parsedRows = rows;
        _errorText = rows.isEmpty
            ? 'No data rows found in "${picked.name}". Include a header row + at least one data row.'
            : null;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _errorText = 'Failed to parse file: $e');
      }
    } finally {
      if (mounted) setState(() => _loadingFile = false);
    }
  }

  void _parsePastedCsv(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _parsedRows = const [];
        _selectedFileName = null;
        _errorText = null;
      });
      return;
    }
    try {
      final rows = SpreadsheetCodec.decodeCsv(utf8.encode(trimmed));
      setState(() {
        _selectedFileName = 'pasted_data.csv';
        _parsedRows = rows;
        _errorText = rows.isEmpty
            ? 'Need header row + at least one CSV data row.'
            : null;
      });
    } catch (e) {
      setState(() => _errorText = 'Invalid CSV text: $e');
    }
  }

  Future<void> _submitImport() async {
    if (_parsedRows.isEmpty) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final rows = _parsedRows
          .map((r) => Map<String, dynamic>.from(r))
          .toList();
      final int importedCount;
      switch (widget.entityType) {
        case ImportEntityType.products:
          importedCount =
              await ref.read(productRepositoryProvider).bulkImportProducts(rows);
          ref.invalidate(productsListProvider);
          ref.invalidate(productCategoriesProvider);
          ref.invalidate(productBrandsProvider);
          break;
        case ImportEntityType.customers:
          importedCount = await ref
              .read(customerRepositoryProvider)
              .bulkImportCustomers(rows);
          ref.invalidate(customersListProvider);
          ref.invalidate(customerDirectoryStatsProvider);
          break;
        case ImportEntityType.suppliers:
          importedCount = await ref
              .read(supplierRepositoryProvider)
              .bulkImportSuppliers(rows);
          ref.invalidate(suppliersListProvider);
          ref.invalidate(supplierDirectoryStatsProvider);
          break;
        case ImportEntityType.inventory:
          importedCount = await ref
              .read(inventoryRepositoryProvider)
              .bulkImportInventory(rows);
          ref.invalidate(stockListProvider);
          ref.invalidate(inventorySummaryProvider);
          ref.invalidate(productsListProvider);
          break;
      }

      if (!mounted) return;
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      final isQueued =
          widget.entityType == ImportEntityType.products ||
          widget.entityType == ImportEntityType.inventory;
      ToastService.success(
        isQueued
            ? 'Queued $importedCount ${widget.entityType.entityLabel.toLowerCase()} in background (batches of 100). You will receive a live notification and email with results.'
            : 'Successfully imported $importedCount ${widget.entityType.entityLabel.toLowerCase()}.',
      );
    } catch (e) {
      if (mounted) {
        setState(() => _errorText = 'Import failed: $e');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.upload_file_rounded, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(widget.entityType.title, style: AppTypography.h4),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Expected columns: ${widget.entityType.headers.join(', ')}',
              style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _downloadTemplate(asXlsx: true),
                  icon: const Icon(Icons.table_view_outlined, size: 16),
                  label: const Text('Template (.xlsx)'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _downloadTemplate(asXlsx: false),
                  icon: const Icon(Icons.description_outlined, size: 16),
                  label: const Text('Template (.csv)'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: _loadingFile || _submitting ? null : _pickFile,
                icon: _loadingFile
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.folder_open_rounded),
                label: Text(
                  _selectedFileName == null
                      ? 'Choose .xlsx or .csv File'
                      : 'Selected: $_selectedFileName',
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => setState(() => _showPasteBox = !_showPasteBox),
              icon: Icon(
                _showPasteBox ? Icons.expand_less : Icons.content_paste_rounded,
                size: 16,
              ),
              label: const Text('Or Paste CSV Data'),
            ),
            if (_showPasteBox) ...[
              TextField(
                controller: _csvPasteCtrl,
                maxLines: 4,
                onChanged: _parsePastedCsv,
                decoration: InputDecoration(
                  hintText:
                      '${widget.entityType.headers.join(',')}\n${widget.entityType.sampleRow.join(',')}',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.errorBg,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Text(
                  _errorText!,
                  style: AppTypography.bodySmall.copyWith(color: AppColors.error),
                ),
              ),
            ],
            if (_parsedRows.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primaryLighter,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                ),
                child: Text(
                  'Ready to import ${_parsedRows.length} row(s). First entry: ${_parsedRows.first.values.take(3).join(' · ')}',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed:
                    _parsedRows.isEmpty || _submitting ? null : _submitImport,
                icon: _submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.cloud_upload_rounded),
                label: Text(
                  _submitting
                      ? 'Importing...'
                      : 'Import ${_parsedRows.length} Row(s)',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
