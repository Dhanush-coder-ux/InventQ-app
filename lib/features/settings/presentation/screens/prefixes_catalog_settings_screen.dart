import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../products/presentation/controllers/product_controller.dart';
import '../../data/models/settings_model.dart';
import '../../data/providers/settings_providers.dart';

class PrefixesCatalogSettingsScreen extends ConsumerStatefulWidget {
  final int initialTab; // 0: ID Prefixes, 1: Categories & Units

  const PrefixesCatalogSettingsScreen({super.key, this.initialTab = 0});

  @override
  ConsumerState<PrefixesCatalogSettingsScreen> createState() =>
      _PrefixesCatalogSettingsScreenState();
}

class _PrefixesCatalogSettingsScreenState
    extends ConsumerState<PrefixesCatalogSettingsScreen> {
  late int _selectedTab;
  List<IdPrefixConfig>? _draftPrefixes;
  bool _savingPrefixes = false;
  String _searchQuery = '';
  final _newCatCtrl = TextEditingController();
  final _newCatDescCtrl = TextEditingController();
  final _newUnitCtrl = TextEditingController();
  final _newUnitShortCtrl = TextEditingController();
  final _newUnitDescCtrl = TextEditingController();
  final List<({TextEditingController name, TextEditingController factor})>
      _subUnitCtrls = [];

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
  }

  @override
  void dispose() {
    _newCatCtrl.dispose();
    _newCatDescCtrl.dispose();
    _newUnitCtrl.dispose();
    _newUnitShortCtrl.dispose();
    _newUnitDescCtrl.dispose();
    for (final s in _subUnitCtrls) {
      s.name.dispose();
      s.factor.dispose();
    }
    super.dispose();
  }

  void _showMsg(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppColors.error : AppColors.success,
      ),
    );
  }

  Future<void> _savePrefixes() async {
    if (_draftPrefixes == null) return;
    setState(() => _savingPrefixes = true);
    try {
      await ref.read(settingsRepositoryProvider).saveIdPrefixes(_draftPrefixes!);
      ref.read(settingsDataVersionProvider.notifier).state++;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('ID sequence prefixes updated.'),
          backgroundColor: AppColors.success,
        ),
      );
    } finally {
      if (mounted) setState(() => _savingPrefixes = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('ID Prefixes & Catalog Lists')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  _segTab(0, 'ID Prefixes'),
                  _segTab(1, 'Categories & Units'),
                ],
              ),
            ),
          ),
          Expanded(
            child: _selectedTab == 0 ? _buildPrefixesTab() : _buildListsTab(),
          ),
        ],
      ),
    );
  }

  Widget _segTab(int idx, String label) {
    final active = _selectedTab == idx;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedTab = idx),
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            boxShadow: active ? AppShadows.subtle : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AppTypography.buttonSmall.copyWith(
              color: active ? AppColors.primaryDark : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPrefixesTab() {
    final prefixesAsync = ref.watch(idPrefixesProvider);

    return prefixesAsync.when(
      data: (list) {
        _draftPrefixes ??= List<IdPrefixConfig>.from(list);
        final draft = _draftPrefixes!;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            ...List.generate(draft.length, (i) {
              final item = draft[i];
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(item.label, style: AppTypography.h4)),
                          const SizedBox(width: 8),
                          AppBadge(
                            label: item.formattedPreview,
                            type: AppBadgeType.info,
                            showDot: false,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              initialValue: item.prefix,
                              decoration: const InputDecoration(labelText: 'Prefix'),
                              onChanged: (v) => setState(
                                () => draft[i] = item.copyWith(prefix: v.toUpperCase()),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: TextFormField(
                              initialValue: '${item.startFrom}',
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: 'Starts From'),
                              onChanged: (v) {
                                final parsed = int.tryParse(v) ?? 1;
                                setState(
                                  () => draft[i] =
                                      item.copyWith(startFrom: parsed < 1 ? 1 : parsed),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: AppSpacing.md),
            AppButton(
              text: 'Save Sequence Settings',
              isFullWidth: true,
              isLoading: _savingPrefixes,
              onPressed: _savePrefixes,
            ),
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }

  Future<void> _editCategoryDialog(CatalogCategoryItem item) async {
    final ctrl = TextEditingController(text: item.name);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Category'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'Category Name *'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final nextName = ctrl.text.trim();
    ctrl.dispose();
    if (ok != true || nextName.isEmpty || !mounted) return;
    try {
      await ref
          .read(settingsRepositoryProvider)
          .updateCategoryItem(id: item.id, name: nextName);
      _notifyCatalogChanged();
      _showMsg('Category renamed to $nextName.');
    } catch (e) {
      _showMsg(_friendlyError(e), isError: true);
    }
  }

  Future<void> _confirmDeleteCategory(CatalogCategoryItem item) async {
    if (item.usageCount > 0) {
      _showMsg(
        'Cannot delete "${item.name}" — used by ${item.usageCount} product(s).',
        isError: true,
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Category?'),
        content: Text('Remove "${item.name}" from your shop dropdowns?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(settingsRepositoryProvider).deleteCategoryItem(item.id);
      _notifyCatalogChanged();
      _showMsg('Category deleted.');
    } catch (e) {
      _showMsg(_friendlyError(e), isError: true);
    }
  }

  void _notifyCatalogChanged() {
    ref.read(settingsDataVersionProvider.notifier).state++;
    ref.invalidate(categoryItemsProvider);
    ref.invalidate(customCategoriesProvider);
    ref.invalidate(unitItemsProvider);
    ref.invalidate(customUnitsProvider);
    ref.invalidate(productCategoriesProvider);
    ref.invalidate(productUnitsProvider);
  }

  String _friendlyError(Object e) => e
      .toString()
      .replaceFirst('Invalid argument(s): ', '')
      .replaceFirst('Bad state: ', '');

  Future<void> _editUnitDialog(CatalogUnitItem item) async {
    final nameCtrl = TextEditingController(text: item.name);
    final shortCtrl = TextEditingController(text: item.shortName);
    final subPairs = item.subUnits
        .map(
          (s) => (
            name: TextEditingController(text: s.name),
            factor: TextEditingController(text: '${s.factor}'),
          ),
        )
        .toList();
    String? errMsg;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Edit Unit & Sub-Units'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (errMsg != null) ...[
                  Text(
                    errMsg!,
                    style: AppTypography.caption.copyWith(color: AppColors.error),
                  ),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Unit Name *'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: shortCtrl,
                  decoration: const InputDecoration(labelText: 'Short Name *'),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Sub-Units', style: AppTypography.captionBold),
                    TextButton.icon(
                      onPressed: () => setDialogState(() {
                        subPairs.add((
                          name: TextEditingController(),
                          factor: TextEditingController(),
                        ));
                      }),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Add'),
                    ),
                  ],
                ),
                ...List.generate(subPairs.length, (i) {
                  final p = subPairs[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: p.name,
                            decoration: const InputDecoration(hintText: 'Name'),
                          ),
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 84,
                          child: TextField(
                            controller: p.factor,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(hintText: 'Factor'),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setDialogState(() {
                            p.name.dispose();
                            p.factor.dispose();
                            subPairs.removeAt(i);
                          }),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty ||
                    shortCtrl.text.trim().isEmpty) {
                  setDialogState(
                    () => errMsg = 'Unit name and short name are required.',
                  );
                  return;
                }
                for (final p in subPairs) {
                  final hasName = p.name.text.trim().isNotEmpty;
                  final factor = double.tryParse(p.factor.text.trim()) ?? 0;
                  if (hasName && factor <= 0) {
                    setDialogState(
                      () => errMsg = 'Each sub-unit needs a positive conversion factor.',
                    );
                    return;
                  }
                }
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final nextName = nameCtrl.text.trim();
    final nextShort = shortCtrl.text.trim();
    final nextSubs = subPairs
        .map(
          (p) => (
            name: p.name.text.trim(),
            factor: double.tryParse(p.factor.text.trim()) ?? 0,
          ),
        )
        .where((s) => s.name.isNotEmpty && s.factor > 0)
        .map((s) => CatalogUnitSubUnit(name: s.name, factor: s.factor))
        .toList();
    nameCtrl.dispose();
    shortCtrl.dispose();
    for (final p in subPairs) {
      p.name.dispose();
      p.factor.dispose();
    }
    if (ok != true || nextName.isEmpty || !mounted) return;
    try {
      await ref.read(settingsRepositoryProvider).updateUnitItem(
            id: item.id,
            name: nextName,
            shortName: nextShort,
            subUnits: nextSubs,
          );
      _notifyCatalogChanged();
      _showMsg('Unit updated.');
    } catch (e) {
      _showMsg(_friendlyError(e), isError: true);
    }
  }

  Future<void> _confirmDeleteUnit(CatalogUnitItem item) async {
    if (item.usageCount > 0) {
      _showMsg(
        'Cannot delete "${item.name}" — used by ${item.usageCount} product(s).',
        isError: true,
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Unit?'),
        content: Text('Remove unit "${item.name}" (${item.shortName})?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(settingsRepositoryProvider).deleteUnitItem(item.id);
      _notifyCatalogChanged();
      _showMsg('Unit deleted.');
    } catch (e) {
      _showMsg(_friendlyError(e), isError: true);
    }
  }

  Widget _buildListsTab() {
    final catsAsync = ref.watch(categoryItemsProvider);
    final unitsAsync = ref.watch(unitItemsProvider);
    final shopProfileAsync = ref.watch(shopProfileProvider);
    final businessCategories =
        shopProfileAsync.valueOrNull?.categories ?? const <String>[];
    final q = _searchQuery.trim().toLowerCase();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        if (businessCategories.isNotEmpty) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Business Categories', style: AppTypography.h4),
                const SizedBox(height: 4),
                Text(
                  'Storefront categories configured on your shop profile.',
                  style: AppTypography.caption,
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: List.generate(businessCategories.length, (i) {
                    return AppBadge(
                      label: i == 0
                          ? '${businessCategories[i]} · PRIMARY'
                          : businessCategories[i],
                      type: i == 0 ? AppBadgeType.success : AppBadgeType.neutral,
                      showDot: false,
                    );
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search_rounded),
            hintText: 'Search categories or units...',
          ),
          onChanged: (v) => setState(() => _searchQuery = v),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Product Categories', style: AppTypography.h4),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _newCatCtrl,
                      decoration: const InputDecoration(hintText: 'Add category...'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppButton(
                    text: 'Add',
                    height: 44,
                    onPressed: () async {
                      if (_newCatCtrl.text.trim().isEmpty) return;
                      try {
                        await ref.read(settingsRepositoryProvider).createCategoryItem(
                              name: _newCatCtrl.text,
                              description: _newCatDescCtrl.text,
                            );
                        _newCatCtrl.clear();
                        _newCatDescCtrl.clear();
                        _notifyCatalogChanged();
                        _showMsg('Category added.');
                      } catch (e) {
                        _showMsg(_friendlyError(e), isError: true);
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _newCatDescCtrl,
                decoration: const InputDecoration(
                  hintText: 'Description (optional)',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              catsAsync.when(
                data: (cats) {
                  final filtered = cats
                      .where((c) => q.isEmpty || c.name.toLowerCase().contains(q))
                      .toList();
                  if (filtered.isEmpty) {
                    return Text('No matching categories.', style: AppTypography.caption);
                  }
                  return Column(
                    children: filtered.map((c) {
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Row(
                          children: [
                            Flexible(child: Text(c.name, style: AppTypography.bodyMedium)),
                            if (c.isDefault) ...[
                              const SizedBox(width: 6),
                              const AppBadge(
                                label: 'Default',
                                type: AppBadgeType.neutral,
                                showDot: false,
                              ),
                            ],
                          ],
                        ),
                        subtitle: c.usageCount > 0 || c.description.isNotEmpty
                            ? Text(
                                [
                                  if (c.description.isNotEmpty) c.description,
                                  if (c.usageCount > 0) '${c.usageCount} items',
                                ].join(' · '),
                                style: AppTypography.caption,
                              )
                            : null,
                        trailing: c.isDefault
                            ? null
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined, size: 18),
                                    onPressed: () => _editCategoryDialog(c),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                      color: AppColors.error,
                                    ),
                                    onPressed: () => _confirmDeleteCategory(c),
                                  ),
                                ],
                              ),
                      );
                    }).toList(),
                  );
                },
                loading: () => const CircularProgressIndicator(),
                error: (e, _) => Text('Error: $e'),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Measurement Units & Sub-Units', style: AppTypography.h4),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _newUnitCtrl,
                      decoration: const InputDecoration(hintText: 'Unit (e.g. Box)...'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: TextField(
                      controller: _newUnitShortCtrl,
                      decoration: const InputDecoration(hintText: 'Short *'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                controller: _newUnitDescCtrl,
                decoration: const InputDecoration(hintText: 'Description (optional)'),
              ),
              const SizedBox(height: AppSpacing.xs),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Sub-Units (Conversion Factors)', style: AppTypography.captionBold),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _subUnitCtrls.add((
                          name: TextEditingController(),
                          factor: TextEditingController(),
                        ));
                      }),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Add Sub-Unit'),
                    ),
                  ],
                ),
              ),
              ...List.generate(_subUnitCtrls.length, (i) {
                final pair = _subUnitCtrls[i];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: pair.name,
                          decoration: const InputDecoration(hintText: 'Name (e.g. 500g)'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 100,
                        child: TextField(
                          controller: pair.factor,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(hintText: 'Factor'),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() {
                          pair.name.dispose();
                          pair.factor.dispose();
                          _subUnitCtrls.removeAt(i);
                        }),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: AppSpacing.xs),
              AppButton(
                text: 'Add Unit',
                isFullWidth: true,
                height: 44,
                onPressed: () async {
                  final uName = _newUnitCtrl.text.trim();
                  if (uName.isEmpty) return;
                  final sName = _newUnitShortCtrl.text.trim().isEmpty
                      ? uName
                      : _newUnitShortCtrl.text.trim();
                  final subs = _subUnitCtrls
                      .map((p) => (
                            name: p.name.text.trim(),
                            factor: double.tryParse(p.factor.text.trim()) ?? 0,
                          ))
                      .where((s) => s.name.isNotEmpty && s.factor > 0)
                      .map((s) => CatalogUnitSubUnit(name: s.name, factor: s.factor))
                      .toList();
                  try {
                    await ref.read(settingsRepositoryProvider).createUnitItem(
                          name: uName,
                          shortName: sName,
                          description: _newUnitDescCtrl.text,
                          subUnits: subs,
                        );
                    _newUnitCtrl.clear();
                    _newUnitShortCtrl.clear();
                    _newUnitDescCtrl.clear();
                    for (final s in _subUnitCtrls) {
                      s.name.dispose();
                      s.factor.dispose();
                    }
                    _subUnitCtrls.clear();
                    _notifyCatalogChanged();
                    _showMsg('Unit added.');
                  } catch (e) {
                    _showMsg(_friendlyError(e), isError: true);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.md),
              unitsAsync.when(
                data: (units) {
                  final filtered = units
                      .where(
                        (u) =>
                            q.isEmpty ||
                            u.name.toLowerCase().contains(q) ||
                            u.shortName.toLowerCase().contains(q),
                      )
                      .toList();
                  if (filtered.isEmpty) {
                    return Text('No matching units.', style: AppTypography.caption);
                  }
                  return Column(
                    children: filtered.map((u) {
                      final subText = u.subUnits
                          .map((s) => '${s.name} (×${s.factor})')
                          .join(', ');
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${u.name} (${u.shortName})',
                                style: AppTypography.bodyMedium,
                              ),
                            ),
                            if (u.isDefault) ...[
                              const SizedBox(width: 6),
                              const AppBadge(
                                label: 'Default',
                                type: AppBadgeType.neutral,
                                showDot: false,
                              ),
                            ],
                          ],
                        ),
                        subtitle: subText.isNotEmpty || u.usageCount > 0
                            ? Text(
                                [
                                  if (subText.isNotEmpty) 'Sub-units: $subText',
                                  if (u.usageCount > 0) '${u.usageCount} items',
                                ].join(' · '),
                                style: AppTypography.caption,
                              )
                            : null,
                        trailing: u.isDefault
                            ? null
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined, size: 18),
                                    onPressed: () => _editUnitDialog(u),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                      color: AppColors.error,
                                    ),
                                    onPressed: () => _confirmDeleteUnit(u),
                                  ),
                                ],
                              ),
                      );
                    }).toList(),
                  );
                },
                loading: () => const CircularProgressIndicator(),
                error: (e, _) => Text('Error: $e'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
