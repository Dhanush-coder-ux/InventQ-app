import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_app/core/network/api_client.dart';
import 'package:mobile_app/core/network/api_response_parser.dart';
import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:mobile_app/core/theme/app_colors.dart';
import 'package:mobile_app/core/theme/app_spacing.dart';
import 'package:mobile_app/core/theme/app_typography.dart';
import 'package:mobile_app/features/auth/presentation/controllers/auth_controller.dart';

class _ExportFieldItem {
  final String key;
  final String label;

  const _ExportFieldItem({required this.key, required this.label});
}

/// Reusable background email export sheet integrated with all 8 InventQ
/// backend export endpoints:
/// - `GET  {servicePath}/export/fields`
/// - `POST {servicePath}/export` (202 Accepted -> queued via Automation Service)
class BackendExportSheet extends ConsumerStatefulWidget {
  final String servicePath;
  final String title;
  final Map<String, dynamic> filters;

  const BackendExportSheet({
    super.key,
    required this.servicePath,
    required this.title,
    this.filters = const {},
  });

  static Future<void> show(
    BuildContext context, {
    required String servicePath,
    required String title,
    Map<String, dynamic> filters = const {},
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => BackendExportSheet(
        servicePath: servicePath,
        title: title,
        filters: filters,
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

  Future<void> _loadFields() async {
    setState(() {
      _loadingFields = true;
      _errorText = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      final raw = await api.get('${widget.servicePath}/export/fields');
      final map = ApiResponseParser.extractMap(raw) ?? const <String, dynamic>{};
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
      setState(() {
        _loadingFields = false;
        _errorText = 'Could not load export fields: $e';
      });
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
    final start = int.tryParse(_startCtrl.text.trim()) ?? 1;
    final end = int.tryParse(_endCtrl.text.trim()) ?? _maxBatchSize;
    if (start < 1 || end < start) {
      setState(() => _errorText = 'Range end must be greater than or equal to start.');
      return;
    }
    if ((end - start + 1) > _maxBatchSize) {
      setState(
        () => _errorText = 'Maximum export range is $_maxBatchSize records per request.',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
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
          'start': start,
          'end': end,
          'format': _format,
          'recipient_email': email,
          'filters': widget.filters,
        },
        options: Options(headers: {'x-user-email': email}),
      );
      if (!mounted) return;
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      ToastService.success(
        'Export queued ($_format, rows $start–$end). File will be emailed to $email.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = 'Export failed: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.download_rounded, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(child: Text(widget.title, style: AppTypography.h4)),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Runs in the background and emails the exported file (max $_maxBatchSize rows per batch).',
                style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: AppSpacing.md),
              if (_errorText != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.errorBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _errorText!,
                    style: AppTypography.bodySmall.copyWith(color: AppColors.error),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Text('Format', style: AppTypography.label),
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
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _startCtrl,
                      keyboardType: TextInputType.number,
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
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Columns (${_selectedKeys.length}/${_fields.length})',
                      style: AppTypography.label,
                    ),
                  ),
                  TextButton(
                    onPressed: _loadingFields
                        ? null
                        : () => setState(() {
                              _selectedKeys
                                ..clear()
                                ..addAll(_fields.map((f) => f.key));
                            }),
                    child: const Text('All'),
                  ),
                  TextButton(
                    onPressed: _loadingFields
                        ? null
                        : () => setState(_selectedKeys.clear),
                    child: const Text('Clear'),
                  ),
                ],
              ),
              if (_loadingFields)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _fields.map((f) {
                    final selected = _selectedKeys.contains(f.key);
                    return FilterChip(
                      label: Text(f.label),
                      selected: selected,
                      onSelected: (v) {
                        setState(() {
                          if (v) {
                            _selectedKeys.add(f.key);
                          } else {
                            _selectedKeys.remove(f.key);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: (_loadingFields || _submitting) ? null : _submit,
                  icon: _submitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_rounded),
                  label: Text(_submitting ? 'Queuing Export...' : 'Queue Email Export'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
