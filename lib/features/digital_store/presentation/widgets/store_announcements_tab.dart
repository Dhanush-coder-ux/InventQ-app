import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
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
    String? imageUrl = existing?.imageUrl;
    var clearImage = false;
    var isUploadingImage = false;
    DateTime? scheduleAt = existing?.scheduleAt;
    DateTime? expireAt = existing?.expireAt;
    final formKey = GlobalKey<FormState>();

    Future<DateTime?> pickDateTime(BuildContext ctx, DateTime? current) async {
      final now = DateTime.now();
      final date = await showDatePicker(
        context: ctx,
        initialDate: current ?? now,
        firstDate: now.subtract(const Duration(days: 1)),
        lastDate: now.add(const Duration(days: 365 * 2)),
      );
      if (date == null || !ctx.mounted) return null;
      final time = await showTimePicker(
        context: ctx,
        initialTime: TimeOfDay.fromDateTime(current ?? now),
      );
      if (time == null) return DateTime(date.year, date.month, date.day, 9, 0);
      return DateTime(date.year, date.month, date.day, time.hour, time.minute);
    }

    try {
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
                    Text('Banner Image (Optional)', style: AppTypography.label),
                    const SizedBox(height: AppSpacing.xs),
                    if (imageUrl != null && imageUrl!.isNotEmpty)
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadii.md),
                            child: Image.network(
                              imageUrl!,
                              height: 110,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                height: 110,
                                color: AppColors.surfaceMuted,
                                alignment: Alignment.center,
                                child: const Icon(Icons.broken_image_outlined),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 6,
                            right: 6,
                            child: CircleAvatar(
                              radius: 14,
                              backgroundColor: Colors.black54,
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                icon: const Icon(Icons.close_rounded, size: 16, color: Colors.white),
                                onPressed: () => setSheetState(() {
                                  imageUrl = null;
                                  clearImage = true;
                                }),
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: isUploadingImage
                            ? null
                            : () async {
                                final picked = await ImagePicker().pickImage(
                                  source: ImageSource.gallery,
                                  maxWidth: 1200,
                                  imageQuality: 85,
                                );
                                if (picked == null) return;
                                setSheetState(() => isUploadingImage = true);
                                try {
                                  final uploaded = await ref
                                      .read(digitalStoreRepositoryProvider)
                                      .uploadStoreImage(filePath: picked.path, imageType: 'banner');
                                  if (!ctx.mounted) return;
                                  setSheetState(() {
                                    isUploadingImage = false;
                                    if (uploaded != null && uploaded.isNotEmpty) {
                                      imageUrl = uploaded;
                                      clearImage = false;
                                    }
                                  });
                                } catch (e) {
                                  if (!ctx.mounted) return;
                                  setSheetState(() => isUploadingImage = false);
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(content: Text('Image upload failed: $e')),
                                  );
                                }
                              },
                        icon: isUploadingImage
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.image_outlined, size: 18),
                        label: Text(isUploadingImage ? 'Uploading...' : 'Upload Banner Image'),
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
                    if (selectedStatus == StoreAnnouncementStatus.scheduled) ...[
                      const SizedBox(height: AppSpacing.sm),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.schedule_outlined),
                        title: const Text('Schedule Date & Time'),
                        subtitle: Text(
                          scheduleAt != null
                              ? DateFormat('dd MMM yyyy, hh:mm a').format(scheduleAt!)
                              : 'Tap to choose schedule time',
                        ),
                        trailing: scheduleAt != null
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 18),
                                onPressed: () => setSheetState(() => scheduleAt = null),
                              )
                            : const Icon(Icons.chevron_right_rounded),
                        onTap: () async {
                          final picked = await pickDateTime(ctx, scheduleAt);
                          if (picked != null && ctx.mounted) {
                            setSheetState(() => scheduleAt = picked);
                          }
                        },
                      ),
                    ],
                    if (selectedStatus != StoreAnnouncementStatus.draft)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.event_busy_outlined),
                        title: const Text('Expiry Date & Time (Optional)'),
                        subtitle: Text(
                          expireAt != null
                              ? DateFormat('dd MMM yyyy, hh:mm a').format(expireAt!)
                              : 'No automatic expiry',
                        ),
                        trailing: expireAt != null
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 18),
                                onPressed: () => setSheetState(() => expireAt = null),
                              )
                            : const Icon(Icons.chevron_right_rounded),
                        onTap: () async {
                          final picked = await pickDateTime(ctx, expireAt);
                          if (picked != null && ctx.mounted) {
                            setSheetState(() => expireAt = picked);
                          }
                        },
                      ),
                    const SizedBox(height: AppSpacing.xs),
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
                            imageUrl: imageUrl,
                            type: selectedType,
                            status: selectedStatus,
                            isPinned: isPinned,
                            scheduleAt: selectedStatus == StoreAnnouncementStatus.scheduled
                                ? scheduleAt
                                : null,
                            expireAt: expireAt,
                          );
                        } else {
                          await repo.updateAnnouncement(
                            existing.copyWith(
                              title: titleCtrl.text.trim().isEmpty ? null : titleCtrl.text.trim(),
                              clearTitle: titleCtrl.text.trim().isEmpty,
                              message: msgCtrl.text,
                              imageUrl: imageUrl,
                              clearImageUrl: clearImage && imageUrl == null,
                              type: selectedType,
                              status: selectedStatus,
                              isPinned: isPinned,
                              scheduleAt: selectedStatus == StoreAnnouncementStatus.scheduled
                                  ? scheduleAt
                                  : null,
                              clearSchedule: selectedStatus != StoreAnnouncementStatus.scheduled ||
                                  scheduleAt == null,
                              expireAt: expireAt,
                              clearExpire: expireAt == null,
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
    } finally {
      titleCtrl.dispose();
      msgCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusFilter = ref.watch(announcementStatusFilterProvider);
    final listAsync = ref.watch(storeAnnouncementsProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.read(digitalStoreVersionProvider.notifier).state++;
      },
      child: ListView(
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
                  StoreAnnouncementStatus.expired,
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
      ),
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
                      if (item.imageUrl != null && item.imageUrl!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadii.sm),
                          child: Image.network(
                            item.imageUrl!,
                            height: 110,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ],
                      if (item.scheduleAt != null || item.expireAt != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          [
                            if (item.scheduleAt != null)
                              'Scheduled: ${DateFormat('dd MMM, hh:mm a').format(item.scheduleAt!)}',
                            if (item.expireAt != null)
                              'Expires: ${DateFormat('dd MMM, hh:mm a').format(item.expireAt!)}',
                          ].join(' · '),
                          style: AppTypography.caption.copyWith(color: AppColors.textMuted),
                        ),
                      ],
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
