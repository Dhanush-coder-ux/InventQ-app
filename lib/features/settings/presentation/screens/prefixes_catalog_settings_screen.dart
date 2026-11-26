import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/settings_model.dart';
import '../../data/providers/settings_providers.dart';

class PrefixesCatalogSettingsScreen extends ConsumerStatefulWidget {
  const PrefixesCatalogSettingsScreen({super.key});

  @override
  ConsumerState<PrefixesCatalogSettingsScreen> createState() =>
      _PrefixesCatalogSettingsScreenState();
}

class _PrefixesCatalogSettingsScreenState
    extends ConsumerState<PrefixesCatalogSettingsScreen> {
  int _selectedTab = 0; // 0: ID Prefixes, 1: Categories & Units
  List<IdPrefixConfig>? _draftPrefixes;
  bool _savingPrefixes = false;
  final _newCatCtrl = TextEditingController();
  final _newUnitCtrl = TextEditingController();

  @override
  void dispose() {
    _newCatCtrl.dispose();
    _newUnitCtrl.dispose();
    super.dispose();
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

  Widget _buildListsTab() {
    final catsAsync = ref.watch(customCategoriesProvider);
    final unitsAsync = ref.watch(customUnitsProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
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
                      await ref.read(settingsRepositoryProvider).addCategory(_newCatCtrl.text);
                      _newCatCtrl.clear();
                      ref.read(settingsDataVersionProvider.notifier).state++;
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              catsAsync.when(
                data: (cats) => Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: cats
                      .map(
                        (c) => Chip(
                          label: Text(c),
                          onDeleted: () async {
                            await ref.read(settingsRepositoryProvider).removeCategory(c);
                            ref.read(settingsDataVersionProvider.notifier).state++;
                          },
                        ),
                      )
                      .toList(),
                ),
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
              Text('Measurement Units', style: AppTypography.h4),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _newUnitCtrl,
                      decoration: const InputDecoration(hintText: 'Add unit (e.g. Bottle)...'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppButton(
                    text: 'Add',
                    height: 44,
                    onPressed: () async {
                      if (_newUnitCtrl.text.trim().isEmpty) return;
                      await ref.read(settingsRepositoryProvider).addUnit(_newUnitCtrl.text);
                      _newUnitCtrl.clear();
                      ref.read(settingsDataVersionProvider.notifier).state++;
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              unitsAsync.when(
                data: (units) => Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: units
                      .map(
                        (u) => Chip(
                          label: Text(u),
                          onDeleted: () async {
                            await ref.read(settingsRepositoryProvider).removeUnit(u);
                            ref.read(settingsDataVersionProvider.notifier).state++;
                          },
                        ),
                      )
                      .toList(),
                ),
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
