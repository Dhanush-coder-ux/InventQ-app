import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_exception.dart';
import 'package:mobile_app/core/network/api_response_parser.dart';
import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:mobile_app/core/theme/app_colors.dart';
import 'package:mobile_app/core/theme/app_spacing.dart';
import 'package:mobile_app/core/theme/app_typography.dart';
import 'package:mobile_app/core/utils/device_file_ops.dart';
import 'package:mobile_app/core/utils/spreadsheet_codec.dart';
import 'package:mobile_app/features/auth/presentation/controllers/auth_controller.dart';

class _ExportFieldItem {
  final String key;
  final String label;

  const _ExportFieldItem({required this.key, required this.label});
}

const _batchPresets = <(String label, int start, int end)>[
  ('1 – 100', 1, 100),
  ('101 – 200', 101, 200),
  ('201 – 300', 201, 300),
  ('301 – 400', 301, 400),
];

/// Reusable export sheet matching React `BackendExportModal.tsx` usability:
/// - `GET  {servicePath}/export/fields`
/// - `POST {servicePath}/export` (background email export via Automation Service)
/// - Automatic on-device `.xlsx` / `.csv` download/share fallback via existing
///   `GET {servicePath}/shop/{shopId}` endpoint when the Automation Service
///   returns HTTP 503 (or when the user taps "Download File").
class BackendExportSheet extends ConsumerStatefulWidget {
  final String servicePath;
  final String title;
  final Map<String, dynamic> filters;
  final Future<List<Map<String, dynamic>>> Function(int start, int end)?
  localRowsLoader;

  /// Extracts a display value for an export column key from flat or nested
  /// InventQ backend JSON records (including `stock-movements` `_serialize`
  /// and projection payloads).
  static String cellValueForExport(Map<String, dynamic> row, String key) {
    dynamic val = row[key];
    if (val == null) {
      // Common field aliases across InventQ services
      const aliases = <String, List<String>>{
        'product_name': ['name'],
        'full_name': ['name'],
        'mobile_number': ['phone'],
        'phone': ['mobile_number'],
        'available_qty': ['qty', 'stock_qty', 'physical_qty'],
        'physical_qty': ['qty', 'available_qty'],
        'sell_price': ['offline_sell_price', 'selling_price'],
        'offline_sell_price': ['sell_price'],
        'gst_rate': ['gst_percent', 'gst'],
        'gst_percent': ['gst_rate', 'gst'],
        'category': ['category_name'],
        'brand': ['brand_name'],
        'unit': ['unit_name'],
        'supplier_name': ['vendor'],
        'customer_name': ['full_name', 'name'],
        'movement_type': ['source_type', 'type'],
        'quantity_change': ['change_qty', 'change_quantity'],
        'before_qty': ['before_quantity', 'stocks_before'],
        'after_qty': ['after_quantity', 'stocks_after'],
        'reference_type': ['source_type', 'type'],
        'reference_id': ['source_id', 'source_reference'],
        'notes': ['reason', 'description'],
        'reason': ['notes', 'description'],
      };
      for (final alt in aliases[key] ?? const <String>[]) {
        if (row[alt] != null) {
          val = row[alt];
          break;
        }
      }
    }
    if (val == null) {
      final product = row['product'];
      final movement = row['movement'];
      final source = row['source'];
      if (product is Map) {
        if (key == 'product_name') val = product['name'];
        if (key == 'product_id') val = product['id'];
      }
      if (val == null && movement is Map) {
        switch (key) {
          case 'quantity_change':
            val = movement['change_quantity'] ?? movement['change_qty'];
          case 'before_qty':
            val = movement['before_quantity'] ?? movement['before_qty'];
          case 'after_qty':
            val = movement['after_quantity'] ?? movement['after_qty'];
          case 'reason':
          case 'notes':
            val = movement['reason'] ?? movement['notes'];
          case 'created_at':
            val = movement['created_at'];
        }
      }
      if (val == null && source is Map) {
        switch (key) {
          case 'movement_type':
          case 'reference_type':
            val = source['type'];
          case 'reference_id':
            val = source['id'] ?? source['reference'];
        }
      }
    }
    if (val == null) return '';
    if (val is bool) return val ? 'Yes' : 'No';
    if (val is Map) {
      return '${val['name'] ?? val['full_address'] ?? val['value'] ?? ''}';
    }
    if (val is List) {
      return val.map((e) => '$e').join(', ');
    }
    return '$val';
  }

  const BackendExportSheet({
    super.key,
    required this.servicePath,
    required this.title,
    this.filters = const {},
    this.localRowsLoader,
  });

  static Future<void> show(
    BuildContext context, {
    required String servicePath,
    required String title,
    Map<String, dynamic> filters = const {},
    Future<List<Map<String, dynamic>>> Function(int start, int end)?
    localRowsLoader,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => BackendExportSheet(
        servicePath: servicePath,
        title: title,
        filters: filters,
        localRowsLoader: localRowsLoader,
      ),
    );
  }

  @override
  ConsumerState<BackendExportSheet> createState() => _BackendExportSheetState();
}

class _BackendExportSheetState extends ConsumerState<BackendExportSheet> {
  List<_ExportFieldItem> _fields = const [];
  final Set<String> _selectedKeys = <String>{};
  int _maxBatchSize = 100;
  String _format = 'xlsx';
  final _startCtrl = TextEditingController(text: '1');
  final _endCtrl = TextEditingController(text: '100');
  final _emailCtrl = TextEditingController();
  bool _loadingFields = true;
  bool _submitting = false;
  bool _downloadingLocal = false;
  bool _is503Error = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final userEmail = ref.read(authControllerProvider).user?.email ?? '';
    _emailCtrl.text = userEmail;
    _loadFields();
  }

  @override
  void dispose() {
    _startCtrl.dispose();
    _endCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  int get _start => int.tryParse(_startCtrl.text.trim()) ?? 1;
  int get _end => int.tryParse(_endCtrl.text.trim()) ?? _maxBatchSize;
  int get _batchCount => _end >= _start ? (_end - _start + 1) : 0;
  bool get _isRangeValid =>
      _start >= 1 && _end >= _start && _batchCount <= _maxBatchSize;

  Future<void> _loadFields() async {
    setState(() {
      _loadingFields = true;
      _errorText = null;
      _is503Error = false;
    });
    try {
      final api = ref.read(apiClientProvider);
      final raw = await api.get('${widget.servicePath}/export/fields');
      final map =
          ApiResponseParser.extractMap(raw) ?? const <String, dynamic>{};
      final maxBatch = int.tryParse('${map['max_batch_size'] ?? 100}') ?? 100;
      final rawFields = map['fields'];
      final parsed = <_ExportFieldItem>[];
      if (rawFields is List) {
        for (final entry in rawFields) {
          if (entry is Map) {
            final key = '${entry['key'] ?? ''}'.trim();
            final label = '${entry['label'] ?? key}'.trim();
            if (key.isNotEmpty) {
              parsed.add(_ExportFieldItem(key: key, label: label));
            }
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _maxBatchSize = maxBatch;
        _fields = parsed;
        _selectedKeys
          ..clear()
          ..addAll(parsed.map((e) => e.key));
        _endCtrl.text = '$maxBatch';
        _loadingFields = false;
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiException && e.message.trim().isNotEmpty
          ? e.message.trim()
          : 'Could not load export fields: $e';
      setState(() {
        _loadingFields = false;
        _errorText = msg;
      });
    }
  }

  String _cellValue(Map<String, dynamic> row, String key) =>
      BackendExportSheet.cellValueForExport(row, key);

  Future<void> _exportLocally() async {
    final shopId = ref.read(activeShopIdProvider)?.trim() ?? '';
    if (shopId.isEmpty) {
      setState(() => _errorText = 'Select an active shop first.');
      return;
    }
    if (_selectedKeys.isEmpty) {
      setState(() => _errorText = 'Select at least one field to export.');
      return;
    }
    if (!_isRangeValid) {
      setState(
        () => _errorText =
            'Range must be between 1 and $_maxBatchSize records per export (e.g. 1–100).',
      );
      return;
    }

    var popped = false;
    setState(() {
      _downloadingLocal = true;
      _errorText = null;
    });
    try {
      final List<Map<String, dynamic>> rawRows;
      if (widget.localRowsLoader != null) {
        rawRows = await widget.localRowsLoader!(_start, _end);
      } else {
        final api = ref.read(apiClientProvider);
        final listPath = '${widget.servicePath}/shop/$shopId';
        final raw = await api.get(
          listPath,
          queryParameters: <String, dynamic>{
            'limit': _batchCount,
            'offset': _start - 1,
            ...widget.filters,
          },
        );
        rawRows = ApiResponseParser.extractList(raw);
      }

      if (rawRows.isEmpty) {
        if (!mounted) return;
        setState(() => _errorText = 'No records found in range $_start–$_end.');
        return;
      }

      final chosenFields = _fields
          .where((f) => _selectedKeys.contains(f.key))
          .toList();
      final headers = chosenFields.map((f) => f.label).toList();
      final dataRows = rawRows
          .map(
            (row) => chosenFields.map((f) => _cellValue(row, f.key)).toList(),
          )
          .toList();

      final safeSlug = widget.servicePath
          .replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      final fileName =
          'inventq_${safeSlug}_${_start}_to_${_start + rawRows.length - 1}.$_format';
      final bytes = _format == 'xlsx'
          ? SpreadsheetCodec.encodeXlsx(
              headers,
              dataRows,
              sheetName: safeSlug.isEmpty ? 'Export' : safeSlug,
            )
          : SpreadsheetCodec.encodeCsv(headers, dataRows);

      await DeviceFileOps.shareBytes(
        fileName: fileName,
        bytes: bytes,
        mimeType: _format == 'xlsx'
            ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
            : 'text/csv',
        subject: widget.title,
      );

      if (!mounted) return;
      FocusManager.instance.primaryFocus?.unfocus();
      if (Navigator.of(context).canPop()) {
        popped = true;
        Navigator.of(context).pop();
      }
      ToastService.success('Exported ${rawRows.length} record(s) to $fileName');
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiException && e.message.trim().isNotEmpty
          ? e.message.trim()
          : 'Direct export failed: $e';
      setState(() => _errorText = msg);
    } finally {
      if (mounted && !popped) setState(() => _downloadingLocal = false);
    }
  }

  Future<void> _submit() async {
    final shopId = ref.read(activeShopIdProvider)?.trim() ?? '';
    if (shopId.isEmpty) {
      setState(() => _errorText = 'Select an active shop first.');
      return;
    }
    if (_selectedKeys.isEmpty) {
      setState(() => _errorText = 'Select at least one field to export.');
      return;
    }
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _errorText = 'Enter a valid recipient email address.');
      return;
    }
    if (!_isRangeValid) {
      setState(
        () => _errorText =
            'Range must be between 1 and $_maxBatchSize records per export (e.g. 1–100, 101–200).',
      );
      return;
    }

    var popped = false;
    setState(() {
      _submitting = true;
      _errorText = null;
      _is503Error = false;
    });
    try {
      final api = ref.read(apiClientProvider);
      await api.post(
        '${widget.servicePath}/export',
        queryParameters: {'shop_id': shopId},
        data: <String, dynamic>{
          'shop_id': shopId,
          'fields': _fields
              .map((f) => f.key)
              .where(_selectedKeys.contains)
              .toList(),
          'start': _start,
          'end': _end,
          'format': _format,
          'recipient_email': email,
          'filters': widget.filters,
        },
        options: Options(headers: {'x-user-email': email}),
      );
      if (!mounted) return;
      FocusManager.instance.primaryFocus?.unfocus();
      if (Navigator.of(context).canPop()) {
        popped = true;
        Navigator.of(context).pop();
      }
      ToastService.success(
        'Export queued ($_format, rows $_start–$_end). File will be emailed to $email.',
      );
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.statusCode == 503) {
        setState(() {
          _is503Error = true;
          _errorText =
              'Email export service is temporarily unavailable (503). Tap "Download File Directly" below to export the $_format file right away.';
        });
      } else {
        final msg = e is ApiException && e.message.trim().isNotEmpty
            ? e.message.trim()
            : 'Export failed: $e';
        setState(() {
          _is503Error = false;
          _errorText = msg;
        });
      }
    } finally {
      if (mounted && !popped) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final busy = _loadingFields || _submitting || _downloadingLocal;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.primaryLighter,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.download_rounded,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title, style: AppTypography.h4),
                        Text(
                          'Runs in background & emails up to $_maxBatchSize records per batch',
                          style: AppTypography.caption.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: busy ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              if (_errorText != null) ...[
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _errorText!,
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                      if (_is503Error) ...[
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                            ),
                            onPressed: busy ? null : _exportLocally,
                            icon: _downloadingLocal
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.file_download_outlined,
                                    size: 16,
                                  ),
                            label: Text(
                              _downloadingLocal
                                  ? 'Generating File...'
                                  : 'Download File Directly (.${_format.toUpperCase()})',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Format selector (matching React BackendExportModal)
              Text('FILE FORMAT', style: AppTypography.label),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _formatCard(
                      value: 'xlsx',
                      icon: Icons.table_view_rounded,
                      title: 'Excel (.xlsx)',
                      subtitle: 'Formatted spreadsheet',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _formatCard(
                      value: 'csv',
                      icon: Icons.description_outlined,
                      title: 'CSV (.csv)',
                      subtitle: 'Lightweight plain text',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Record Range + Batch Presets (matching React BackendExportModal)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'RECORD RANGE (MAX $_maxBatchSize)',
                      style: AppTypography.label,
                    ),
                  ),
                  Text(
                    _isRangeValid
                        ? '$_batchCount record(s)'
                        : 'Max $_maxBatchSize records',
                    style: AppTypography.captionBold.copyWith(
                      color: _isRangeValid
                          ? AppColors.success
                          : AppColors.error,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _batchPresets.map((preset) {
                  final active = _start == preset.$2 && _end == preset.$3;
                  return ChoiceChip(
                    label: Text(preset.$1),
                    selected: active,
                    onSelected: (_) => setState(() {
                      _startCtrl.text = '${preset.$2}';
                      _endCtrl.text = '${preset.$3}';
                    }),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _startCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Start Row',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _endCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'End Row (max $_maxBatchSize)',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Recipient Email *',
                  hintText: 'you@company.com',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 14),

              // Fields selector
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'SELECT FIELDS (${_selectedKeys.length}/${_fields.length})',
                      style: AppTypography.label,
                    ),
                  ),
                  TextButton(
                    onPressed: _loadingFields
                        ? null
                        : () => setState(() {
                            if (_selectedKeys.length == _fields.length) {
                              _selectedKeys.clear();
                            } else {
                              _selectedKeys
                                ..clear()
                                ..addAll(_fields.map((f) => f.key));
                            }
                          }),
                    child: Text(
                      _selectedKeys.length == _fields.length &&
                              _fields.isNotEmpty
                          ? 'Deselect All'
                          : 'Select All',
                    ),
                  ),
                ],
              ),
              if (_loadingFields)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Loading fields...',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Container(
                  constraints: const BoxConstraints(maxHeight: 200),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: GridView.builder(
                    shrinkWrap: true,
                    itemCount: _fields.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 6,
                          childAspectRatio: 3.4,
                        ),
                    itemBuilder: (_, idx) {
                      final f = _fields[idx];
                      final checked = _selectedKeys.contains(f.key);
                      return InkWell(
                        onTap: () => setState(() {
                          if (checked) {
                            _selectedKeys.remove(f.key);
                          } else {
                            _selectedKeys.add(f.key);
                          }
                        }),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: checked ? Colors.white : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: checked
                                  ? AppColors.primary.withValues(alpha: 0.45)
                                  : Colors.transparent,
                            ),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: Checkbox(
                                  value: checked,
                                  activeColor: AppColors.primary,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  visualDensity: VisualDensity.compact,
                                  onChanged: (v) => setState(() {
                                    if (v == true) {
                                      _selectedKeys.add(f.key);
                                    } else {
                                      _selectedKeys.remove(f.key);
                                    }
                                  }),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  f.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.caption.copyWith(
                                    color: checked
                                        ? AppColors.textPrimary
                                        : AppColors.textSecondary,
                                    fontWeight: checked
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: AppSpacing.md),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.infoBg,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  border: Border.all(
                    color: AppColors.info.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.mail_outline_rounded,
                      size: 16,
                      color: AppColors.info,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Email export runs in the background. You can also download/share the file directly on your device.',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // Actions row: Download Directly | Export to Email
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed:
                          busy ||
                              _fields.isEmpty ||
                              _selectedKeys.isEmpty ||
                              !_isRangeValid
                          ? null
                          : _exportLocally,
                      icon: _downloadingLocal
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.download_outlined, size: 16),
                      label: const Text('Save File'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                      ),
                      onPressed:
                          busy ||
                              _fields.isEmpty ||
                              _selectedKeys.isEmpty ||
                              !_isRangeValid
                          ? null
                          : _submit,
                      icon: _submitting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 16),
                      label: Text(
                        _submitting ? 'Queueing...' : 'Export to Email',
                      ),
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

  Widget _formatCard({
    required String value,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final active = _format == value;
    return InkWell(
      onTap: () => setState(() => _format = value),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: active ? AppColors.successBg : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: active ? AppColors.primary : AppColors.textMuted,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.captionBold.copyWith(
                      color: active
                          ? AppColors.primaryDark
                          : AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption.copyWith(
                      fontSize: 10,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (active)
              const Icon(
                Icons.check_circle_rounded,
                size: 15,
                color: AppColors.primary,
              ),
          ],
        ),
      ),
    );
  }
}
