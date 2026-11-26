import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_search_bar.dart';
import '../../data/models/settings_model.dart';
import '../../data/providers/settings_providers.dart';

class ActivityLogScreen extends ConsumerWidget {
  const ActivityLogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedModule = ref.watch(auditModuleFilterProvider);
    final logsAsync = ref.watch(auditLogsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Activity Audit Log')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: AppSearchBar(
              hint: 'Search staff member, module or action...',
              onChanged: (v) => ref.read(auditSearchQueryProvider.notifier).state = v,
              onClear: () => ref.read(auditSearchQueryProvider.notifier).state = '',
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: selectedModule == null,
                  selectedColor: AppColors.primaryLighter,
                  onSelected: (_) => ref.read(auditModuleFilterProvider.notifier).state = null,
                ),
                const SizedBox(width: 6),
                ...AuditModule.values.map(
                  (m) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(m.label),
                      selected: selectedModule == m,
                      selectedColor: AppColors.primaryLighter,
                      onSelected: (_) =>
                          ref.read(auditModuleFilterProvider.notifier).state = m,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Expanded(
            child: logsAsync.when(
              data: (logs) {
                if (logs.isEmpty) {
                  return const AppEmptyState(
                    icon: Icons.history_rounded,
                    title: 'No audit events match',
                    description: 'Try clearing the search query or module filter.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                  itemCount: logs.length,
                  itemBuilder: (context, index) => _AuditLogCard(entry: logs[index]),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
            ),
          ),
        ],
      ),
    );
  }
}

class _AuditLogCard extends StatefulWidget {
  final AuditLogEntry entry;

  const _AuditLogCard({required this.entry});

  @override
  State<_AuditLogCard> createState() => _AuditLogCardState();
}

class _AuditLogCardState extends State<_AuditLogCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        onTap: e.diffs.isNotEmpty ? () => setState(() => _expanded = !_expanded) : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.primaryLighter,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                  ),
                  child: Icon(e.module.icon, size: 17, color: AppColors.primary),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(e.actionTitle, style: AppTypography.h4)),
                          AppBadge(
                            label: e.module.label,
                            type: AppBadgeType.neutral,
                            showDot: false,
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(e.summary, style: AppTypography.bodySmall),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${e.actorName} (${e.actorRole}) · ${DateFormat('dd MMM, hh:mm a').format(e.timestamp)}',
                              style: AppTypography.caption,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (e.diffs.isNotEmpty)
                            Text(
                              _expanded ? 'Hide diff' : '${e.diffs.length} change(s)',
                              style: AppTypography.captionBold.copyWith(color: AppColors.primary),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_expanded && e.diffs.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              const Divider(height: 1),
              const SizedBox(height: AppSpacing.sm),
              ...e.diffs.map(
                (d) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(d.field, style: AppTypography.captionBold),
                      ),
                      Flexible(
                        child: Text(
                          '${d.beforeValue} → ${d.afterValue}',
                          style: AppTypography.monoSmall.copyWith(color: AppColors.primaryDark),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
