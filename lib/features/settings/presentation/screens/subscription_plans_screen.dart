import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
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

class _CheckoutLineItem {
  final String label;
  final String detail;
  final double amount;
  final bool isCredit;
  final bool isComplimentary;

  const _CheckoutLineItem({
    required this.label,
    required this.detail,
    required this.amount,
    this.isCredit = false,
    this.isComplimentary = false,
  });
}

class _BillingSummary {
  final SubscriptionPlanItem targetPlan;
  final double planDue;
  final double prorationCredit;
  final double addonsDue;
  final double subtotal;
  final double gstAmount;
  final double totalWithGst;
  final List<_CheckoutLineItem> lines;
  final bool hasChanges;

  const _BillingSummary({
    required this.targetPlan,
    required this.planDue,
    required this.prorationCredit,
    required this.addonsDue,
    required this.subtotal,
    required this.gstAmount,
    required this.totalWithGst,
    required this.lines,
    required this.hasChanges,
  });
}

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
  String? _selectedPlanId;
  final Map<String, int> _selectedAddons = <String, int>{};
  final ScrollController _plansScrollCtrl = ScrollController();
  final GlobalKey _plansAnchorKey = GlobalKey();
  final GlobalKey _addonsAnchorKey = GlobalKey();
  bool _busyTrial = false;
  bool _busyCancel = false;

  static final _inr = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );
  static final _inrDec = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  @override
  void dispose() {
    _plansScrollCtrl.dispose();
    super.dispose();
  }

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

  bool _isVerifiedBadgeComplimentary(
    SubscriptionState sub,
    String targetPlanId,
    SubscriptionCycle cycle,
  ) {
    final offerAvailable =
        sub.promotionalOffers?.items.any(
          (i) => i.isComplimentary && i.available,
        ) ??
        true;
    return offerAvailable &&
        targetPlanId == 'basic' &&
        (cycle == SubscriptionCycle.annual || cycle == SubscriptionCycle.biennial);
  }

  double _planCyclePrice(SubscriptionPlanItem plan, SubscriptionCycle cycle) {
    if (cycle == SubscriptionCycle.biennial && plan.biennialPrice <= 0) {
      return plan.id == 'basic' ? 5999 : plan.annualPrice * 2;
    }
    return plan.priceForCycle(cycle);
  }

  _BillingSummary _calculateSummary(SubscriptionState sub) {
    final activePlan =
        sub.availablePlans.where((p) => p.id == sub.activePlanId).firstOrNull ??
        sub.availablePlans.first;
    final targetPlan = _selectedPlanId != null
        ? sub.availablePlans
                  .where((p) => p.id == _selectedPlanId)
                  .firstOrNull ??
              activePlan
        : activePlan;

    final isSubActive = sub.status == SubscriptionStatus.active;
    final isExpired = sub.status == SubscriptionStatus.expired;
    final planChanged = _selectedPlanId != null && _selectedPlanId != sub.activePlanId;
    final cycleChanged = _selectedPlanId != null && _selectedCycle != sub.cycle;
    final shouldChargePlan =
        _selectedPlanId != null &&
        (!isSubActive || planChanged || cycleChanged || isExpired);

    final daysLeft = math.max(
      1,
      sub.nextBillingDate.difference(DateTime.now()).inHours ~/ 24,
    );
    final daysCycle = switch (_selectedCycle) {
      SubscriptionCycle.biennial => 730,
      SubscriptionCycle.annual => 365,
      SubscriptionCycle.monthly => 30,
    };

    double planDue = 0;
    double prorationCredit = 0;
    final lines = <_CheckoutLineItem>[];

    if (shouldChargePlan) {
      final targetPrice = _planCyclePrice(targetPlan, _selectedCycle);
      final curPrice = _planCyclePrice(activePlan, sub.cycle);
      if (isSubActive && _planTier(targetPlan.id) > _planTier(sub.activePlanId)) {
        final credit = ((curPrice * daysLeft) / daysCycle).roundToDouble();
        final proratedTarget = ((targetPrice * daysLeft) / daysCycle)
            .roundToDouble();
        prorationCredit = credit;
        planDue = math.max(0, proratedTarget - credit);
        lines.add(
          _CheckoutLineItem(
            label: '${targetPlan.name} (${_selectedCycle.label})',
            detail: 'Prorated upgrade ($daysLeft days left)',
            amount: planDue,
          ),
        );
        if (credit > 0) {
          lines.add(
            _CheckoutLineItem(
              label: '${activePlan.name} unused credit',
              detail: 'Applied to upgrade',
              amount: credit,
              isCredit: true,
            ),
          );
        }
      } else {
        planDue = targetPrice;
        lines.add(
          _CheckoutLineItem(
            label: '${targetPlan.name} (${_selectedCycle.label})',
            detail: isExpired ? 'Plan renewal' : 'Subscription plan',
            amount: planDue,
          ),
        );
      }
    }

    double addonsDue = 0;
    final compBadge = _isVerifiedBadgeComplimentary(
      sub,
      targetPlan.id,
      _selectedCycle,
    );
    for (final entry in _selectedAddons.entries) {
      final qty = entry.value;
      if (qty <= 0) continue;
      final addon = sub.availableAddons
          .where((a) => a.id == entry.key)
          .firstOrNull;
      if (addon == null) continue;

      if (addon.id == 'verified_badge' && compBadge) {
        lines.add(
          _CheckoutLineItem(
            label: addon.name,
            detail: 'First 100 Basic offer · Pending verification',
            amount: 0,
            isComplimentary: true,
          ),
        );
        continue;
      }

      double unitTotal = addon.price * qty;
      if (addon.billingCycle == 'monthly') {
        if (_selectedCycle == SubscriptionCycle.annual) {
          unitTotal = addon.price * 10 * qty;
        } else if (_selectedCycle == SubscriptionCycle.biennial) {
          unitTotal = addon.price * 20 * qty;
        }
        if (isSubActive) {
          unitTotal = ((unitTotal * daysLeft) / daysCycle).roundToDouble();
        }
      } else if (addon.billingCycle == 'year' &&
          _selectedCycle == SubscriptionCycle.biennial) {
        unitTotal = addon.price * 2 * qty;
      }
      addonsDue += unitTotal;
      lines.add(
        _CheckoutLineItem(
          label: '${addon.name} × $qty',
          detail: isSubActive && addon.billingCycle == 'monthly'
              ? 'Prorated add-on ($daysLeft days)'
              : 'Billed ${addon.billingCycle == 'year' ? 'yearly' : _selectedCycle.label.toLowerCase()}',
          amount: unitTotal,
        ),
      );
    }

    if (compBadge && !(_selectedAddons['verified_badge'] != null && _selectedAddons['verified_badge']! > 0)) {
      if (_selectedPlanId == 'basic') {
        lines.add(
          const _CheckoutLineItem(
            label: 'Verified Business Badge',
            detail: 'Complimentary with Basic · Requires verification',
            amount: 0,
            isComplimentary: true,
          ),
        );
      }
    }

    final subtotal = planDue + addonsDue;
    final gstRate = sub.gstRate > 0 ? sub.gstRate : 18.0;
    final gstAmount = double.parse(
      (subtotal * (gstRate / 100.0)).toStringAsFixed(2),
    );
    final totalWithGst = double.parse((subtotal + gstAmount).toStringAsFixed(2));
    final hasAddonSelected = _selectedAddons.values.any((q) => q > 0);
    final hasChanges =
        shouldChargePlan || hasAddonSelected || (_selectedPlanId != null && isExpired);

    return _BillingSummary(
      targetPlan: targetPlan,
      planDue: planDue,
      prorationCredit: prorationCredit,
      addonsDue: addonsDue,
      subtotal: subtotal,
      gstAmount: gstAmount,
      totalWithGst: totalWithGst,
      lines: lines,
      hasChanges: hasChanges,
    );
  }

  int _maxAnnualSavingsPercent(List<SubscriptionPlanItem> plans) {
    var best = 0;
    for (final p in plans) {
      final monthlyYear = p.monthlyPrice * 12;
      if (monthlyYear > 0 && p.annualPrice < monthlyYear) {
        final pct = (((monthlyYear - p.annualPrice) / monthlyYear) * 100)
            .round();
        if (pct > best) best = pct;
      }
    }
    return best;
  }

  int _maxBiennialSavingsPercent(List<SubscriptionPlanItem> plans) {
    var best = 0;
    for (final p in plans) {
      final monthlyTwoYears = p.monthlyPrice * 24;
      final bPrice = _planCyclePrice(p, SubscriptionCycle.biennial);
      if (monthlyTwoYears > 0 && bPrice < monthlyTwoYears) {
        final pct = (((monthlyTwoYears - bPrice) / monthlyTwoYears) * 100)
            .round();
        if (pct > best) best = pct;
      }
    }
    return best;
  }

  String _planCycleSavingsSubtitle(
    SubscriptionPlanItem plan,
    SubscriptionCycle cycle,
  ) {
    if (cycle == SubscriptionCycle.monthly) return 'Billed monthly';
    if (cycle == SubscriptionCycle.annual) {
      if ((plan.annualSavingsText ?? '').trim().isNotEmpty) {
        return 'Billed annually · ${plan.annualSavingsText}';
      }
      final full = plan.monthlyPrice * 12;
      if (full > 0 && plan.annualPrice < full) {
        final pct = (((full - plan.annualPrice) / full) * 100).round();
        return 'Billed annually · Save $pct% vs ${_inr.format(full)} monthly';
      }
      return 'Billed annually';
    }
    if ((plan.biennialSavingsText ?? '').trim().isNotEmpty) {
      return 'Billed for 2 years · ${plan.biennialSavingsText}';
    }
    final bPrice = _planCyclePrice(plan, SubscriptionCycle.biennial);
    final full2yr = plan.monthlyPrice * 24;
    if (full2yr > 0 && bPrice < full2yr) {
      final pct = (((full2yr - bPrice) / full2yr) * 100).round();
      return 'Billed for 2 years · Save $pct% vs ${_inr.format(full2yr)} monthly';
    }
    return 'Billed every 2 years';
  }

  void _scrollToSection(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _adjustAddonQty(SubscriptionAddonItem addon, int delta) {
    if (!addon.isEligible) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            addon.eligibilityNote ??
                '${addon.name} is not eligible on the current selection.',
          ),
        ),
      );
      return;
    }
    setState(() {
      if (addon.type == 'badge' || addon.maxQuantity == 1) {
        final cur = _selectedAddons[addon.id] ?? 0;
        final next = cur > 0 ? 0 : 1;
        if (next == 0) {
          _selectedAddons.remove(addon.id);
        } else {
          _selectedAddons[addon.id] = 1;
        }
        return;
      }
      final cur = _selectedAddons[addon.id] ?? 0;
      final next = (cur + delta).clamp(addon.minQuantity, addon.maxQuantity);
      if (next <= 0) {
        _selectedAddons.remove(addon.id);
      } else {
        _selectedAddons[addon.id] = next;
      }
    });
  }

  Future<void> _confirmCancelRenewal(bool currentlyCancelling) async {
    if (_busyCancel) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          currentlyCancelling ? 'Resume Auto-Renewal?' : 'Cancel Auto-Renewal?',
        ),
        content: Text(
          currentlyCancelling
              ? 'Your subscription will automatically renew on the next billing date.'
              : 'Your plan benefits remain active until the end of the current billing period.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep Current'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: currentlyCancelling
                  ? AppColors.primary
                  : AppColors.error,
            ),
            child: Text(currentlyCancelling ? 'Resume' : 'Confirm Cancel'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyCancel = true);
    try {
      await ref.read(settingsRepositoryProvider).toggleCancelRenewal();
      ref.read(settingsDataVersionProvider.notifier).state++;
      ref.read(employeeDataVersionProvider.notifier).state++;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            currentlyCancelling
                ? 'Auto-renewal resumed.'
                : 'Auto-renewal turned off.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: AppColors.error),
      );
    } finally {
      if (mounted) setState(() => _busyCancel = false);
    }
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
    _BillingSummary summary,
  ) async {
    final outcome = await AppBottomSheet.show<String>(
      context: context,
      title: 'Checkout · ${summary.targetPlan.name}',
      child: _SubscriptionCheckoutSheet(
        plan: summary.targetPlan,
        cycle: _selectedCycle,
        addons: Map<String, int>.from(_selectedAddons),
        gstRate: sub.gstRate > 0 ? sub.gstRate : 18.0,
        summary: summary,
      ),
    );
    if (!mounted) return;
    if (outcome == 'verified') {
      setState(() {
        _selectedPlanId = null;
        _selectedAddons.clear();
      });
      ref.read(settingsDataVersionProvider.notifier).state++;
      ref.read(employeeDataVersionProvider.notifier).state++;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${summary.targetPlan.name} verified & activated.'),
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

  Future<void> _downloadOrShareInvoice(SubscriptionTransaction tx) async {
    if ((tx.invoiceUrl ?? '').trim().isNotEmpty) {
      final uri = Uri.tryParse(tx.invoiceUrl!.trim());
      if (uri != null && await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
    }
    await _shareTransactionPdf(tx);
  }

  Future<void> _shareTransactionPdf(SubscriptionTransaction tx) async {
    final shop = ref.read(authControllerProvider.select((s) => s.currentShop));
    final subtotal = tx.gstAmount > 0 ? (tx.amount - tx.gstAmount) : tx.amount;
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
            if ((shop?.id ?? '').isNotEmpty) pw.Text('Store ID: ${shop!.id}'),
            pw.Text('Receipt #: ${tx.receiptNo}'),
            if ((tx.paymentReference ?? '').isNotEmpty)
              pw.Text('Payment Ref: ${tx.paymentReference}'),
            pw.Text(
              'Date: ${DateFormat('dd MMM yyyy').format(tx.createdAt)}',
            ),
            pw.Divider(),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('${tx.planName} (${tx.cycle.label})'),
                pw.Text('INR ${subtotal.toStringAsFixed(2)}'),
              ],
            ),
            for (final addon in tx.addons) ...[
              pw.SizedBox(height: 4),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('${addon.quantity}x ${addon.name} (${addon.billingCycle})'),
                  pw.Text('INR ${addon.price.toStringAsFixed(2)}'),
                ],
              ),
            ],
            pw.SizedBox(height: 8),
            if (tx.gstAmount > 0) ...[
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Taxes (GST)'),
                  pw.Text('INR ${tx.gstAmount.toStringAsFixed(2)}'),
                ],
              ),
            ] else
              pw.Text(tx.taxNote ?? 'SAC 998314 · Taxes as applicable'),
            pw.Divider(),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'TOTAL (${tx.status})',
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
                      pw.Expanded(
                        child: pw.Text(
                          '${DateFormat('dd MMM yyyy').format(t.createdAt)} · ${t.receiptNo} · ${t.planName}',
                        ),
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
          data: (sub) {
            final summary = _calculateSummary(sub);
            return Column(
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
                        _segBtn(
                          1,
                          'Billing History',
                          count: sub.transactions.length,
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: _tab == 0
                      ? _buildPlansTab(sub, summary)
                      : _buildHistoryTab(sub),
                ),
                if (_tab == 0 && summary.hasChanges)
                  _buildStickyCheckoutBar(sub, summary),
              ],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.cloud_off_outlined,
                    size: 42,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Unable to load subscription details',
                    style: AppTypography.h4,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$e',
                    style: AppTypography.caption,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  AppButton(
                    text: 'Retry',
                    onPressed: () => ref.invalidate(subscriptionStateProvider),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _segBtn(int idx, String label, {int? count}) {
    final active = _tab == idx;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _tab = idx),
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            boxShadow: active ? AppShadows.subtle : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTypography.buttonSmall.copyWith(
                    color: active ? AppColors.primaryDark : AppColors.textSecondary,
                  ),
                ),
              ),
              if (count != null && count > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLighter,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    '$count',
                    style: AppTypography.captionBold.copyWith(
                      color: AppColors.primaryDark,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPlansTab(SubscriptionState sub, _BillingSummary summary) {
    final annualMaxPct = _maxAnnualSavingsPercent(sub.availablePlans);
    final biennialMaxPct = _maxBiennialSavingsPercent(sub.availablePlans);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(subscriptionStateProvider);
        await ref.read(subscriptionStateProvider.future);
      },
      child: ListView(
        controller: _plansScrollCtrl,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          _buildOverviewCard(sub),
          const SizedBox(height: AppSpacing.md),
          _buildUsageCard(sub),
          const SizedBox(height: AppSpacing.lg),
          // Section C: Billing Cycle Selector
          Column(
            key: _plansAnchorKey,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Choose your plan', style: AppTypography.h3),
              const SizedBox(height: 2),
              Text(
                '14-day free trial included · All prices + ${sub.gstRate.toStringAsFixed(0)}% GST',
                style: AppTypography.caption,
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildCycleSelector(annualMaxPct, biennialMaxPct),
          const SizedBox(height: AppSpacing.md),
          // Section D: Plan Cards
          ...sub.availablePlans.map(
            (plan) => _buildPlanCard(sub, plan),
          ),
          // Section E: First 100 Retailers Offers
          if (sub.promotionalOffers != null && sub.promotionalOffers!.hasOffers)
            _buildPromotionalOffersSection(sub),
          // Section F: Optional Add-ons
          if (sub.availableAddons.isNotEmpty)
            _buildAddonsSection(sub, summary.targetPlan),
          const SizedBox(height: AppSpacing.sm),
          if ((sub.marketplacePolicy ?? '').trim().isNotEmpty)
            _buildMarketplaceNotice(sub.marketplacePolicy!),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'All prices are exclusive of applicable taxes (${sub.gstRate.toStringAsFixed(0)}% GST). Pricing and included limits may be updated before general availability.',
            style: AppTypography.caption.copyWith(color: AppColors.textMuted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewCard(SubscriptionState sub) {
    final activePlan = sub.availablePlans
        .where((p) => p.id == sub.activePlanId)
        .firstOrNull;
    final price = sub.basePrice > 0
        ? sub.basePrice
        : (activePlan?.priceForCycle(sub.cycle) ?? 0);
    final dateFmt = DateFormat('dd MMM yyyy').format(sub.nextBillingDate);

    final isExpired = sub.status == SubscriptionStatus.expired;
    final isPastDue = sub.status == SubscriptionStatus.pastDue;
    final isPending = sub.status == SubscriptionStatus.pending;
    final isTrialing = sub.status == SubscriptionStatus.trialing;
    final isCancelled =
        sub.status == SubscriptionStatus.cancelled || sub.cancelAtPeriodEnd;

    final statusType = switch (sub.status) {
      SubscriptionStatus.active => AppBadgeType.success,
      SubscriptionStatus.trialing => AppBadgeType.info,
      SubscriptionStatus.pending => AppBadgeType.warning,
      SubscriptionStatus.pastDue => AppBadgeType.warning,
      SubscriptionStatus.cancelled => AppBadgeType.neutral,
      SubscriptionStatus.expired => AppBadgeType.error,
    };

    final gradientColors = isExpired
        ? const [Color(0xFFB91C1C), Color(0xFF7F1D1D)]
        : const [Color(0xFF0A3D28), AppColors.primaryDark];

    final renewalLine = isExpired
        ? 'Expired on $dateFmt — Renew to resume store operations'
        : isPending
        ? 'Payment pending verification · Period reference $dateFmt'
        : isTrialing
        ? '14-day free trial active until $dateFmt'
        : isCancelled
        ? 'Active until $dateFmt · Auto-renewal turned off'
        : 'Renews automatically on $dateFmt';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
        ),
        borderRadius: BorderRadius.circular(AppRadii.container),
        boxShadow: AppShadows.elevated,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isExpired ? 'EXPIRED SUBSCRIPTION' : 'CURRENT SUBSCRIPTION',
                  style: AppTypography.captionBold.copyWith(
                    color: Colors.white70,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              AppBadge(label: sub.status.label, type: statusType),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            sub.planName,
            style: AppTypography.h2.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 6),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                '${_inr.format(price)} / ${sub.cycle.shortUnit}',
                style: AppTypography.h3.copyWith(color: Colors.white),
              ),
              Text(
                '+ ${sub.gstRate.toStringAsFixed(0)}% GST',
                style: AppTypography.caption.copyWith(color: Colors.white70),
              ),
              if (sub.isVerifiedBadgeActive)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Colors.white30),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.verified_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Verified Badge',
                        style: AppTypography.captionBold.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (sub.activeAddonItems.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: sub.activeAddonItems
                  .map(
                    (a) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                      ),
                      child: Text(
                        '${a.name} ×${a.quantity}',
                        style: AppTypography.captionBold.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          const SizedBox(height: 12),
          Divider(color: Colors.white.withValues(alpha: 0.16), height: 1),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                isExpired || isPastDue
                    ? Icons.warning_amber_rounded
                    : Icons.event_available_outlined,
                size: 15,
                color: Colors.white70,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  renewalLine,
                  style: AppTypography.caption.copyWith(color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton(
                onPressed: () {
                  if (isExpired && activePlan != null) {
                    setState(() => _selectedPlanId = activePlan.id);
                    _openCheckoutSheet(sub, _calculateSummary(sub));
                  } else {
                    _scrollToSection(_plansAnchorKey);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: isExpired
                      ? const Color(0xFFB91C1C)
                      : AppColors.primaryDark,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  textStyle: AppTypography.buttonSmall,
                ),
                child: Text(
                  isExpired
                      ? 'Renew ${sub.planName}'
                      : (isPastDue || isPending
                            ? 'Complete Payment'
                            : 'Upgrade / Change Plan'),
                ),
              ),
              OutlinedButton(
                onPressed: () => setState(() => _tab = 1),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  textStyle: AppTypography.buttonSmall,
                ),
                child: const Text('Billing History'),
              ),
              if (!isExpired && sub.status != SubscriptionStatus.cancelled)
                OutlinedButton(
                  onPressed: _busyCancel
                      ? null
                      : () => _confirmCancelRenewal(sub.cancelAtPeriodEnd),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.35),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    textStyle: AppTypography.buttonSmall,
                  ),
                  child: Text(
                    sub.cancelAtPeriodEnd
                        ? 'Resume Auto-Renewal'
                        : 'Cancel Auto-Renewal',
                  ),
                ),
              if (sub.trialAvailable && !isTrialing)
                ElevatedButton(
                  onPressed: _busyTrial ? null : _startTrial,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFACC15),
                    foregroundColor: const Color(0xFF1F2937),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    textStyle: AppTypography.buttonSmall,
                  ),
                  child: Text(
                    _busyTrial ? 'Starting Trial...' : 'Start 14-Day Free Trial',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUsageCard(SubscriptionState sub) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Usage Overview', style: AppTypography.h4)),
              Text(
                'Live limits',
                style: AppTypography.caption.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _usageMeter(
            sub,
            label: 'Products (SKUs)',
            icon: Icons.inventory_2_outlined,
            used: sub.usage.currentSkus,
            max: sub.usage.maxSkus,
            addonId: 'sku_expansion',
            addonCta: '+ Add SKU expansion',
          ),
          const Divider(height: 20),
          _usageMeter(
            sub,
            label: 'Team Members',
            icon: Icons.group_outlined,
            used: sub.usage.currentUsers,
            max: sub.usage.maxUsers,
            addonId: 'extra_user',
            addonCta: '+ Add a user',
          ),
          const Divider(height: 20),
          _usageMeter(
            sub,
            label: 'Store Locations',
            icon: Icons.storefront_outlined,
            used: sub.usage.currentLocations,
            max: sub.usage.maxLocations,
            addonId: 'extra_store',
            addonCta: '+ Add a location',
          ),
          const Divider(height: 20),
          _usageMeter(
            sub,
            label: 'Digital Stores',
            icon: Icons.language_outlined,
            used: sub.usage.currentDigitalStores,
            max: sub.usage.maxDigitalStores,
          ),
        ],
      ),
    );
  }

  Widget _usageMeter(
    SubscriptionState sub, {
    required String label,
    required IconData icon,
    required int used,
    required int? max,
    String? addonId,
    String? addonCta,
  }) {
    final isUnlimited = max != null && max < 0;
    final isMissing = max == null;
    final safeMax = (max != null && max > 0) ? max : 1;
    final ratio = (isUnlimited || isMissing) ? 0.0 : (used / safeMax).clamp(0.0, 1.0);
    final isFull = !isUnlimited && !isMissing && used >= safeMax;
    final isNear = !isUnlimited && !isMissing && !isFull && ratio >= 0.8;

    final barColor = isFull
        ? TransactionTypeColors.purchaseReturn.dot!
        : (isNear
              ? TransactionTypeColors.adjustment.dot!
              : TransactionTypeColors.purchase.dot!);

    final rightValue = isUnlimited
        ? '$used / Unlimited'
        : (isMissing ? '$used · Not configured' : '$used / $max');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: AppColors.textMuted),
            const SizedBox(width: 6),
            Expanded(child: Text(label, style: AppTypography.captionBold)),
            Text(
              rightValue,
              style: AppTypography.captionBold.copyWith(
                color: isFull
                    ? TransactionTypeColors.purchaseReturn.text
                    : AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (!isUnlimited && !isMissing)
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 7,
              backgroundColor: AppColors.surfaceMuted,
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          )
        else
          Container(
            height: 7,
            decoration: BoxDecoration(
              color: isUnlimited
                  ? TransactionTypeColors.purchase.background
                  : AppColors.surfaceMuted,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        if ((isFull || isNear) && addonId != null && addonCta != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  isFull
                      ? 'Limit reached — expand capacity with an add-on.'
                      : 'Approaching limit (${(ratio * 100).round()}% used).',
                  style: AppTypography.caption.copyWith(
                    color: isFull
                        ? TransactionTypeColors.purchaseReturn.text
                        : TransactionTypeColors.adjustment.text,
                  ),
                ),
              ),
              InkWell(
                onTap: () {
                  final addon = sub.availableAddons
                      .where((a) => a.id == addonId)
                      .firstOrNull;
                  if (addon != null) {
                    _adjustAddonQty(addon, 1);
                  }
                  _scrollToSection(_addonsAnchorKey);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    addonCta,
                    style: AppTypography.captionBold.copyWith(
                      color: AppColors.primaryDark,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildCycleSelector(int annualMaxPct, int biennialMaxPct) {
    Widget chip({
      required SubscriptionCycle cycle,
      required String title,
      String? pill,
    }) {
      final active = _selectedCycle == cycle;
      return Expanded(
        child: InkWell(
          onTap: () => setState(() => _selectedCycle = cycle),
          borderRadius: BorderRadius.circular(AppRadii.sm),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
            decoration: BoxDecoration(
              color: active ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: Border.all(
                color: active
                    ? AppColors.primary.withValues(alpha: 0.45)
                    : Colors.transparent,
              ),
              boxShadow: active ? AppShadows.subtle : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.buttonSmall.copyWith(
                    color: active ? AppColors.primaryDark : AppColors.textSecondary,
                  ),
                ),
                if (pill != null) ...[
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: TransactionTypeColors.purchase.background,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: TransactionTypeColors.purchase.border,
                      ),
                    ),
                    child: Text(
                      pill,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.captionBold.copyWith(
                        fontSize: 9,
                        color: TransactionTypeColors.purchase.text,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          chip(cycle: SubscriptionCycle.monthly, title: 'Monthly'),
          chip(
            cycle: SubscriptionCycle.annual,
            title: 'Yearly',
            pill: annualMaxPct > 0 ? 'SAVE $annualMaxPct%' : null,
          ),
          chip(
            cycle: SubscriptionCycle.biennial,
            title: '2-Year',
            pill: biennialMaxPct > 0 ? 'SAVE $biennialMaxPct%' : null,
          ),
        ],
      ),
    );
  }

  Widget _buildPlanCard(SubscriptionState sub, SubscriptionPlanItem plan) {
    final isCurrent = plan.id == sub.activePlanId;
    final isSelected = plan.id == _selectedPlanId;
    final isExpired = sub.status == SubscriptionStatus.expired;
    final isActive = sub.status == SubscriptionStatus.active;
    final targetTier = _planTier(plan.id);
    final curTier = _planTier(sub.activePlanId);
    final isDowngrade = isActive && targetTier < curTier;

    final price = _planCyclePrice(plan, _selectedCycle);
    final bannerText = isCurrent
        ? (isExpired ? 'EXPIRED PLAN' : 'CURRENT PLAN')
        : (isSelected ? 'SELECTED PLAN' : plan.badge);
    final borderColor = (isCurrent && !isExpired) || isSelected
        ? AppColors.primary
        : (isExpired && isCurrent ? AppColors.error : AppColors.border);

    final sectionLabel = plan.id == 'basic'
        ? 'EVERYTHING IN DIGITAL STORE, PLUS'
        : (plan.id == 'pro' ? 'EVERYTHING IN BASIC, PLUS' : "WHAT'S INCLUDED");

    String limitText(int v, String singular, String plural) {
      if (v < 0) return 'Unlimited $plural';
      return '$v ${v == 1 ? singular : plural}';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AppCard(
        padding: EdgeInsets.zero,
        borderColor: borderColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (bannerText != null && bannerText.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isCurrent && isExpired
                      ? AppColors.error
                      : AppColors.primary,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppRadii.md),
                  ),
                ),
                child: Text(
                  bannerText,
                  textAlign: TextAlign.center,
                  style: AppTypography.captionBold.copyWith(
                    color: Colors.white,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(plan.name, style: AppTypography.h3),
                  const SizedBox(height: 4),
                  Text(plan.tagline, style: AppTypography.bodySmall),
                  const SizedBox(height: 12),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: 6,
                    children: [
                      Text(_inr.format(price), style: AppTypography.h1),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '/ ${_selectedCycle.shortUnit} + ${plan.gstPercent.toStringAsFixed(0)}% GST',
                          style: AppTypography.caption.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _planCycleSavingsSubtitle(plan, _selectedCycle),
                    style: AppTypography.caption.copyWith(
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _quotaPill(limitText(plan.maxLocations, 'Location', 'Locations')),
                      _quotaPill(limitText(plan.maxUsers, 'User', 'Users')),
                      _quotaPill(
                        plan.isSkusUnlimited
                            ? 'Unlimited SKUs'
                            : '${plan.maxSkus} SKUs',
                      ),
                      _quotaPill(
                        limitText(
                          plan.maxDigitalStores,
                          'Digital Store',
                          'Digital Stores',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _buildPlanButton(
                    sub: sub,
                    plan: plan,
                    isCurrent: isCurrent,
                    isSelected: isSelected,
                    isExpired: isExpired,
                    isActive: isActive,
                    isDowngrade: isDowngrade,
                    targetTier: targetTier,
                    curTier: curTier,
                  ),
                  if (isDowngrade) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Mid-cycle downgrade is locked while ${sub.planName} is active.',
                      style: AppTypography.caption.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                  const Divider(height: 24),
                  Text(
                    sectionLabel,
                    style: AppTypography.captionBold.copyWith(
                      color: AppColors.textMuted,
                      letterSpacing: 0.7,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...plan.features.map(
                    (f) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(f, style: AppTypography.bodySmall),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quotaPill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        text,
        style: AppTypography.captionBold.copyWith(color: AppColors.textSecondary),
      ),
    );
  }

  Widget _buildPlanButton({
    required SubscriptionState sub,
    required SubscriptionPlanItem plan,
    required bool isCurrent,
    required bool isSelected,
    required bool isExpired,
    required bool isActive,
    required bool isDowngrade,
    required int targetTier,
    required int curTier,
  }) {
    if (isCurrent && _selectedPlanId == null) {
      if (isExpired) {
        return AppButton(
          text: 'Renew ${plan.name}',
          isFullWidth: true,
          onPressed: () {
            setState(() => _selectedPlanId = plan.id);
            _openCheckoutSheet(sub, _calculateSummary(sub));
          },
        );
      }
      return AppButton(
        text: 'Current Plan',
        isFullWidth: true,
        variant: AppButtonVariant.outline,
        onPressed: _selectedCycle != sub.cycle
            ? () => setState(() => _selectedPlanId = plan.id)
            : null,
      );
    }

    if (isSelected) {
      return AppButton(
        text: 'Selected — Tap to Undo',
        isFullWidth: true,
        variant: AppButtonVariant.secondary,
        onPressed: () => setState(() => _selectedPlanId = null),
      );
    }

    if (isDowngrade) {
      return const AppButton(
        text: 'Downgrade not available',
        isFullWidth: true,
        variant: AppButtonVariant.outline,
        onPressed: null,
      );
    }

    if (isActive && targetTier > curTier) {
      return AppButton(
        text: 'Upgrade to ${plan.name}',
        isFullWidth: true,
        onPressed: () => setState(() => _selectedPlanId = plan.id),
      );
    }

    return AppButton(
      text: plan.buttonText ?? 'Select ${plan.name}',
      isFullWidth: true,
      variant: plan.badge != null
          ? AppButtonVariant.primary
          : AppButtonVariant.outline,
      onPressed: () => setState(() => _selectedPlanId = plan.id),
    );
  }

  Widget _buildPromotionalOffersSection(SubscriptionState sub) {
    final promo = sub.promotionalOffers!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.md),
        Text(
          promo.heading ?? 'First 100 Retailers: Basic Plan Offers',
          style: AppTypography.h3,
        ),
        const SizedBox(height: 2),
        Text(
          promo.subtitle ??
              'Choose annual billing or a 2-year term and get a complimentary verified badge.',
          style: AppTypography.caption,
        ),
        const SizedBox(height: 12),
        ...promo.items.where((i) => i.available).map((offer) {
          final isOfferSelected =
              !offer.isComplimentary &&
              _selectedPlanId == offer.targetPlanId &&
              _selectedCycle == offer.targetCycle;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              onTap: offer.isComplimentary || offer.targetCycle == null
                  ? null
                  : () {
                      setState(() {
                        _selectedPlanId = offer.targetPlanId;
                        _selectedCycle = offer.targetCycle!;
                      });
                    },
              borderRadius: BorderRadius.circular(AppRadii.md),
              child: AppCard(
                borderColor: isOfferSelected
                    ? AppColors.primary
                    : AppColors.border,
                backgroundColor: isOfferSelected
                    ? AppColors.primaryLighter.withValues(alpha: 0.45)
                    : Colors.white,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AppBadge(
                          label: offer.badge,
                          type: offer.isComplimentary
                              ? AppBadgeType.success
                              : AppBadgeType.info,
                        ),
                        const Spacer(),
                        if (isOfferSelected)
                          const Icon(
                            Icons.check_circle_rounded,
                            size: 18,
                            color: AppColors.primary,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(offer.title, style: AppTypography.h4),
                    const SizedBox(height: 6),
                    if (offer.isComplimentary)
                      Row(
                        children: [
                          Text(
                            'FREE',
                            style: AppTypography.h2.copyWith(
                              color: TransactionTypeColors.purchase.text,
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (offer.worthPrice != null)
                            StatusBadge(
                              label: 'Worth ${_inr.format(offer.worthPrice)}/year',
                              style: TransactionTypeColors.purchase,
                              compact: true,
                            ),
                        ],
                      )
                    else
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.end,
                        spacing: 6,
                        children: [
                          Text(
                            _inr.format(offer.price ?? 0),
                            style: AppTypography.h2,
                          ),
                          if ((offer.periodLabel ?? '').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Text(
                                offer.periodLabel!,
                                style: AppTypography.caption,
                              ),
                            ),
                        ],
                      ),
                    if ((offer.subtext ?? '').isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(offer.subtext!, style: AppTypography.caption),
                    ],
                    if ((offer.savingsText ?? '').isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        offer.savingsText!,
                        style: AppTypography.captionBold.copyWith(
                          color: TransactionTypeColors.sales.text,
                        ),
                      ),
                    ],
                    if ((offer.note ?? '').isNotEmpty) ...[
                      const Divider(height: 16),
                      Text(offer.note!, style: AppTypography.caption),
                    ],
                  ],
                ),
              ),
            ),
          );
        }),
        if ((promo.termsNote ?? '').isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: Border.all(color: const Color(0xFFFCD34D)),
            ),
            child: Text(
              promo.termsNote!,
              style: AppTypography.caption.copyWith(
                color: const Color(0xFF78350F),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildAddonsSection(
    SubscriptionState sub,
    SubscriptionPlanItem targetPlan,
  ) {
    return Column(
      key: _addonsAnchorKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.lg),
        Text('Optional add-ons', style: AppTypography.h3),
        const SizedBox(height: 2),
        Text(
          'Extend any plan as your business grows. Billed alongside your subscription.',
          style: AppTypography.caption,
        ),
        const SizedBox(height: 12),
        ...sub.availableAddons.map((addon) {
          final qty = _selectedAddons[addon.id] ?? 0;
          final activeOwnedQty = sub.activeAddons[addon.id] ?? 0;
          final isBadge = addon.type == 'badge' || addon.id == 'verified_badge';
          final isComp =
              isBadge &&
              _isVerifiedBadgeComplimentary(
                sub,
                _selectedPlanId ?? targetPlan.id,
                _selectedCycle,
              );
          final isOn = qty > 0 || isComp;

          final iconData = switch (addon.id) {
            'extra_store' => Icons.store_outlined,
            'extra_user' => Icons.group_outlined,
            'sku_expansion' => Icons.storage_outlined,
            'verified_badge' => Icons.verified_outlined,
            _ => Icons.extension_outlined,
          };

          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              borderColor: isOn ? AppColors.primary : AppColors.border,
              backgroundColor: isOn
                  ? AppColors.primaryLighter.withValues(alpha: 0.35)
                  : Colors.white,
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
                          color: isOn
                              ? AppColors.primaryLighter
                              : AppColors.surfaceMuted,
                          borderRadius: BorderRadius.circular(AppRadii.sm),
                        ),
                        child: Icon(
                          iconData,
                          size: 18,
                          color: isOn
                              ? AppColors.primaryDark
                              : AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(addon.name, style: AppTypography.h4),
                                if (activeOwnedQty > 0)
                                  StatusBadge(
                                    label: 'Owned ×$activeOwnedQty',
                                    style: TransactionTypeColors.purchase,
                                    compact: true,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isComp
                                  ? 'FREE (First 100 Basic Offer)'
                                  : '${_inr.format(addon.price)} / ${addon.billingCycle == 'year' ? 'year' : 'month'} + ${addon.gstPercent.toStringAsFixed(0)}% GST',
                              style: AppTypography.captionBold.copyWith(
                                color: isComp
                                    ? TransactionTypeColors.purchase.text
                                    : AppColors.primaryDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(addon.description, style: AppTypography.bodySmall),
                  if (!addon.isEligible && (addon.eligibilityNote ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      addon.eligibilityNote!,
                      style: AppTypography.caption.copyWith(
                        color: TransactionTypeColors.adjustment.text,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (isComp)
                        const StatusBadge(
                          label: 'Free (First 100)',
                          style: TransactionTypeColors.purchase,
                          showDot: true,
                          compact: true,
                        )
                      else if (isBadge)
                        OutlinedButton.icon(
                          onPressed: addon.isEligible
                              ? () => _adjustAddonQty(addon, 1)
                              : null,
                          icon: Icon(
                            qty > 0
                                ? Icons.check_circle_rounded
                                : Icons.add_rounded,
                            size: 16,
                          ),
                          label: Text(qty > 0 ? 'Added to Plan' : 'Add to Plan'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: qty > 0
                                ? AppColors.primaryDark
                                : AppColors.textPrimary,
                            side: BorderSide(
                              color: qty > 0
                                  ? AppColors.primary
                                  : AppColors.border,
                            ),
                            backgroundColor: qty > 0
                                ? AppColors.primaryLighter
                                : Colors.white,
                          ),
                        )
                      else
                        Container(
                          decoration: BoxDecoration(
                            border: Border.all(color: AppColors.border),
                            borderRadius: BorderRadius.circular(AppRadii.sm),
                            color: Colors.white,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.remove_rounded, size: 18),
                                tooltip: 'Decrease ${addon.name}',
                                onPressed: addon.isEligible && qty > addon.minQuantity
                                    ? () => _adjustAddonQty(addon, -1)
                                    : null,
                                constraints: const BoxConstraints(
                                  minWidth: 36,
                                  minHeight: 36,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: Text(
                                  '$qty',
                                  style: AppTypography.h4,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.add_rounded, size: 18),
                                tooltip: 'Increase ${addon.name}',
                                onPressed: addon.isEligible && qty < addon.maxQuantity
                                    ? () => _adjustAddonQty(addon, 1)
                                    : null,
                                constraints: const BoxConstraints(
                                  minWidth: 36,
                                  minHeight: 36,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildMarketplaceNotice(String policy) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: RichText(
        text: TextSpan(
          style: AppTypography.caption.copyWith(color: const Color(0xFF78350F)),
          children: [
            const TextSpan(
              text: 'Marketplace: ',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(text: policy),
          ],
        ),
      ),
    );
  }

  Widget _buildStickyCheckoutBar(
    SubscriptionState sub,
    _BillingSummary summary,
  ) {
    final gstPct = (sub.gstRate > 0 ? sub.gstRate : 18.0).toStringAsFixed(0);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(
          top: BorderSide(color: AppColors.primary, width: 1.5),
        ),
        boxShadow: AppShadows.elevated,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${summary.lines.length}',
                            style: AppTypography.captionBold.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            summary.targetPlan.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.h4,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Subtotal ${_inrDec.format(summary.subtotal)} + $gstPct% GST (${_inrDec.format(summary.gstAmount)})',
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'TOTAL PAYABLE',
                    style: AppTypography.captionBold.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                  Text(
                    _inrDec.format(summary.totalWithGst),
                    style: AppTypography.h3.copyWith(
                      color: AppColors.primaryDark,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: AppButton(
                  text: 'Reset',
                  variant: AppButtonVariant.outline,
                  onPressed: () => setState(() {
                    _selectedPlanId = null;
                    _selectedAddons.clear();
                  }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: AppButton(
                  text: 'Confirm & Pay',
                  onPressed: () => _openCheckoutSheet(sub, summary),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryTab(SubscriptionState sub) {
    final totalBilled = sub.transactions.fold<double>(
      0,
      (acc, t) => acc + t.amount,
    );

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(subscriptionStateProvider);
        await ref.read(subscriptionStateProvider.future);
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Billing History', style: AppTypography.h3),
              ),
              if (sub.transactions.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => _shareStatementPdf(sub),
                  icon: const Icon(Icons.download_outlined, size: 16),
                  label: const Text('Statement'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // Summary stat cards matching React hist-stats
          Row(
            children: [
              Expanded(
                child: AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Active Plan',
                        style: AppTypography.captionBold.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sub.planName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.h4,
                      ),
                      Text(
                        sub.status.label,
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Next Renewal',
                        style: AppTypography.captionBold.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        DateFormat('dd MMM yyyy').format(sub.nextBillingDate),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.h4,
                      ),
                      Text(
                        sub.cancelAtPeriodEnd
                            ? 'Auto-renew off'
                            : 'Auto-renew enabled',
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'TOTAL INVOICES',
                        style: AppTypography.captionBold.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${sub.transactions.length}',
                        style: AppTypography.h2,
                      ),
                      Text(
                        sub.status.label,
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'TOTAL BILLED',
                        style: AppTypography.captionBold.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _inr.format(totalBilled),
                        style: AppTypography.h2,
                      ),
                      Text(
                        sub.cancelAtPeriodEnd
                            ? 'Auto-renew off'
                            : 'Auto-renew active',
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (sub.transactions.isEmpty)
            AppCard(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
                child: Column(
                  children: [
                    const Icon(
                      Icons.receipt_long_outlined,
                      size: 40,
                      color: AppColors.textMuted,
                    ),
                    const SizedBox(height: 10),
                    Text('No Billing History Yet', style: AppTypography.h4),
                    const SizedBox(height: 4),
                    Text(
                      'Paid subscription invoices and GST tax receipts will appear here after checkout.',
                      style: AppTypography.caption,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 14),
                    AppButton(
                      text: 'Explore Plans',
                      variant: AppButtonVariant.outline,
                      onPressed: () => setState(() => _tab = 0),
                    ),
                  ],
                ),
              ),
            )
          else
            ...sub.transactions.map((tx) {
              final txColors = _txStatusColors(tx.status);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              tx.receiptNo,
                              style: AppTypography.h4.copyWith(
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ),
                          StatusBadge(
                            label: tx.status,
                            style: txColors,
                            compact: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${tx.planName} · ${tx.cycle.label}',
                        style: AppTypography.bodyMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${DateFormat('dd MMM yyyy').format(tx.createdAt)} · ${tx.paymentMethod ?? 'Razorpay Online'}',
                        style: AppTypography.caption,
                      ),
                      if ((tx.paymentReference ?? '').isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Ref: ${tx.paymentReference}',
                          style: AppTypography.caption.copyWith(
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                      if (tx.addons.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: tx.addons
                              .map(
                                (a) => _quotaPill('${a.quantity}x ${a.name}'),
                              )
                              .toList(),
                        ),
                      ],
                      const Divider(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _inrDec.format(tx.amount),
                                  style: AppTypography.h4,
                                ),
                                Text(
                                  tx.gstAmount > 0
                                      ? 'Includes ${_inrDec.format(tx.gstAmount)} GST'
                                      : (tx.taxNote ?? 'Tax invoice available'),
                                  style: AppTypography.caption,
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _downloadOrShareInvoice(tx),
                            icon: const Icon(
                              Icons.picture_as_pdf_outlined,
                              size: 16,
                            ),
                            label: const Text('Invoice'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  SemanticBadgeStyle _txStatusColors(String rawStatus) {
    final s = rawStatus.trim().toUpperCase();
    if (s == 'PAID' || s == 'SUCCESS' || s == 'SETTLED' || s == 'ACTIVE') {
      return PaymentStatusColors.paid;
    }
    if (s == 'PENDING' || s == 'CREATED') {
      return TransactionTypeColors.adjustment;
    }
    if (s == 'REFUNDED' || s == 'CANCELLED') {
      return MetaLabelColors.returned;
    }
    return TransactionTypeColors.purchaseReturn;
  }
}

class _SubscriptionCheckoutSheet extends ConsumerStatefulWidget {
  final SubscriptionPlanItem plan;
  final SubscriptionCycle cycle;
  final Map<String, int> addons;
  final double gstRate;
  final _BillingSummary summary;

  const _SubscriptionCheckoutSheet({
    required this.plan,
    required this.cycle,
    required this.addons,
    required this.gstRate,
    required this.summary,
  });

  @override
  ConsumerState<_SubscriptionCheckoutSheet> createState() =>
      _SubscriptionCheckoutSheetState();
}

class _SubscriptionCheckoutSheetState
    extends ConsumerState<_SubscriptionCheckoutSheet> {
  final _paymentIdCtrl = TextEditingController();
  final _signatureCtrl = TextEditingController();
  RazorpayOrderInit? _order;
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
    final repo = ref.read(settingsRepositoryProvider);
    try {
      final order = _order ??
          await repo.createRazorpayOrder(
            planId: widget.plan.id,
            cycle: widget.cycle,
            addons: widget.addons,
          );
      _order = order;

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

      if (_paymentIdCtrl.text.trim().isEmpty ||
          _signatureCtrl.text.trim().isEmpty) {
        setState(() => _loading = false);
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
    final inrDec = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 2,
    );
    final gstPct = widget.gstRate.toStringAsFixed(0);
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.plan.name, style: AppTypography.h4),
                            Text(
                              widget.cycle.label,
                              style: AppTypography.caption,
                            ),
                          ],
                        ),
                      ),
                      Text(
                        inrDec.format(widget.summary.totalWithGst),
                        style: AppTypography.h2.copyWith(
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 16),
                  ...widget.summary.lines.map(
                    (l) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${l.label} (${l.detail})',
                              style: AppTypography.caption,
                            ),
                          ),
                          Text(
                            l.isComplimentary
                                ? 'FREE'
                                : (l.isCredit
                                      ? '-${inrDec.format(l.amount)}'
                                      : inrDec.format(l.amount)),
                            style: AppTypography.captionBold.copyWith(
                              color: l.isComplimentary || l.isCredit
                                  ? TransactionTypeColors.purchase.text
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Subtotal', style: AppTypography.caption),
                      Text(
                        inrDec.format(widget.summary.subtotal),
                        style: AppTypography.captionBold,
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('GST ($gstPct%)', style: AppTypography.caption),
                      Text(
                        inrDec.format(widget.summary.gstAmount),
                        style: AppTypography.captionBold,
                      ),
                    ],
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
                  'Pending Verification · Order ID: ${_order!.orderId}\nNative razorpay_flutter SDK is not bundled in this build; enter the server-issued Razorpay Payment ID & signature to complete backend verification:',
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
