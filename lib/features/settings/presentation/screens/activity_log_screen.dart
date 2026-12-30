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

class ActivityLogScreen extends ConsumerStatefulWidget {
  const ActivityLogScreen({super.key});

  @override
  ConsumerState<ActivityLogScreen> createState() => _ActivityLogScreenState();
}

class _ActivityLogScreenState extends ConsumerState<ActivityLogScreen> {
  static const int _pageSize = 30;
  int _visibleCount = _pageSize;

  @override
  Widget build(BuildContext context) {
    final selectedModule = ref.watch(auditModuleFilterProvider);
    final selectedAction = ref.watch(auditActionFilterProvider);
    final sortDesc = ref.watch(auditSortDescendingProvider);
    final logsAsync = ref.watch(auditLogsProvider);
    final loadedLogs = logsAsync.valueOrNull ?? const <AuditLogEntry>[];
    final salesCount = loadedLogs.where((l) => l.isSalesEvent).length;
    final updateCount = loadedLogs.where((l) => l.action == 'update').length;
    final uniqueActors = loadedLogs
        .map((l) => l.actorName.trim())
        .where((s) => s.isNotEmpty && s.toLowerCase() != 'system')
        .toSet()
        .length;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Activity Log'),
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
            // React-matching 4 Summary Cards
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Row(
                children: [
                  _statPill('Total Events', '${loadedLogs.length}'),
                  const SizedBox(width: 6),
                  _statPill('Sales', '$salesCount'),
                  const SizedBox(width: 6),
                  _statPill('Updated', '$updateCount'),
                  const SizedBox(width: 6),
                  _statPill('Members', '$uniqueActors'),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: AppSearchBar(
                hint: 'Search record, staff member, or description...',
                onChanged: (v) {
                  setState(() => _visibleCount = _pageSize);
                  ref.read(auditSearchQueryProvider.notifier).state = v;
                },
                onClear: () {
                  setState(() => _visibleCount = _pageSize);
                  ref.read(auditSearchQueryProvider.notifier).state = '';
                },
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
                      onSelected: (_) {
                        setState(() => _visibleCount = _pageSize);
                        ref.read(auditActionFilterProvider.notifier).state = a;
                      },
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
                    onSelected: (_) {
                      setState(() => _visibleCount = _pageSize);
                      ref.read(auditModuleFilterProvider.notifier).state = null;
                    },
                  ),
                  const SizedBox(width: 6),
                  ...AuditModule.values.map(
                    (m) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(m.label),
                        selected: selectedModule == m,
                        onSelected: (_) {
                          setState(() => _visibleCount = _pageSize);
                          ref.read(auditModuleFilterProvider.notifier).state = m;
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  setState(() => _visibleCount = _pageSize);
                  ref.invalidate(auditLogsProvider);
                  await ref.read(auditLogsProvider.future);
                },
                child: logsAsync.when(
                  data: (logs) {
                    if (logs.isEmpty) {
                      return ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          SizedBox(height: 60),
                          AppEmptyState(
                            icon: Icons.history_rounded,
                            title: 'No audit events match',
                            description: 'Try clearing the search query or filters.',
                          ),
                        ],
                      );
                    }
                    final displayed = logs.take(_visibleCount).toList();
                    final remaining = logs.length - displayed.length;
                    return ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                      itemCount: displayed.length + (remaining > 0 ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == displayed.length) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: OutlinedButton(
                              onPressed: () =>
                                  setState(() => _visibleCount += _pageSize),
                              child: Text('Load More ($remaining remaining)'),
                            ),
                          );
                        }
                        return _AuditLogCard(entry: displayed[index]);
                      },
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 48),
                      Center(child: Text('Failed to load activity log: $e')),
                    ],
                  ),
                ),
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
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Text(value, style: AppTypography.h4.copyWith(color: AppColors.primaryDark)),
            Text(
              label,
              style: AppTypography.caption.copyWith(fontSize: 10.5),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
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

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'SY';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length.clamp(1, 2)).toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  AppBadgeType _actionBadgeType(AuditLogEntry e) {
    if (e.isSalesEvent) return AppBadgeType.sales;
    switch (e.action) {
      case 'create':
        return AppBadgeType.success;
      case 'update':
        return AppBadgeType.stockAdjustment;
      case 'return':
        return AppBadgeType.salesReturn;
      case 'delete':
        return AppBadgeType.error;
      default:
        return AppBadgeType.neutral;
    }
  }

  String _actionLabel(AuditLogEntry e) {
    if (e.isSalesEvent) return 'SALES';
    return e.action.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    final dateFmt = DateFormat('dd MMM yyyy').format(e.timestamp);
    final timeFmt = DateFormat('hh:mm a').format(e.timestamp);
    final fullTimeFmt = DateFormat('dd MMM yyyy, hh:mm:ss a').format(e.timestamp);
    final shortId = (e.recordUiId != null && e.recordUiId!.trim().isNotEmpty)
        ? e.recordUiId!.trim()
        : (e.id.length > 8 ? '#${e.id.substring(0, 8)}' : '#${e.id}');
    final recordLabel = e.recordUiId?.isNotEmpty == true
        ? e.recordUiId!
        : (e.entityName.isNotEmpty ? e.entityName : e.module.label);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        onTap: () => setState(() => _expanded = !_expanded),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Date / Short ID / Action Badge
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$dateFmt · $timeFmt · $shortId',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 8),
                AppBadge(
                  label: _actionLabel(e),
                  type: _actionBadgeType(e),
                  showDot: false,
                ),
              ],
            ),
            const SizedBox(height: 8),

            // User Avatar + Role + Module + Title & Summary
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: AppColors.primaryLighter,
                  child: Text(
                    _initials(e.actorName),
                    style: AppTypography.captionBold.copyWith(
                      color: AppColors.primaryDark,
                      fontSize: 11,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            e.actorName,
                            style: AppTypography.bodyMedium.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          AppBadge(
                            label: e.actorRole,
                            type: AppBadgeType.neutral,
                            showDot: false,
                          ),
                          AppBadge(
                            label: e.entityType.isNotEmpty
                                ? e.entityType
                                : e.module.label,
                            type: AppBadgeType.info,
                            showDot: false,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        e.actionTitle,
                        style: AppTypography.h4,
                      ),
                      if (recordLabel.isNotEmpty && recordLabel != e.actionTitle) ...[
                        const SizedBox(height: 2),
                        Text(
                          recordLabel,
                          style: AppTypography.captionBold.copyWith(
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ],
                      const SizedBox(height: 2),
                      Text(e.summary, style: AppTypography.bodySmall),
                    ],
                  ),
                ),
                Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  color: AppColors.textMuted,
                ),
              ],
            ),

            // Expandable Event Inspector ("What Changed" + "Event Details")
            if (_expanded) ...[
              const SizedBox(height: AppSpacing.sm),
              const Divider(height: 1),
              const SizedBox(height: AppSpacing.sm),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.detailLines.isNotEmpty ? 'LINE ITEMS' : 'WHAT CHANGED',
                      style: AppTypography.captionBold.copyWith(
                        letterSpacing: 0.6,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (e.detailLines.isNotEmpty)
                      ...e.detailLines.map(
                        (line) => Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text('• $line', style: AppTypography.bodySmall),
                        ),
                      )
                    else if (e.diffs.isNotEmpty)
                      ...e.diffs.map(
                        (d) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      d.field,
                                      style: AppTypography.captionBold,
                                    ),
                                  ),
                                  Flexible(
                                    child: Text(
                                      '${d.beforeValue} → ${d.afterValue}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.right,
                                      style: AppTypography.monoSmall.copyWith(
                                        color: AppColors.primaryDark,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.errorBg,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        'Was: ${d.beforeValue}',
                                        style: AppTypography.monoSmall.copyWith(
                                          color: AppColors.error,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 6),
                                    child: Icon(Icons.arrow_forward_rounded, size: 13),
                                  ),
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.successBg,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        'Changed to: ${d.afterValue}',
                                        style: AppTypography.monoSmall.copyWith(
                                          color: AppColors.primaryDark,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Text(
                        e.action == 'delete'
                            ? 'Record permanently removed / archived.'
                            : 'No field-level diffs reported for this event.',
                        style: AppTypography.caption,
                      ),
                    const Divider(height: 16),
                    Text(
                      'EVENT DETAILS',
                      style: AppTypography.captionBold.copyWith(
                        letterSpacing: 0.6,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _detailRow('Reference', e.actionTitle),
                    _detailRow(
                      'Record ID',
                      (e.recordUiId != null && e.recordUiId!.trim().isNotEmpty)
                          ? e.recordUiId!.trim()
                          : e.id,
                    ),
                    _detailRow('Performed By', '${e.actorName} (${e.actorRole})'),
                    if (e.customerName != null)
                      _detailRow('Customer', e.customerName!),
                    if (e.paymentSummary != null)
                      _detailRow('Payment', e.paymentSummary!),
                    _detailRow('Timestamp', fullTimeFmt),
                    _detailRow('Description', e.summary),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String val) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(label, style: AppTypography.caption),
          ),
          Expanded(
            child: Text(
              val,
              style: AppTypography.caption.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
