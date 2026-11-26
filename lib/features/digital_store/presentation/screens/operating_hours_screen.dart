import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/digital_store_model.dart';
import '../../data/providers/digital_store_providers.dart';

class OperatingHoursScreen extends ConsumerStatefulWidget {
  const OperatingHoursScreen({super.key});

  @override
  ConsumerState<OperatingHoursScreen> createState() => _OperatingHoursScreenState();
}

class _OperatingHoursScreenState extends ConsumerState<OperatingHoursScreen> {
  List<StoreOperatingHour>? _draftHours;
  bool _saving = false;

  Future<void> _pickTime(int index, {required bool isOpenTime}) async {
    final cur = _draftHours![index];
    final picked = await showTimePicker(
      context: context,
      initialTime: isOpenTime ? cur.openTime : cur.closeTime,
    );
    if (picked == null) return;
    setState(() {
      _draftHours![index] = cur.copyWith(
        openTime: isOpenTime ? picked : cur.openTime,
        closeTime: isOpenTime ? cur.closeTime : picked,
      );
    });
  }

  void _applyWeekdaysOnly() {
    setState(() {
      _draftHours = _draftHours!.map((h) {
        final isWeekday = h.day != WeekDay.saturday && h.day != WeekDay.sunday;
        return h.copyWith(isOpen: isWeekday);
      }).toList();
    });
  }

  void _applyAllDays() {
    setState(() {
      _draftHours = _draftHours!.map((h) => h.copyWith(isOpen: true)).toList();
    });
  }

  void _copyFirstOpenToAll() {
    final firstOpen = _draftHours!.where((h) => h.isOpen).firstOrNull;
    if (firstOpen == null) return;
    setState(() {
      _draftHours = _draftHours!
          .map(
            (h) => h.isOpen
                ? h.copyWith(openTime: firstOpen.openTime, closeTime: firstOpen.closeTime)
                : h,
          )
          .toList();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Copied ${firstOpen.day.label} hours to all open days.')),
    );
  }

  Future<void> _save() async {
    if (_draftHours == null) return;
    setState(() => _saving = true);
    try {
      await ref.read(digitalStoreRepositoryProvider).updateOperatingHours(_draftHours!);
      ref.read(digitalStoreVersionProvider.notifier).state++;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Store operating hours saved.'),
          backgroundColor: AppColors.success,
        ),
      );
      context.pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(digitalStoreProfileProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Operating Hours')),
      body: profileAsync.when(
        data: (profile) {
          _draftHours ??= List<StoreOperatingHour>.from(profile.operatingHours);
          final hours = _draftHours!;
          final openCount = hours.where((h) => h.isOpen).length;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              AppCard(
                backgroundColor: AppColors.primaryLighter,
                borderColor: AppColors.primaryLight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$openCount of 7 Days Open',
                            style: AppTypography.h4.copyWith(color: AppColors.primaryDark),
                          ),
                        ),
                        const AppBadge(label: 'Weekly Schedule', type: AppBadgeType.success),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ActionChip(
                          label: const Text('Mon–Fri Only'),
                          onPressed: _applyWeekdaysOnly,
                        ),
                        ActionChip(
                          label: const Text('Open All 7 Days'),
                          onPressed: _applyAllDays,
                        ),
                        ActionChip(
                          label: const Text('Copy 1st Open Time'),
                          onPressed: _copyFirstOpenToAll,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              ...List.generate(hours.length, (idx) {
                final h = hours[idx];
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(h.day.label, style: AppTypography.h4),
                                  Text(h.formattedRange, style: AppTypography.caption),
                                ],
                              ),
                            ),
                            Switch.adaptive(
                              value: h.isOpen,
                              activeTrackColor: AppColors.primary,
                              onChanged: (val) =>
                                  setState(() => hours[idx] = h.copyWith(isOpen: val)),
                            ),
                          ],
                        ),
                        if (h.isOpen) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  icon: const Icon(Icons.wb_sunny_outlined, size: 15),
                                  label: Text(
                                    'Open: ${h.formattedRange.split(' – ').first}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onPressed: () => _pickTime(idx, isOpenTime: true),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: OutlinedButton.icon(
                                  icon: const Icon(Icons.nightlight_outlined, size: 15),
                                  label: Text(
                                    'Close: ${h.formattedRange.split(' – ').last}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onPressed: () => _pickTime(idx, isOpenTime: false),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: AppSpacing.md),
              AppButton(
                text: 'Save Operating Hours',
                isFullWidth: true,
                isLoading: _saving,
                onPressed: _save,
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }
}
