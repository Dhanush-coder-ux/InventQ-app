import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../data/models/digital_store_model.dart';
import '../../data/providers/digital_store_providers.dart';

class StoreAnnouncementsTab extends ConsumerWidget {
  const StoreAnnouncementsTab({super.key});

  static Future<void> openAnnouncementSheet(
    BuildContext context,
    WidgetRef ref, {
    StoreAnnouncement? existing,
  }) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final msgCtrl = TextEditingController(text: existing?.message ?? '');
    var selectedType = existing?.type ?? StoreAnnouncementType.general;
    var selectedStatus = existing?.status ?? StoreAnnouncementStatus.published;
    var isPinned = existing?.isPinned ?? false;
    final formKey = GlobalKey<FormState>();

    await AppBottomSheet.show(
      context: context,
      title: existing == null ? 'New Announcement' : 'Edit Announcement',
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          final charCount = msgCtrl.text.length;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Form(
              key: formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Category', style: AppTypography.label),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: StoreAnnouncementType.values.map((t) {
                      final active = t == selectedType;
                      return ChoiceChip(
                        avatar: Icon(
                          t.icon,
                          size: 14,
                          color: active ? AppColors.primaryDark : AppColors.textSecondary,
                        ),
                        label: Text(t.label),
                        selected: active,
                        selectedColor: AppColors.primaryLighter,
                        onSelected: (_) => setSheetState(() => selectedType = t),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('Title (Optional)', style: AppTypography.label),
                  const SizedBox(height: AppSpacing.xs),
                  TextFormField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(hintText: 'e.g. Weekend Festive Offer'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(child: Text('Announcement Message *', style: AppTypography.label)),
                      const SizedBox(width: 8),
                      Text(
                        '$charCount/${StoreAnnouncement.maxCharLimit}',
                        style: AppTypography.captionBold.copyWith(
                          color: charCount > StoreAnnouncement.maxCharLimit
                              ? AppColors.error
                              : AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  TextFormField(
                    controller: msgCtrl,
                    maxLines: 3,
                    maxLength: StoreAnnouncement.maxCharLimit,
                    onChanged: (_) => setSheetState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Write an update shown to online store visitors...',
                      counterText: '',
                    ),
                    validator: (val) {
                      final trimmed = (val ?? '').trim();
                      if (trimmed.isEmpty) return 'Message is required';
                      if (trimmed.length > StoreAnnouncement.maxCharLimit) {
                        return 'Maximum ${StoreAnnouncement.maxCharLimit} characters';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('Publish Status', style: AppTypography.label),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: 8,
                    children: [
                      StoreAnnouncementStatus.published,
                      StoreAnnouncementStatus.scheduled,
                      StoreAnnouncementStatus.draft,
                    ]
                        .map(
                          (st) => ChoiceChip(
                            label: Text(st.label),
                            selected: selectedStatus == st,
                            selectedColor: AppColors.primaryLighter,
                            onSelected: (_) => setSheetState(() => selectedStatus = st),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: isPinned,
                    activeTrackColor: AppColors.primary,
                    title: Text('Pin to top of storefront', style: AppTypography.bodyMedium),
                    onChanged: (v) => setSheetState(() => isPinned = v),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppButton(
                    text: existing == null ? 'Publish Announcement' : 'Save Changes',
                    isFullWidth: true,
                    onPressed: () async {
                      if (!(formKey.currentState?.validate() ?? false)) return;
                      final repo = ref.read(digitalStoreRepositoryProvider);
                      if (existing == null) {
                        await repo.createAnnouncement(
                          title: titleCtrl.text,
                          message: msgCtrl.text,
                          type: selectedType,
                          status: selectedStatus,
                          isPinned: isPinned,
                        );
                      } else {
                        await repo.updateAnnouncement(
                          existing.copyWith(
                            title: titleCtrl.text.trim().isEmpty ? null : titleCtrl.text.trim(),
                            clearTitle: titleCtrl.text.trim().isEmpty,
                            message: msgCtrl.text,
                            type: selectedType,
                            status: selectedStatus,
                            isPinned: isPinned,
                          ),
                        );
                      }
                      ref.read(digitalStoreVersionProvider.notifier).state++;
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusFilter = ref.watch(announcementStatusFilterProvider);
    final listAsync = ref.watch(storeAnnouncementsProvider);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 88),
      children: [
        AppSearchBar(
          hint: 'Search announcements...',
          onChanged: (val) => ref.read(announcementSearchProvider.notifier).state = val,
          onClear: () => ref.read(announcementSearchProvider.notifier).state = '',
        ),
        const SizedBox(height: AppSpacing.sm),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _filterChip('All', statusFilter == null, () {
                ref.read(announcementStatusFilterProvider.notifier).state = null;
              }),
              const SizedBox(width: AppSpacing.xs),
              ...[
                StoreAnnouncementStatus.published,
                StoreAnnouncementStatus.scheduled,
                StoreAnnouncementStatus.draft,
              ].map(
                (st) => Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xs),
                  child: _filterChip(st.label, statusFilter == st, () {
                    ref.read(announcementStatusFilterProvider.notifier).state = st;
                  }),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        listAsync.when(
          data: (items) {
            if (items.isEmpty) {
              return AppEmptyState(
                icon: Icons.campaign_outlined,
                title: 'No announcements yet',
                description: 'Post store offers, holiday hours, or urgent updates for online buyers.',
                actionText: 'Create Announcement',
                onActionPressed: () => openAnnouncementSheet(context, ref),
              );
            }
            return Column(
              children: items.map((item) => _buildCard(context, ref, item)).toList(),
            );
          },
          loading: () => const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Text('Error: $e'),
        ),
      ],
    );
  }

  Widget _filterChip(String label, bool selected, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.primaryLighter,
      labelStyle: AppTypography.captionBold.copyWith(
        color: selected ? AppColors.primaryDark : AppColors.textSecondary,
      ),
      side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
      onSelected: (_) => onTap(),
    );
  }

  AppBadgeType _statusBadge(StoreAnnouncementStatus status) {
    switch (status) {
      case StoreAnnouncementStatus.published:
        return AppBadgeType.success;
      case StoreAnnouncementStatus.scheduled:
        return AppBadgeType.warning;
      case StoreAnnouncementStatus.draft:
        return AppBadgeType.neutral;
      case StoreAnnouncementStatus.expired:
        return AppBadgeType.error;
    }
  }

  Widget _buildCard(BuildContext context, WidgetRef ref, StoreAnnouncement item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        borderColor: item.isPinned ? AppColors.primaryLight : AppColors.border,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.primaryLighter,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                  ),
                  child: Icon(item.type.icon, size: 18, color: AppColors.primary),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.title?.isNotEmpty == true ? item.title! : item.type.label,
                              style: AppTypography.h4,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (item.isPinned)
                            const Padding(
                              padding: EdgeInsets.only(right: 6),
                              child: Icon(Icons.push_pin_rounded, size: 15, color: AppColors.primary),
                            ),
                          AppBadge(label: item.status.label, type: _statusBadge(item.status)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(item.message, style: AppTypography.bodyMedium),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            const Divider(height: 1),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${item.type.label} · ${DateFormat('dd MMM').format(item.updatedAt)}',
                    style: AppTypography.caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                InkWell(
                  onTap: () async {
                    await ref.read(digitalStoreRepositoryProvider).togglePinAnnouncement(item.id);
                    ref.read(digitalStoreVersionProvider.notifier).state++;
                  },
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(
                      item.isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                      size: 17,
                      color: item.isPinned ? AppColors.primary : AppColors.textMuted,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => openAnnouncementSheet(context, ref, existing: item),
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(Icons.edit_outlined, size: 17, color: AppColors.textSecondary),
                  ),
                ),
                InkWell(
                  onTap: () async {
                    await ref.read(digitalStoreRepositoryProvider).deleteAnnouncement(item.id);
                    ref.read(digitalStoreVersionProvider.notifier).state++;
                  },
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(Icons.delete_outline_rounded, size: 17, color: AppColors.error),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
