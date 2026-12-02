import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../employees/data/providers/employee_providers.dart';
import '../../data/models/settings_model.dart';
import '../../data/providers/settings_providers.dart';

class SubscriptionPlansScreen extends ConsumerStatefulWidget {
  const SubscriptionPlansScreen({super.key});

  @override
  ConsumerState<SubscriptionPlansScreen> createState() =>
      _SubscriptionPlansScreenState();
}

class _SubscriptionPlansScreenState
    extends ConsumerState<SubscriptionPlansScreen> {
  int _tab = 0; // 0: Plans & Add-ons, 1: Billing History
  SubscriptionCycle _selectedCycle = SubscriptionCycle.annual;
  final Map<String, int> _selectedAddons = <String, int>{};
  bool _busyTrial = false;
  static final _inr =
      NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

  int _planTier(String planId) {
    switch (planId) {
      case 'digital_store':
        return 1;
      case 'basic':
        return 2;
      case 'pro':
        return 3;
      default:
        return 1;
    }
  }

  /// Exact React `PricingPlansPage.tsx` proration calculation.
  double _computeDueToday(SubscriptionState sub, SubscriptionPlanItem target) {
    final targetPrice = target.priceForCycle(_selectedCycle);
    final isSubActive = sub.status == SubscriptionStatus.active;
    final daysLeft = math.max(
      1,
      sub.nextBillingDate.difference(DateTime.now()).inHours ~/ 24,
    );
    final daysCycle = switch (_selectedCycle) {
      SubscriptionCycle.biennial => 730,
      SubscriptionCycle.annual => 365,
      SubscriptionCycle.monthly => 30,
    };

    double due = 0;
    final curPlan = sub.availablePlans
        .where((p) => p.id == sub.activePlanId)
        .firstOrNull;
    final curPrice = curPlan?.priceForCycle(sub.cycle) ?? 0;

    if (isSubActive && target.id == sub.activePlanId) {
      due = 0;
    } else if (isSubActive && _planTier(target.id) > _planTier(sub.activePlanId)) {
      final curCredit = ((curPrice * daysLeft) / daysCycle).roundToDouble();
      final targetProrated =
          ((targetPrice * daysLeft) / daysCycle).roundToDouble();
      due = math.max(0, targetProrated - curCredit);
    } else {
      due = targetPrice;
    }

    for (final entry in _selectedAddons.entries) {
      final qty = entry.value;
      if (qty <= 0) continue;
      final addon = sub.availableAddons
          .where((a) => a.id == entry.key)
          .firstOrNull;
      if (addon == null) continue;
      final isCompBadge = addon.id == 'verified_badge' &&
          target.id == 'basic' &&
          (_selectedCycle == SubscriptionCycle.annual ||
              _selectedCycle == SubscriptionCycle.biennial);
      if (isCompBadge) continue;

      double addonTotal = addon.price * qty;
      if (addon.billingCycle == 'monthly') {
        if (_selectedCycle == SubscriptionCycle.annual) {
          addonTotal = addon.price * 10 * qty;
        } else if (_selectedCycle == SubscriptionCycle.biennial) {
          addonTotal = addon.price * 20 * qty;
        }
        if (isSubActive) {
          addonTotal = ((addonTotal * daysLeft) / daysCycle).roundToDouble();
        }
      } else if (addon.billingCycle == 'year' &&
          _selectedCycle == SubscriptionCycle.biennial) {
        addonTotal = addon.price * 2 * qty;
      }
      due += addonTotal;
    }

    return due;
  }

  Future<void> _confirmCancelRenewal() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update Auto-Renewal?'),
        content: const Text(
          'Your plan benefits remain active until the current billing period ends.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep Current'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(settingsRepositoryProvider).toggleCancelRenewal();
    ref.read(settingsDataVersionProvider.notifier).state++;
    ref.read(employeeDataVersionProvider.notifier).state++;
  }

  Future<void> _startTrial() async {
    if (_busyTrial) return;
    setState(() => _busyTrial = true);
    try {
      await ref.read(settingsRepositoryProvider).startFreeTrial(planId: 'basic');
      ref.read(settingsDataVersionProvider.notifier).state++;
      ref.read(employeeDataVersionProvider.notifier).state++;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('14-day Free Trial activated!'),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: AppColors.error),
      );
    } finally {
      if (mounted) setState(() => _busyTrial = false);
    }
  }

  Future<void> _openCheckoutSheet(
    SubscriptionState sub,
    SubscriptionPlanItem plan,
    double dueToday,
  ) async {
    final outcome = await AppBottomSheet.show<String>(
      context: context,
      title: 'Checkout · ${plan.name}',
      child: _SubscriptionCheckoutSheet(
        plan: plan,
        cycle: _selectedCycle,
        addons: Map<String, int>.from(_selectedAddons),
        dueToday: dueToday,
      ),
    );
    if (!mounted) return;
    if (outcome == 'verified') {
      ref.read(settingsDataVersionProvider.notifier).state++;
      ref.read(employeeDataVersionProvider.notifier).state++;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${plan.name} verified & activated.'),
          backgroundColor: AppColors.success,
        ),
      );
    } else if (outcome == 'cancelled') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Checkout cancelled. No charges were applied.'),
        ),
      );
    } else if (outcome == 'pending') {
      ref.read(settingsDataVersionProvider.notifier).state++;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Payment order remains pending verification. Complete server confirmation once payment finishes.',
          ),
        ),
      );
    }
  }

  Future<void> _shareTransactionPdf(SubscriptionTransaction tx) async {
    final shop = ref.read(authControllerProvider.select((s) => s.currentShop));
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'SUBSCRIPTION TAX INVOICE',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.Text('Merchant: ${shop?.name ?? 'Retail Store'}'),
            pw.Text('Receipt #: ${tx.receiptNo}'),
            pw.Text(
              'Date: ${DateFormat('dd MMM yyyy').format(tx.createdAt)}',
            ),
            pw.Divider(),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('${tx.planName} (${tx.cycle.label})'),
                pw.Text('INR ${tx.amount.toStringAsFixed(2)}'),
              ],
            ),
            pw.SizedBox(height: 6),
            pw.Text('GST / SAC Note: SAC 998314 (0% / Inclusive as billed)'),
            pw.Divider(),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'TOTAL PAID (${tx.status})',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
                pw.Text(
                  'INR ${tx.amount.toStringAsFixed(2)}',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    final Uint8List bytes = await doc.save();
    await Printing.sharePdf(
      bytes: bytes,
      filename: '${tx.receiptNo}.pdf',
    );
  }

  Future<void> _shareStatementPdf(SubscriptionState sub) async {
    final shop = ref.read(authControllerProvider.select((s) => s.currentShop));
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'BILLING STATEMENT OF ACCOUNT',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.Text('Merchant: ${shop?.name ?? 'Retail Store'}'),
            pw.Text('Current Plan: ${sub.planName} (${sub.status.label})'),
            pw.Divider(),
            if (sub.transactions.isEmpty)
              pw.Text('No subscription transactions recorded.')
            else
              ...sub.transactions.map(
                (t) => pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 4),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        '${DateFormat('dd MMM yyyy').format(t.createdAt)} - ${t.receiptNo} - ${t.planName}',
                      ),
                      pw.Text('INR ${t.amount.toStringAsFixed(2)} (${t.status})'),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    final Uint8List bytes = await doc.save();
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'inventq_billing_statement.pdf',
    );
  }

  @override
  Widget build(BuildContext context) {
    final subAsync = ref.watch(subscriptionStateProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Plans & Billing')),
      body: SafeArea(
        top: false,
        child: subAsync.when(
          data: (sub) => Column(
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
                      _segBtn(0, 'Plans & Add-ons'),
                      _segBtn(1, 'Billing History'),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: _tab == 0
                    ? _buildPlansTab(sub)
                    : _buildHistoryTab(sub),
              ),
            ],
          ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Error: $e')),
        ),
      ),
    );
  }

  Widget _segBtn(int idx, String label) {
    final active = _tab == idx;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _tab = idx),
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

  Widget _buildPlansTab(SubscriptionState sub) {
    final isActive = sub.status == SubscriptionStatus.active;
    final currentTier = _planTier(sub.activePlanId);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.primaryDarker, AppColors.primaryDark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(AppRadii.card),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AppBadge(label: sub.status.label, type: AppBadgeType.success),
                  const SizedBox(width: 8),
                  if (sub.cancelAtPeriodEnd)
                    const AppBadge(
                      label: 'Ends at Renewal',
                      type: AppBadgeType.warning,
                      showDot: false,
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(sub.planName, style: AppTypography.h2.copyWith(color: Colors.white)),
              const SizedBox(height: 4),
              Text(
                'Next billing: ${DateFormat('dd MMM yyyy').format(sub.nextBillingDate)} (${sub.cycle.label})',
                style: AppTypography.caption.copyWith(color: AppColors.primaryLight),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (sub.status == SubscriptionStatus.active ||
                      sub.status == SubscriptionStatus.trialing)
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(color: Colors.white.withValues(alpha: 0.4)),
                      ),
                      onPressed: _confirmCancelRenewal,
                      child: Text(
                        sub.cancelAtPeriodEnd
                            ? 'Resume Auto-Renewal'
                            : 'Cancel Auto-Renewal',
                      ),
                    ),
                  if (sub.trialAvailable)
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.primaryDark,
                      ),
                      onPressed: _busyTrial ? null : _startTrial,
                      child: Text(
                        _busyTrial ? 'Starting...' : 'Start 14-Day Trial',
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Live Plan Usage', style: AppTypography.h4),
              const SizedBox(height: AppSpacing.md),
              _usageMeter('Team Members', sub.usage.currentUsers, sub.usage.maxUsers),
              _usageMeter('Catalog SKUs', sub.usage.currentSkus, sub.usage.maxSkus),
              _usageMeter('Store Locations', sub.usage.currentLocations, sub.usage.maxLocations),
              _usageMeter(
                'Digital Stores',
                sub.usage.currentDigitalStores,
                sub.usage.maxDigitalStores,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text('Compare & Upgrade Plans', style: AppTypography.h4),
        const SizedBox(height: AppSpacing.sm),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: SubscriptionCycle.values.map((c) {
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(c.label),
                  selected: _selectedCycle == c,
                  selectedColor: AppColors.primaryLighter,
                  onSelected: (_) => setState(() => _selectedCycle = c),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (sub.availableAddons.isNotEmpty) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Optional Capacity Add-ons', style: AppTypography.h4),
                const SizedBox(height: 6),
                ...sub.availableAddons.map((addon) {
                  final qty = _selectedAddons[addon.id] ?? 0;
                  final isComplimentary = addon.id == 'verified_badge' &&
                      (_selectedCycle == SubscriptionCycle.annual ||
                          _selectedCycle == SubscriptionCycle.biennial);
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(addon.name, style: AppTypography.bodyMedium),
                              Text(
                                isComplimentary
                                    ? 'FREE with Basic Annual / 2-Year'
                                    : '${_inr.format(addon.price)} / ${addon.billingCycle}',
                                style: AppTypography.caption,
                              ),
                            ],
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              onPressed: qty > 0
                                  ? () => setState(
                                        () => _selectedAddons[addon.id] = qty - 1,
                                      )
                                  : null,
                              icon: const Icon(Icons.remove_circle_outline, size: 20),
                            ),
                            Text('$qty', style: AppTypography.monoBold),
                            IconButton(
                              onPressed: qty < addon.maxQuantity
                                  ? () => setState(
                                        () => _selectedAddons[addon.id] = qty + 1,
                                      )
                                  : null,
                              icon: const Icon(Icons.add_circle_outline, size: 20),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        ...sub.availablePlans.map((plan) {
          final isCurrent = plan.id == sub.activePlanId;
          final isDowngrade = isActive && _planTier(plan.id) < currentTier;
          final hasSelectedAddons =
              _selectedAddons.values.any((q) => q > 0);
          final canCheckout =
              !isDowngrade && (!isCurrent || hasSelectedAddons);
          final price = plan.priceForCycle(_selectedCycle);
          final dueToday = _computeDueToday(sub, plan);

          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: AppCard(
              borderColor: isCurrent ? AppColors.primary : AppColors.border,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(plan.name, style: AppTypography.h3)),
                      if (plan.badge != null)
                        AppBadge(
                          label: plan.badge!,
                          type: AppBadgeType.warning,
                          showDot: false,
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(plan.tagline, style: AppTypography.caption),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    '${_inr.format(price)} / ${_selectedCycle.shortUnit}',
                    style: AppTypography.h2.copyWith(color: AppColors.primary),
                  ),
                  Text(
                    price > 0 ? '+ 18% GST applicable at checkout' : 'No tax required',
                    style: AppTypography.caption,
                  ),
                  if (canCheckout && dueToday != price) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Prorated due today: ${_inr.format(dueToday)}',
                      style: AppTypography.captionBold.copyWith(
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  ...plan.features.map(
                    (f) => Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_outline_rounded,
                            size: 14,
                            color: AppColors.success,
                          ),
                          const SizedBox(width: 6),
                          Expanded(child: Text(f, style: AppTypography.bodySmall)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppButton(
                    text: isDowngrade
                        ? 'Downgrade Disabled Mid-Cycle'
                        : (isCurrent && !hasSelectedAddons)
                            ? 'Current Plan'
                            : (isCurrent
                                ? 'Purchase Selected Add-ons'
                                : 'Upgrade / Checkout'),
                    isFullWidth: true,
                    variant:
                        canCheckout ? AppButtonVariant.primary : AppButtonVariant.outline,
                    onPressed: canCheckout
                        ? () => _openCheckoutSheet(sub, plan, dueToday)
                        : null,
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildHistoryTab(SubscriptionState sub) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Row(
          children: [
            _historyStatCard('Active Plan', sub.planName),
            const SizedBox(width: 8),
            _historyStatCard(
              'Next Renewal',
              DateFormat('dd MMM yy').format(sub.nextBillingDate),
            ),
            const SizedBox(width: 8),
            _historyStatCard('Invoices', '${sub.transactions.length}'),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Payment History', style: AppTypography.h4),
            OutlinedButton.icon(
              onPressed: () => _shareStatementPdf(sub),
              icon: const Icon(Icons.download_outlined, size: 16),
              label: const Text('Statement PDF'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (sub.transactions.isEmpty)
          AppCard(
            child: Text(
              'No billing transactions recorded yet.',
              style: AppTypography.bodySmall,
            ),
          )
        else
          ...sub.transactions.map(
            (tx) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tx.planName, style: AppTypography.h4),
                          Text(
                            '${tx.receiptNo} · ${DateFormat('dd MMM yyyy').format(tx.createdAt)}',
                            style: AppTypography.caption,
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(_inr.format(tx.amount), style: AppTypography.monoBold),
                        AppBadge(
                          label: tx.status,
                          type: AppBadgeType.success,
                          showDot: false,
                        ),
                      ],
                    ),
                    IconButton(
                      tooltip: 'Share GST Tax Invoice PDF',
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
                      onPressed: () => _shareTransactionPdf(tx),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _historyStatCard(String label, String value) {
    return Expanded(
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppTypography.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text(
              value,
              style: AppTypography.h4.copyWith(color: AppColors.primaryDark),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _usageMeter(String label, int current, int max) {
    final ratio = max <= 0 ? 0.0 : (current / max).clamp(0.0, 1.0);
    final barColor = ratio >= 1.0
        ? AppColors.error
        : ratio >= 0.8
            ? AppColors.warning
            : AppColors.success;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text(label, style: AppTypography.bodySmall)),
              Text('$current / $max', style: AppTypography.monoBold),
            ],
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: ratio,
            minHeight: 6,
            borderRadius: BorderRadius.circular(4),
            backgroundColor: AppColors.surfaceMuted,
            color: barColor,
          ),
        ],
      ),
    );
  }
}

class _SubscriptionCheckoutSheet extends ConsumerStatefulWidget {
  final SubscriptionPlanItem plan;
  final SubscriptionCycle cycle;
  final Map<String, int> addons;
  final double dueToday;

  const _SubscriptionCheckoutSheet({
    required this.plan,
    required this.cycle,
    required this.addons,
    required this.dueToday,
  });

  @override
  ConsumerState<_SubscriptionCheckoutSheet> createState() =>
      _SubscriptionCheckoutSheetState();
}

class _SubscriptionCheckoutSheetState
    extends ConsumerState<_SubscriptionCheckoutSheet> {
  RazorpayOrderInit? _order;
  final _paymentIdCtrl = TextEditingController();
  final _signatureCtrl = TextEditingController();
  bool _loading = false;
  bool _verified = false;
  String? _error;

  @override
  void dispose() {
    _paymentIdCtrl.dispose();
    _signatureCtrl.dispose();
    super.dispose();
  }

  Future<void> _initiateAndVerify() async {
    if (_loading || _verified) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(settingsRepositoryProvider);
      final order = _order ??
          await repo.createRazorpayOrder(
            planId: widget.plan.id,
            cycle: widget.cycle,
            addons: widget.addons,
          );
      if (order.orderId.trim().isEmpty) {
        throw StateError('Backend did not return a valid Razorpay order ID.');
      }

      if (order.mockPayment) {
        await repo.verifyRazorpayPayment(
          planId: widget.plan.id,
          cycle: widget.cycle,
          addons: widget.addons,
          orderId: order.orderId,
          paymentId: 'pay_mock_${DateTime.now().millisecondsSinceEpoch}',
          signature: 'mock_sig_valid',
        );
        _verified = true;
        if (!mounted) return;
        Navigator.of(context).pop('verified');
        return;
      }

      if (_order == null) {
        if (!mounted) return;
        setState(() {
          _order = order;
          _loading = false;
        });
        return;
      }

      if (_paymentIdCtrl.text.trim().isEmpty ||
          _signatureCtrl.text.trim().isEmpty) {
        setState(() {
          _error =
              'Enter the verified Razorpay payment ID and signature before confirmation.';
          _loading = false;
        });
        return;
      }

      await repo.verifyRazorpayPayment(
        planId: widget.plan.id,
        cycle: widget.cycle,
        addons: widget.addons,
        orderId: order.orderId,
        paymentId: _paymentIdCtrl.text.trim(),
        signature: _signatureCtrl.text.trim(),
      );
      _verified = true;
      if (!mounted) return;
      Navigator.of(context).pop('verified');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e
            .toString()
            .replaceFirst('Invalid argument(s): ', '')
            .replaceFirst('Bad state: ', '');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final inr =
        NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            AppCard(
              backgroundColor: AppColors.primaryLighter,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.plan.name, style: AppTypography.h4),
                        Text(widget.cycle.label, style: AppTypography.caption),
                      ],
                    ),
                  ),
                  Text(
                    inr.format(widget.dueToday),
                    style: AppTypography.h2.copyWith(color: AppColors.primaryDark),
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.errorBg,
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                ),
                child: Text(
                  _error!,
                  style: AppTypography.caption.copyWith(color: AppColors.error),
                ),
              ),
            ],
            if (_order != null && !_order!.mockPayment) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.warningBg,
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                ),
                child: Text(
                  'Pending Verification · Order ID: ${_order!.orderId}\nNative razorpay_flutter SDK is not bundled; enter server-issued Razorpay payment ID & signature to complete backend verification:',
                  style: AppTypography.caption,
                ),
              ),
              const SizedBox(height: 10),
              AppTextField(
                label: 'Razorpay Payment ID *',
                controller: _paymentIdCtrl,
              ),
              const SizedBox(height: 8),
              AppTextField(
                label: 'Razorpay Signature *',
                controller: _signatureCtrl,
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            AppButton(
              text: _order == null
                  ? 'Proceed to Checkout'
                  : 'Verify Payment on Server',
              isFullWidth: true,
              isLoading: _loading,
              onPressed: (_loading || _verified) ? null : _initiateAndVerify,
            ),
            const SizedBox(height: AppSpacing.xs),
            TextButton(
              onPressed: _loading
                  ? null
                  : () => Navigator.of(context).pop(
                        _order == null ? 'cancelled' : 'pending',
                      ),
              child: Text(
                _order == null
                    ? 'Cancel Checkout'
                    : 'Leave Pending / Cancel',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
