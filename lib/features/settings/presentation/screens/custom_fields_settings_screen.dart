import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../customers/data/providers/customer_providers.dart';
import '../../../purchases/data/providers/purchase_providers.dart';
import '../../../suppliers/data/providers/supplier_providers.dart';
import '../../data/models/settings_model.dart';
import '../../data/providers/settings_providers.dart';

class CustomFieldsSettingsScreen extends ConsumerStatefulWidget {
  const CustomFieldsSettingsScreen({super.key});

  @override
  ConsumerState<CustomFieldsSettingsScreen> createState() =>
      _CustomFieldsSettingsScreenState();
}

class _CustomFieldsSettingsScreenState
    extends ConsumerState<CustomFieldsSettingsScreen> {
  CustomFieldScope _scope = CustomFieldScope.product;
  String _search = '';
  String _filterType = 'ALL';
  String _filterCategory = 'ALL';
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  String? _error;
  List<CustomFieldDefinition> _fields = const [];
  int _requestToken = 0;
  String? _activeRequestKey;

  @override
  void initState() {
    super.initState();
    _loadFields(force: true);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _currentRequestKey() {
    final cat = _scope == CustomFieldScope.product ? _filterCategory : 'NONE';
    return '${_scope.name}|$cat|$_filterType|${_search.trim()}';
  }

  String _friendlyLoadError(Object error) {
    if (error is NetworkUnavailableException) {
      return 'Unable to reach the server. Check your internet connection and tap Retry.';
    }
    if (error is UnauthorizedException) {
      return 'Your session expired. Please sign in again to load custom fields.';
    }
    if (error is SubscriptionExpiredException) {
      return error.userMessage;
    }
    if (error is ValidationException ||
        (error is ApiException && error.statusCode == 422)) {
      return 'Could not validate the custom fields request. Please tap Retry.';
    }
    if (error is ApiException && error.statusCode != null && error.statusCode! >= 500) {
      return 'Server error while loading custom fields. Please try again shortly.';
    }
    return 'Something went wrong while loading custom fields. Please tap Retry.';
  }

  String _friendlyMutationError(Object error) {
    if (error is ArgumentError) {
      return (error.message ?? error.toString()).toString();
    }
    if (error is StateError) {
      return error.message;
    }
    if (error is ValidationException || error is ConflictException) {
      return (error as ApiException).userMessage;
    }
    if (error is ApiException) {
      return error.statusCode != null && error.statusCode! >= 500
          ? 'Server error while saving changes. Please try again.'
          : 'Could not complete the operation. Please check your input and retry.';
    }
    return 'Operation failed. Please try again.';
  }

  void _invalidateModuleFormProviders() {
    ref.read(settingsDataVersionProvider.notifier).state++;
    switch (_scope) {
      case CustomFieldScope.product:
        break;
      case CustomFieldScope.purchase:
        ref.invalidate(purchaseCustomFieldsProvider);
      case CustomFieldScope.supplier:
        ref.invalidate(supplierCustomFieldDefinitionsProvider);
      case CustomFieldScope.customer:
        ref.invalidate(customFieldDefinitionsProvider);
    }
  }

  Future<void> _loadFields({bool force = false}) async {
    final reqKey = _currentRequestKey();
    if (!force && _loading && _activeRequestKey == reqKey) {
      return;
    }
    final token = ++_requestToken;
    _activeRequestKey = reqKey;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ref.read(settingsRepositoryProvider).getCustomFields(
            _scope,
            categoryId: _scope == CustomFieldScope.product ? _filterCategory : null,
            search: _search,
            fieldType: _filterType,
          );
      if (!mounted || token != _requestToken) return;
      setState(() {
        _fields = list;
        _loading = false;
        _activeRequestKey = null;
      });
    } catch (e, st) {
      developer.log(
        'Error loading custom fields ($_scope, $_filterType, $_filterCategory)',
        name: 'CustomFieldsSettingsScreen',
        error: e,
        stackTrace: st,
      );
      if (!mounted || token != _requestToken) return;
      setState(() {
        _error = _friendlyLoadError(e);
        _loading = false;
        _activeRequestKey = null;
      });
    }
  }

  Future<void> _openEditor([CustomFieldDefinition? existing]) async {
    final cats = ref.read(categoryItemsProvider).valueOrNull ?? const [];
    final saved = await AppBottomSheet.show<CustomFieldDefinition>(
      context: context,
      title: existing == null ? 'Add Custom Field' : 'Edit Custom Field',
      child: _CustomFieldEditorSheet(
        scope: _scope,
        existing: existing,
        categories: cats,
      ),
    );
    if (saved == null || !mounted) return;
    _invalidateModuleFormProviders();
    await _loadFields(force: true);
  }

  Future<void> _confirmDelete(CustomFieldDefinition field) async {
    final hasUsage = field.isInUse;
    final usageCount = field.usageCount > 0 ? field.usageCount : (field.hasValues ? 1 : 0);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(hasUsage ? 'Cascade Delete Custom Field?' : 'Delete Custom Field?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${field.labelName} (${field.fieldName}) · ${_scope.label}',
              style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            if (hasUsage)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.errorBg,
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                ),
                child: Text(
                  'Warning: Used in $usageCount record(s). Deleting it will permanently remove this field and all of its saved values across all records. This cannot be undone.',
                  style: AppTypography.caption.copyWith(color: AppColors.error),
                ),
              )
            else
              Text(
                'Permanently remove "${field.labelName}" from ${_scope.label}?',
                style: AppTypography.bodySmall,
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: Text(hasUsage ? 'Permanently Delete' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref
          .read(settingsRepositoryProvider)
          .deleteCustomField(_scope, field.id);
      if (!mounted) return;
      _invalidateModuleFormProviders();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            hasUsage
                ? 'Custom field and saved values across $usageCount record(s) deleted.'
                : 'Custom field deleted.',
          ),
          backgroundColor: AppColors.success,
        ),
      );
      await _loadFields(force: true);
    } catch (e, st) {
      developer.log(
        'Error deleting custom field ${field.id}',
        name: 'CustomFieldsSettingsScreen',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_friendlyMutationError(e)),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoryItemsProvider).valueOrNull ?? const [];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Custom Fields')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add),
        label: const Text('Add Field'),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: CustomFieldScope.values.map((s) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(s.label),
                      selected: _scope == s,
                      onSelected: (_) {
                        if (_scope == s && _error == null) return;
                        setState(() {
                          _scope = s;
                          _filterCategory = 'ALL';
                        });
                        _loadFields(force: true);
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: AppSearchBar(
                controller: _searchCtrl,
                hint: 'Search fields by label or snake_case key...',
                onChanged: (v) {
                  if (_search == v) return;
                  _search = v;
                  _loadFields(force: true);
                },
                onClear: () {
                  if (_search.isEmpty && _searchCtrl.text.isEmpty) return;
                  _searchCtrl.clear();
                  _search = '';
                  _loadFields(force: true);
                },
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  for (final t in const [
                    ('ALL', 'All Types'),
                    ('text', 'Text'),
                    ('number', 'Number'),
                    ('boolean', 'Toggle'),
                    ('select', 'Dropdown'),
                    ('date', 'Date'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(t.$2),
                        selected: _filterType == t.$1,
                        onSelected: (_) {
                          if (_filterType == t.$1 && _error == null) return;
                          setState(() => _filterType = t.$1);
                          _loadFields(force: true);
                        },
                      ),
                    ),
                ],
              ),
            ),
            if (_scope == CustomFieldScope.product && categories.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                child: DropdownButtonFormField<String>(
                  initialValue: (_filterCategory == 'ALL' ||
                          _filterCategory == 'global' ||
                          categories.any((c) => c.id == _filterCategory))
                      ? _filterCategory
                      : 'ALL',
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Category Scope',
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: 'ALL',
                      child: Text('All Categories', overflow: TextOverflow.ellipsis),
                    ),
                    const DropdownMenuItem(
                      value: 'global',
                      child: Text('Global (All Products)', overflow: TextOverflow.ellipsis),
                    ),
                    ...categories.map(
                      (c) => DropdownMenuItem(
                        value: c.id,
                        child: Text(c.name, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    if (v == null || v == _filterCategory) return;
                    setState(() => _filterCategory = v);
                    _loadFields(force: true);
                  },
                ),
              ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? AppEmptyState(
                          icon: Icons.error_outline,
                          title: 'Could not load custom fields',
                          description: _error!,
                          actionText: 'Retry',
                          onActionPressed: () => _loadFields(force: true),
                        )
                      : _fields.isEmpty
                          ? AppEmptyState(
                              icon: Icons.tune_rounded,
                              title: 'No custom fields yet',
                              description: (_search.trim().isNotEmpty ||
                                      _filterType != 'ALL' ||
                                      _filterCategory != 'ALL')
                                  ? 'No custom fields match the active search or filters.'
                                  : 'Tap Add Field to define attributes for this module.',
                              actionText: (_search.trim().isNotEmpty ||
                                      _filterType != 'ALL' ||
                                      _filterCategory != 'ALL')
                                  ? 'Reset Filters'
                                  : null,
                              onActionPressed: (_search.trim().isNotEmpty ||
                                      _filterType != 'ALL' ||
                                      _filterCategory != 'ALL')
                                  ? () {
                                      setState(() {
                                        _searchCtrl.clear();
                                        _search = '';
                                        _filterType = 'ALL';
                                        _filterCategory = 'ALL';
                                      });
                                      _loadFields(force: true);
                                    }
                                  : null,
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                              itemCount: _fields.length,
                              itemBuilder: (_, i) {
                                final f = _fields[i];
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                                  child: AppCard(
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 4,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  Text(
                                                    f.labelName,
                                                    style: AppTypography.h4,
                                                  ),
                                                  AppBadge(
                                                    label: f.type.toUpperCase(),
                                                    type: AppBadgeType.info,
                                                    showDot: false,
                                                  ),
                                                  if (f.required)
                                                    const AppBadge(
                                                      label: 'Required',
                                                      type: AppBadgeType.warning,
                                                      showDot: false,
                                                    ),
                                                  if (f.isInUse)
                                                    AppBadge(
                                                      label: f.usageCount > 0
                                                          ? '${f.usageCount} in use'
                                                          : 'In Use',
                                                      type: AppBadgeType.success,
                                                      showDot: false,
                                                    ),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                'Key: ${f.fieldName}${f.options.isNotEmpty ? ' · Options: ${f.options.join(", ")}' : ''}',
                                                style: AppTypography.monoSmall,
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.edit_outlined, size: 19),
                                          onPressed: () => _openEditor(f),
                                        ),
                                        IconButton(
                                          icon: Icon(
                                            Icons.delete_outline,
                                            size: 19,
                                            color: f.isInUse
                                                ? AppColors.textMuted
                                                : AppColors.error,
                                          ),
                                          onPressed: () => _confirmDelete(f),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomFieldEditorSheet extends ConsumerStatefulWidget {
  final CustomFieldScope scope;
  final CustomFieldDefinition? existing;
  final List<CatalogCategoryItem> categories;

  const _CustomFieldEditorSheet({
    required this.scope,
    this.existing,
    required this.categories,
  });

  @override
  ConsumerState<_CustomFieldEditorSheet> createState() =>
      _CustomFieldEditorSheetState();
}

class _CustomFieldEditorSheetState
    extends ConsumerState<_CustomFieldEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelCtrl;
  late final TextEditingController _keyCtrl;
  late final TextEditingController _optionsCtrl;
  late final TextEditingController _defaultCtrl;
  late String _type;
  String? _categoryId;
  bool _required = false;
  bool _visibleOnline = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _labelCtrl = TextEditingController(text: e?.labelName ?? '');
    _keyCtrl = TextEditingController(text: e?.fieldName ?? '');
    _optionsCtrl = TextEditingController(text: e?.options.join(', ') ?? '');
    _defaultCtrl = TextEditingController(text: e?.defaultValue ?? '');
    _type = e?.type ?? 'text';
    _categoryId = e?.categoryId;
    _required = e?.required ?? false;
    _visibleOnline = e?.visibleOnline ?? true;
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _keyCtrl.dispose();
    _optionsCtrl.dispose();
    _defaultCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final opts = _optionsCtrl.text
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      final repo = ref.read(settingsRepositoryProvider);
      final def = CustomFieldDefinition(
        id: widget.existing?.id ?? '',
        fieldName: _keyCtrl.text.trim().isEmpty
            ? CustomFieldDefinition.toSnakeCase(_labelCtrl.text)
            : _keyCtrl.text.trim(),
        labelName: _labelCtrl.text.trim(),
        type: _type,
        categoryId: _categoryId,
        required: _required,
        visibleOnline: _visibleOnline,
        hasValues: widget.existing?.hasValues ?? false,
        usageCount: widget.existing?.usageCount ?? 0,
        options: opts,
        defaultValue: _defaultCtrl.text.trim(),
      );
      final res = widget.existing == null
          ? await repo.createCustomField(widget.scope, def)
          : await repo.updateCustomField(widget.scope, def);
      if (!mounted) return;
      Navigator.of(context).pop(res);
    } catch (e, st) {
      developer.log(
        'Error saving custom field in ${widget.scope.name}',
        name: 'CustomFieldsSettingsScreen',
        error: e,
        stackTrace: st,
      );
      if (!mounted) return;
      final msg = e is ArgumentError
          ? (e.message ?? e.toString()).toString()
          : (e is ApiException
                ? (e.statusCode == 409 || e.statusCode == 422
                      ? e.userMessage
                      : 'Could not save custom field. Please try again.')
                : 'Could not save custom field. Please try again.');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: AppColors.error),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final typeLocked = isEdit && widget.existing!.isInUse;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTextField(
                label: 'Display Label *',
                hint: 'e.g. Warranty Months',
                controller: _labelCtrl,
                onChanged: isEdit
                    ? null
                    : (v) {
                        _keyCtrl.text = CustomFieldDefinition.toSnakeCase(v);
                      },
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Label is required' : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                controller: _keyCtrl,
                enabled: !isEdit,
                decoration: const InputDecoration(
                  labelText: 'Field Key (snake_case)',
                  helperText: 'Auto-generated on create; locked once created',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                initialValue: _type,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Field Type',
                  helperText: typeLocked
                      ? 'Field type is locked because existing records use it'
                      : null,
                ),
                items: const [
                  DropdownMenuItem(value: 'text', child: Text('Text')),
                  DropdownMenuItem(value: 'number', child: Text('Number')),
                  DropdownMenuItem(value: 'boolean', child: Text('Yes / No Toggle')),
                  DropdownMenuItem(value: 'select', child: Text('Dropdown Options')),
                  DropdownMenuItem(value: 'date', child: Text('Date')),
                ],
                onChanged: typeLocked
                    ? null
                    : (v) => setState(() => _type = v ?? 'text'),
              ),
              if (_type == 'select') ...[
                const SizedBox(height: AppSpacing.sm),
                AppTextField(
                  label: 'Dropdown Options (comma-separated) *',
                  hint: 'Small, Medium, Large',
                  controller: _optionsCtrl,
                  validator: (v) {
                    if (_type != 'select') return null;
                    final parts = (v ?? '')
                        .split(',')
                        .map((s) => s.trim())
                        .where((s) => s.isNotEmpty)
                        .toList();
                    if (parts.isEmpty) return 'At least 1 option required';
                    return null;
                  },
                ),
              ],
              if (widget.scope == CustomFieldScope.product &&
                  widget.categories.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String?>(
                  initialValue: _categoryId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Apply to Category'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Global (All Categories)', overflow: TextOverflow.ellipsis),
                    ),
                    ...widget.categories.map(
                      (c) => DropdownMenuItem<String?>(
                        value: c.id,
                        child: Text(c.name, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              AppTextField(
                label: 'Default Value (optional)',
                controller: _defaultCtrl,
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _required,
                activeTrackColor: AppColors.primary,
                title: const Text('Required Field'),
                onChanged: (v) => setState(() => _required = v),
              ),
              if (widget.scope == CustomFieldScope.product)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _visibleOnline,
                  activeTrackColor: AppColors.primary,
                  title: const Text('Visible on Digital Storefront'),
                  onChanged: (v) => setState(() => _visibleOnline = v),
                ),
              const SizedBox(height: AppSpacing.md),
              AppButton(
                text: isEdit ? 'Update Field' : 'Create Field',
                isFullWidth: true,
                isLoading: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
