import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_app/core/notifications/toast_service.dart';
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
import '../utils/excel_import_validator.dart';
import '../utils/spreadsheet_codec.dart';

enum ImportEntityType {
  products(
    title: 'Import Products (Excel / CSV)',
    entityLabel: 'Products',
    schema: ImportSchemaEntity.product,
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
      'have_tracking',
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
      'true',
    ],
  ),
  customers(
    title: 'Import Customers (Excel / CSV)',
    entityLabel: 'Customers',
    schema: ImportSchemaEntity.customer,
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
    schema: ImportSchemaEntity.supplier,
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
    schema: ImportSchemaEntity.inventory,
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
      'have_tracking',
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
      'true',
    ],
  );

  final String title;
  final String entityLabel;
  final ImportSchemaEntity schema;
  final List<String> headers;
  final List<String> sampleRow;

  const ImportEntityType({
    required this.title,
    required this.entityLabel,
    required this.schema,
    required this.headers,
    required this.sampleRow,
  });
}

/// Shared Excel / CSV bulk import sheet matching React `ExcelImportModal.tsx`
/// with live per-row / per-field validation, duplicate detection, error filtering,
/// inline row editing, error-row removal, and clear backend error reasons.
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
      useSafeArea: true,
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
  bool _errorsOnly = false;
  String? _selectedFileName;
  List<Map<String, String>> _parsedRows = const [];
  List<ImportRowError> _rowErrors = const [];
  List<String> _existingProductNames = const [];
  String? _errorText;

  bool get _checksDuplicates =>
      widget.entityType == ImportEntityType.inventory ||
      widget.entityType == ImportEntityType.products;

  @override
  void initState() {
    super.initState();
    if (_checksDuplicates) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadExistingNames());
    }
  }

  @override
  void dispose() {
    _csvPasteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadExistingNames() async {
    final nameSet = <String>{};
    try {
      final products = await ref.read(productRepositoryProvider).getProducts();
      for (final p in products) {
        final n = p.name.trim();
        if (n.isNotEmpty) nameSet.add(n);
      }
    } catch (_) {
      // Fall through to inventory stock lookup when product catalog lookup fails.
    }
    if (widget.entityType == ImportEntityType.inventory) {
      try {
        final stockItems = await ref
            .read(inventoryRepositoryProvider)
            .getStockItems();
        for (final s in stockItems) {
          final n = s.name.trim();
          if (n.isNotEmpty) nameSet.add(n);
        }
      } catch (_) {
        // Keep client-side validation active even if stock lookup fails.
      }
    }
    if (!mounted || nameSet.isEmpty) return;
    setState(() {
      _existingProductNames = nameSet.toList();
      if (_parsedRows.isNotEmpty) {
        _rowErrors = ExcelImportValidator.validateAllRows(
          _parsedRows,
          widget.entityType.schema,
          existingProductNames: _existingProductNames,
        );
      }
    });
  }

  void _revalidate(List<Map<String, String>> rows) {
    _rowErrors = ExcelImportValidator.validateAllRows(
      rows,
      widget.entityType.schema,
      existingProductNames: _existingProductNames,
    );
    if (_rowErrors.isEmpty && _errorsOnly) {
      _errorsOnly = false;
    }
  }

  Future<void> _downloadTemplate({required bool asXlsx}) async {
    final ext = asXlsx ? 'xlsx' : 'csv';
    final fileName =
        'inventq_${widget.entityType.entityLabel.toLowerCase().replaceAll(' ', '_')}_template.$ext';
    final bytes = asXlsx
        ? SpreadsheetCodec.encodeXlsx(
            widget.entityType.headers,
            [widget.entityType.sampleRow],
            sheetName: '${widget.entityType.entityLabel} Template',
          )
        : SpreadsheetCodec.encodeCsv(widget.entityType.headers, [
            widget.entityType.sampleRow,
          ]);

    try {
      await DeviceFileOps.shareBytes(
        fileName: fileName,
        bytes: bytes,
        mimeType: asXlsx
            ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
            : 'text/csv',
        subject: '${widget.entityType.entityLabel} Import Template',
      );
      if (mounted) ToastService.info('Template ready: $fileName');
    } catch (e) {
      if (mounted) ToastService.error('Could not share template: $e');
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
      final rawRows = SpreadsheetCodec.parseSpreadsheet(
        picked.name,
        picked.bytes,
      );
      final normalized = ExcelImportValidator.normalizeRows(
        rawRows,
        widget.entityType.schema,
      );
      setState(() {
        _selectedFileName = picked.name;
        _parsedRows = normalized;
        _errorsOnly = false;
        if (normalized.isEmpty) {
          _rowErrors = const [];
          _errorText =
              'No data rows found in "${picked.name}". Include a header row + at least one data row.';
        } else {
          _errorText = null;
          _revalidate(normalized);
        }
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _errorText =
              'Failed to parse file. Please use the provided sample template. (${ExcelImportValidator.extractErrorMessage(e)})',
        );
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
        _rowErrors = const [];
        _selectedFileName = null;
        _errorText = null;
        _errorsOnly = false;
      });
      return;
    }
    try {
      final rawRows = SpreadsheetCodec.decodeCsv(utf8.encode(trimmed));
      final normalized = ExcelImportValidator.normalizeRows(
        rawRows,
        widget.entityType.schema,
      );
      setState(() {
        _selectedFileName = 'pasted_data.csv';
        _parsedRows = normalized;
        if (normalized.isEmpty) {
          _rowErrors = const [];
          _errorText = 'Need header row + at least one CSV data row.';
        } else {
          _errorText = null;
          _revalidate(normalized);
        }
      });
    } catch (e) {
      setState(
        () => _errorText =
            'Invalid CSV text: ${ExcelImportValidator.extractErrorMessage(e)}',
      );
    }
  }

  void _deleteRow(String rowIndex) {
    setState(() {
      _parsedRows = _parsedRows
          .where((r) => r['_rowIndex'] != rowIndex)
          .toList();
      _revalidate(_parsedRows);
    });
  }

  void _removeErrorRows() {
    final errorIndices = _rowErrors.map((e) => '${e.rowIndex}').toSet();
    setState(() {
      _parsedRows = _parsedRows
          .where((r) => !errorIndices.contains(r['_rowIndex']))
          .toList();
      _revalidate(_parsedRows);
      _errorsOnly = false;
    });
  }

  Future<void> _editRow(Map<String, String> row) async {
    final columns = ExcelImportValidator.columnsFor(widget.entityType.schema);
    final updated = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _EditImportRowDialog(row: row, columns: columns),
    );
    if (updated == null || !mounted) return;
    setState(() {
      _parsedRows = _parsedRows
          .map((r) => r['_rowIndex'] == row['_rowIndex'] ? updated : r)
          .toList();
      _revalidate(_parsedRows);
    });
  }

  Future<void> _submitImport() async {
    if (_parsedRows.isEmpty || _submitting) return;
    final errors = ExcelImportValidator.validateAllRows(
      _parsedRows,
      widget.entityType.schema,
      existingProductNames: _existingProductNames,
    );
    if (errors.isNotEmpty) {
      setState(() {
        _rowErrors = errors;
        _errorsOnly = true;
        _errorText =
            'Fix or remove ${errors.length} row(s) with errors before importing.';
      });
      return;
    }

    var popped = false;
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
          importedCount = await ref
              .read(productRepositoryProvider)
              .bulkImportProducts(rows);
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
      FocusManager.instance.primaryFocus?.unfocus();
      if (Navigator.of(context).canPop()) {
        popped = true;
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
        final msg = ExcelImportValidator.extractErrorMessage(e);
        setState(() => _errorText = 'Import failed: $msg');
      }
    } finally {
      if (mounted && !popped) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final maxH = MediaQuery.of(context).size.height * 0.9;
    final errorByRow = <int, ImportRowError>{
      for (final e in _rowErrors) e.rowIndex: e,
    };
    final errorCount = _rowErrors.length;
    final validCount = _parsedRows.length - errorCount;
    final visibleRows = _errorsOnly
        ? _parsedRows.where((r) {
            final idx = int.tryParse(r['_rowIndex'] ?? '') ?? -1;
            return errorByRow.containsKey(idx);
          }).toList()
        : _parsedRows;

    final schemaColumns = ExcelImportValidator.columnsFor(
      widget.entityType.schema,
    );
    final hasCategoryUnit =
        widget.entityType == ImportEntityType.products ||
        widget.entityType == ImportEntityType.inventory;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // React ExcelImportModal header
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Icon(
                      Icons.table_chart_outlined,
                      color: AppColors.textSecondary,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Import ${widget.entityType.entityLabel}',
                          style: AppTypography.h4,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Bulk import from Excel spreadsheet',
                          style: AppTypography.caption.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // 4-step indicator matching React ExcelImportModal
              Container(
                padding: const EdgeInsets.only(bottom: 12),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: AppColors.borderLight),
                  ),
                ),
                child: _buildStepIndicator(
                  currentStep: _submitting
                      ? 3
                      : _parsedRows.isNotEmpty
                      ? 2
                      : (_showPasteBox || _loadingFile ? 1 : 0),
                ),
              ),
              const SizedBox(height: 12),

              // Template / Intro cards (hidden once rows are loaded into Preview)
              if (_parsedRows.isEmpty) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.borderLight),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.table_rows_outlined,
                            size: 15,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Required columns for ${widget.entityType.entityLabel}',
                              style: AppTypography.captionBold.copyWith(
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        childAspectRatio: 5.0,
                        mainAxisSpacing: 4,
                        crossAxisSpacing: 6,
                        children: [
                          for (final col in schemaColumns)
                            Row(
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: col.required
                                        ? AppColors.error
                                        : AppColors.border,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    col.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.caption.copyWith(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                                if (col.required)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.errorBg,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'REQ',
                                      style: TextStyle(
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.error,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          if (hasCategoryUnit) ...[
                            _matchColumnChip(
                              label: 'Category',
                              color: const Color(0xFF7C3AED),
                              bg: const Color(0xFFF5F3FF),
                            ),
                            _matchColumnChip(
                              label: 'Unit',
                              color: const Color(0xFF2563EB),
                              bg: const Color(0xFFEFF6FF),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (hasCategoryUnit) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F3FF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFDDD6FE)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.label_outline_rounded,
                          size: 15,
                          color: Color(0xFF7C3AED),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Smart Category & Unit Matching',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF5B21B6),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Add "Category" and "Unit" columns in your Excel. We automatically match them to your shop\'s categories and units.',
                                style: AppTypography.caption.copyWith(
                                  color: const Color(0xFF6D28D9),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 15,
                        color: Color(0xFFD97706),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Before you begin',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF92400E),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '• Download the sample template for the correct column structure\n'
                              '• Fill in your data starting from Row 2 (Row 1 = headers)\n'
                              '• Fields marked REQ must not be empty\n'
                              '• Boolean fields: use true or false',
                              style: AppTypography.caption.copyWith(
                                color: const Color(0xFFB45309),
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textPrimary,
                          side: const BorderSide(color: AppColors.border),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => _downloadTemplate(asXlsx: true),
                        icon: const Icon(Icons.download_outlined, size: 16),
                        label: const Text(
                          'Download Sample Template (.xlsx)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textSecondary,
                        side: const BorderSide(color: AppColors.border),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 11,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => _downloadTemplate(asXlsx: false),
                      icon: const Icon(Icons.description_outlined, size: 15),
                      label: const Text('.csv'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],

              // Upload dropzone matching React ExcelImportModal upload step
              InkWell(
                onTap: _loadingFile || _submitting ? null : _pickFile,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: _parsedRows.isEmpty ? 20 : 12,
                  ),
                  decoration: BoxDecoration(
                    color: _selectedFileName != null
                        ? AppColors.successBg.withValues(alpha: 0.45)
                        : AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _selectedFileName != null
                          ? AppColors.primary.withValues(alpha: 0.5)
                          : AppColors.border,
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_loadingFile)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Icon(
                            _selectedFileName != null
                                ? Icons.check_circle_outline
                                : Icons.upload_file_outlined,
                            size: 18,
                            color: _selectedFileName != null
                                ? AppColors.primary
                                : AppColors.textSecondary,
                          ),
                        ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedFileName == null
                                  ? 'Tap to upload spreadsheet'
                                  : 'Selected: $_selectedFileName',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodySmall.copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              _selectedFileName == null
                                  ? 'Supports .xlsx, .xls and .csv files'
                                  : 'Tap to change file',
                              style: AppTypography.caption.copyWith(
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _showPasteBox = !_showPasteBox),
                icon: Icon(
                  _showPasteBox
                      ? Icons.expand_less
                      : Icons.content_paste_rounded,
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
                    border: Border.all(
                      color: AppColors.error.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 16,
                        color: AppColors.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorText!,
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_parsedRows.isNotEmpty) ...[
                const SizedBox(height: 12),
                // Summary & filter bar matching React ExcelImportModal
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ChoiceChip(
                      label: Text('All (${_parsedRows.length})'),
                      selected: !_errorsOnly,
                      onSelected: (_) => setState(() => _errorsOnly = false),
                    ),
                    ChoiceChip(
                      label: Text('Errors Only ($errorCount)'),
                      selected: _errorsOnly,
                      onSelected: (_) => setState(() => _errorsOnly = true),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.successBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$validCount valid',
                        style: AppTypography.captionBold.copyWith(
                          color: AppColors.success,
                        ),
                      ),
                    ),
                    if (errorCount > 0) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.errorBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$errorCount errors',
                          style: AppTypography.captionBold.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.error,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: _removeErrorRows,
                        icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                        label: const Text('Remove Errors'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                // Scrollable preview cards with exact per-row error reasons
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: visibleRows.isEmpty
                      ? Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.successBg.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusSm,
                            ),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Center(
                            child: Text(
                              'No rows with errors remaining!',
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.success,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: visibleRows.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 6),
                          itemBuilder: (_, idx) {
                            final row = visibleRows[idx];
                            final rowIdxStr = row['_rowIndex'] ?? '${idx + 2}';
                            final rowIdx = int.tryParse(rowIdxStr) ?? -1;
                            final rowErr = errorByRow[rowIdx];
                            final hasErr = rowErr != null;
                            final displayName = (row['name'] ?? '').isNotEmpty
                                ? row['name']!
                                : 'Row #$rowIdxStr';

                            final subtitleParts = <String>[
                              if ((row['stocks'] ?? '').isNotEmpty)
                                'Qty: ${row['stocks']}',
                              if ((row['buy_price'] ?? '').isNotEmpty)
                                'Buy: ₹${row['buy_price']}',
                              if ((row['sell_price'] ?? '').isNotEmpty)
                                'Sell: ₹${row['sell_price']}',
                              if ((row['mrp'] ?? '').isNotEmpty)
                                'MRP: ₹${row['mrp']}',
                              if ((row['mobile_number'] ?? '').isNotEmpty)
                                row['mobile_number']!,
                              if ((row['category'] ?? '').isNotEmpty)
                                row['category']!,
                            ];

                            return InkWell(
                              onTap: () => _editRow(row),
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusSm,
                              ),
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: hasErr
                                      ? AppColors.errorBg.withValues(
                                          alpha: 0.45,
                                        )
                                      : AppColors.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusSm,
                                  ),
                                  border: Border.all(
                                    color: hasErr
                                        ? AppColors.error.withValues(alpha: 0.5)
                                        : AppColors.border,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          '#$rowIdxStr',
                                          style: AppTypography.captionBold
                                              .copyWith(
                                                color: AppColors.textMuted,
                                              ),
                                        ),
                                        const SizedBox(width: 6),
                                        Icon(
                                          hasErr
                                              ? Icons.warning_amber_rounded
                                              : Icons.check_circle_outline,
                                          size: 15,
                                          color: hasErr
                                              ? AppColors.error
                                              : AppColors.success,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            displayName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTypography.bodySmall
                                                .copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(),
                                          icon: const Icon(
                                            Icons.edit_outlined,
                                            size: 16,
                                            color: AppColors.textSecondary,
                                          ),
                                          tooltip: 'Edit Row',
                                          onPressed: () => _editRow(row),
                                        ),
                                        const SizedBox(width: 8),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(),
                                          icon: const Icon(
                                            Icons.delete_outline_rounded,
                                            size: 16,
                                            color: AppColors.error,
                                          ),
                                          tooltip: 'Remove Row',
                                          onPressed: () =>
                                              _deleteRow(rowIdxStr),
                                        ),
                                      ],
                                    ),
                                    if (subtitleParts.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        subtitleParts.join(' · '),
                                        style: AppTypography.caption.copyWith(
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                    if (hasErr) ...[
                                      const SizedBox(height: 6),
                                      ...rowErr.errors.values.map(
                                        (msg) => Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 2,
                                          ),
                                          child: Text(
                                            '• $msg',
                                            style: AppTypography.captionBold
                                                .copyWith(
                                                  color: AppColors.error,
                                                ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _parsedRows.isEmpty || _submitting
                      ? null
                      : _submitImport,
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
      ),
    );
  }

  Widget _buildStepIndicator({required int currentStep}) {
    const labels = ['Template', 'Upload', 'Preview', 'Done'];
    return Row(
      children: List.generate(labels.length * 2 - 1, (idx) {
        if (idx.isOdd) {
          final stepBefore = idx ~/ 2;
          return Expanded(
            child: Container(
              height: 1.5,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              color: stepBefore < currentStep
                  ? AppColors.primary
                  : AppColors.border,
            ),
          );
        }
        final stepIdx = idx ~/ 2;
        final done = stepIdx < currentStep;
        final active = stepIdx == currentStep;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: (done || active)
                    ? AppColors.primary
                    : AppColors.surfaceSubtle,
                border: Border.all(
                  color: (done || active)
                      ? AppColors.primary
                      : AppColors.border,
                ),
              ),
              child: Center(
                child: done
                    ? const Icon(Icons.check, size: 12, color: Colors.white)
                    : Text(
                        '${stepIdx + 1}',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: active ? Colors.white : AppColors.textMuted,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              labels[stepIdx],
              style: TextStyle(
                fontSize: 10,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active
                    ? AppColors.primaryDark
                    : (done ? AppColors.textSecondary : AppColors.textMuted),
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _matchColumnChip({
    required String label,
    required Color color,
    required Color bg,
  }) {
    return Row(
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.caption.copyWith(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            'MATCH',
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

class _EditImportRowDialog extends StatefulWidget {
  final Map<String, String> row;
  final List<ImportColumnDef> columns;

  const _EditImportRowDialog({required this.row, required this.columns});

  @override
  State<_EditImportRowDialog> createState() => _EditImportRowDialogState();
}

class _EditImportRowDialogState extends State<_EditImportRowDialog> {
  late final Map<String, TextEditingController> _controllers;

  @override
  void initState() {
    super.initState();
    _controllers = <String, TextEditingController>{
      for (final col in widget.columns)
        col.key: TextEditingController(text: widget.row[col.key] ?? ''),
    };
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rowIdx = widget.row['_rowIndex'] ?? '?';
    return AlertDialog(
      title: Text('Fix Row #$rowIdx'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: widget.columns.map((col) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  controller: _controllers[col.key],
                  keyboardType: col.type == ImportFieldType.number
                      ? const TextInputType.numberWithOptions(decimal: true)
                      : TextInputType.text,
                  decoration: InputDecoration(
                    labelText: col.required ? '${col.label} *' : col.label,
                    hintText: col.example.isNotEmpty ? col.example : null,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final next = Map<String, String>.from(widget.row);
            for (final col in widget.columns) {
              next[col.key] = _controllers[col.key]!.text.trim();
            }
            Navigator.pop(context, next);
          },
          child: const Text('Save Row'),
        ),
      ],
    );
  }
}
