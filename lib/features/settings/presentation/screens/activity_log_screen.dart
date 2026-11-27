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
    final selectedAction = ref.watch(auditActionFilterProvider);
    final sortDesc = ref.watch(auditSortDescendingProvider);
    final logsAsync = ref.watch(auditLogsProvider);
    final loadedLogs = logsAsync.valueOrNull ?? const <AuditLogEntry>[];
    final salesCount = loadedLogs.where((l) => l.isSalesEvent).length;
    final updateCount = loadedLogs.where((l) => l.action == 'update').length;
    final uniqueActors =
        loadedLogs.map((l) => l.actorName).toSet().length;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Activity Audit Log'),
        actions: [
          IconButton(
            tooltip: sortDesc ? 'Showing Newest First' : 'Showing Oldest First',
            icon: Icon(
              sortDesc ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
            ),
            onPressed: () =>
                ref.read(auditSortDescendingProvider.notifier).state = !sortDesc,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (loadedLogs.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                child: Row(
                  children: [
                    _statPill('Events', '${loadedLogs.length}'),
                    const SizedBox(width: 6),
                    _statPill('Sales', '$salesCount'),
                    const SizedBox(width: 6),
                    _statPill('Updates', '$updateCount'),
                    const SizedBox(width: 6),
                    _statPill('Members', '$uniqueActors'),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              child: AppSearchBar(
                hint: 'Search staff member, entity or action...',
                onChanged: (v) =>
                    ref.read(auditSearchQueryProvider.notifier).state = v,
                onClear: () =>
                    ref.read(auditSearchQueryProvider.notifier).state = '',
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: AuditActionFilter.values.map((a) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(a.label),
                      selected: selectedAction == a,
                      selectedColor: AppColors.primaryLighter,
                      onSelected: (_) =>
                          ref.read(auditActionFilterProvider.notifier).state = a,
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 4),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('All Modules'),
                    selected: selectedModule == null,
                    selectedColor: AppColors.primaryLighter,
                    onSelected: (_) =>
                        ref.read(auditModuleFilterProvider.notifier).state = null,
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
                      description: 'Try clearing the search query or filters.',
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                    itemCount: logs.length,
                    itemBuilder: (context, index) =>
                        _AuditLogCard(entry: logs[index]),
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

  Widget _statPill(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Text(value, style: AppTypography.h4.copyWith(color: AppColors.primaryDark)),
            Text(label, style: AppTypography.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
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
                          const SizedBox(width: 8),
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
                          if (e.diffs.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Text(
                              _expanded ? 'Hide diff' : '${e.diffs.length} change(s)',
                              style: AppTypography.captionBold.copyWith(color: AppColors.primary),
                            ),
                          ],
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
