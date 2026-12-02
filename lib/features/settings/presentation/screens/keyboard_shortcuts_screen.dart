import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../data/models/settings_model.dart';
import '../../data/providers/settings_providers.dart';

class KeyboardShortcutsScreen extends ConsumerStatefulWidget {
  const KeyboardShortcutsScreen({super.key});

  @override
  ConsumerState<KeyboardShortcutsScreen> createState() =>
      _KeyboardShortcutsScreenState();
}

class _KeyboardShortcutsScreenState
    extends ConsumerState<KeyboardShortcutsScreen> {
  ShortcutCategory? _category;
  String _search = '';

  Future<void> _editShortcut(
    KeyboardShortcutItem item,
    List<KeyboardShortcutItem> allItems,
  ) async {
    final ctrl = TextEditingController(text: item.currentKey);
    String? errText;
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final proposed = ctrl.text.trim().toLowerCase();
          final conflict = allItems.where(
            (other) =>
                other.id != item.id &&
                other.currentKey.toLowerCase() == proposed,
          );
          return AlertDialog(
            title: Text('Edit "${item.label}"'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Enter key combination for external/hardware keyboard (e.g. ctrl+k, alt+p, f2):',
                  style: AppTypography.bodySmall,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ctrl,
                  decoration: InputDecoration(
                    labelText: 'Key Combo *',
                    hintText: item.defaultKey,
                    errorText: errText,
                  ),
                  onChanged: (_) => setDialogState(() => errText = null),
                ),
                if (conflict.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Conflicts with "${conflict.first.label}". Choose a unique combo.',
                    style: AppTypography.caption.copyWith(color: AppColors.error),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: conflict.isNotEmpty
                    ? null
                    : () {
                        if (ctrl.text.trim().isEmpty) {
                          setDialogState(() => errText = 'Key combo required');
                          return;
                        }
                        Navigator.of(ctx).pop(ctrl.text.trim().toLowerCase());
                      },
                child: const Text('Save Key'),
              ),
            ],
          );
        },
      ),
    );
    ctrl.dispose();
    if (saved == null || !mounted) return;
    await ref.read(settingsRepositoryProvider).updateShortcutKey(item.id, saved);
    ref.read(settingsDataVersionProvider.notifier).state++;
  }

  Future<void> _confirmResetAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset All Shortcuts?'),
        content: const Text(
          'Restore all 23 keyboard shortcuts to their default key bindings?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reset All'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(settingsRepositoryProvider).resetAllShortcuts();
    ref.read(settingsDataVersionProvider.notifier).state++;
  }

  @override
  Widget build(BuildContext context) {
    final enabledAsync = ref.watch(shortcutsEnabledProvider);
    final shortcutsAsync = ref.watch(keyboardShortcutsProvider);
    final enabled = enabledAsync.valueOrNull ?? true;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Keyboard Shortcuts'),
        actions: [
          TextButton(
            onPressed: _confirmResetAll,
            child: const Text('Reset All'),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: enabled,
                      activeTrackColor: AppColors.primary,
                      title: Text(
                        'Enable Hardware Keyboard Shortcuts',
                        style: AppTypography.h4,
                      ),
                      subtitle: const Text(
                        'Supports USB/Bluetooth keyboards paired with tablets or phones during POS billing.',
                      ),
                      onChanged: (v) async {
                        await ref
                            .read(settingsRepositoryProvider)
                            .setKeyboardShortcutsEnabled(v);
                        ref.read(settingsDataVersionProvider.notifier).state++;
                      },
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: AppSearchBar(
                hint: 'Search shortcuts by action or key (e.g. f2, ctrl+n)...',
                onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
                onClear: () => setState(() => _search = ''),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('All'),
                    selected: _category == null,
                    selectedColor: AppColors.primaryLighter,
                    onSelected: (_) => setState(() => _category = null),
                  ),
                  const SizedBox(width: 6),
                  ...ShortcutCategory.values.map(
                    (c) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(c.label),
                        selected: _category == c,
                        selectedColor: AppColors.primaryLighter,
                        onSelected: (_) => setState(() => _category = c),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: shortcutsAsync.when(
                data: (all) {
                  final filtered = all.where((s) {
                    if (_category != null && s.category != _category) return false;
                    if (_search.isEmpty) return true;
                    return s.label.toLowerCase().contains(_search) ||
                        s.description.toLowerCase().contains(_search) ||
                        s.currentKey.toLowerCase().contains(_search);
                  }).toList();
                  if (filtered.isEmpty) {
                    return const AppEmptyState(
                      icon: Icons.keyboard_outlined,
                      title: 'No matching shortcuts',
                      description: 'Clear search or switch shortcut category.',
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final s = filtered[i];
                      final isModified = s.currentKey != s.defaultKey;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: AppCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(s.label, style: AppTypography.h4),
                                    const SizedBox(height: 2),
                                    Text(s.description, style: AppTypography.caption),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  AppBadge(
                                    label: s.currentKey.toUpperCase(),
                                    type: isModified
                                        ? AppBadgeType.warning
                                        : AppBadgeType.info,
                                    showDot: false,
                                  ),
                                  if (s.isCustomizable)
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (isModified)
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              padding: EdgeInsets.zero,
                                              minimumSize: const Size(44, 28),
                                            ),
                                            onPressed: () async {
                                              await ref
                                                  .read(settingsRepositoryProvider)
                                                  .updateShortcutKey(
                                                    s.id,
                                                    s.defaultKey,
                                                  );
                                              ref
                                                  .read(settingsDataVersionProvider
                                                      .notifier)
                                                  .state++;
                                            },
                                            child: const Text('Reset'),
                                          ),
                                        TextButton(
                                          style: TextButton.styleFrom(
                                            padding: EdgeInsets.zero,
                                            minimumSize: const Size(40, 28),
                                          ),
                                          onPressed: enabled
                                              ? () => _editShortcut(s, all)
                                              : null,
                                          child: const Text('Edit'),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Error: $e')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
