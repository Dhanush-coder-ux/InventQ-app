import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
import '../../data/models/digital_store_model.dart';
import '../../data/providers/digital_store_providers.dart';
import '../widgets/store_announcements_tab.dart';
import '../widgets/store_products_tab.dart';
import '../widgets/store_settings_tab.dart';

class DigitalStoreScreen extends ConsumerStatefulWidget {
  const DigitalStoreScreen({super.key});

  @override
  ConsumerState<DigitalStoreScreen> createState() => _DigitalStoreScreenState();
}

class _DigitalStoreScreenState extends ConsumerState<DigitalStoreScreen> {
  int _selectedTab = 0; // 0: Announcements, 1: Products, 2: Settings

  Future<void> _toggleVisibility(DigitalStoreProfile profile) async {
    if (profile.visibleOnline) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Turn Off Digital Store?'),
          content: const Text(
            'Your storefront will be hidden from online customers. All products, operating hours, and delivery preferences remain saved.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: TextButton.styleFrom(foregroundColor: AppColors.warning),
              child: const Text('Turn Off Store'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
    }

    await ref.read(digitalStoreRepositoryProvider).setStoreVisibility(!profile.visibleOnline);
    ref.read(digitalStoreVersionProvider.notifier).state++;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          profile.visibleOnline ? 'Digital store taken offline.' : 'Digital store is now live online!',
        ),
        backgroundColor: profile.visibleOnline ? AppColors.warning : AppColors.success,
      ),
    );
  }

  Future<void> _downloadQrPdf(DigitalStoreProfile profile) async {
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Center(
          child: pw.Container(
            padding: const pw.EdgeInsets.all(28),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400),
              borderRadius: pw.BorderRadius.circular(12),
            ),
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                pw.Text(
                  profile.name,
                  style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(height: 6),
                pw.Text('Scan to order online', style: const pw.TextStyle(fontSize: 13)),
                pw.SizedBox(height: 20),
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: profile.storeUrl,
                  width: 220,
                  height: 220,
                ),
                pw.SizedBox(height: 16),
                pw.Text(profile.storeUrl, style: const pw.TextStyle(fontSize: 11)),
                if (profile.address.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 6),
                  pw.Text(
                    profile.address,
                    style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
                    textAlign: pw.TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    final slug = profile.name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    await Printing.sharePdf(
      bytes: await doc.save(),
      filename: '${slug.isEmpty ? 'store' : slug}_qr.pdf',
    );
  }

  Future<void> _openQrSheet(DigitalStoreProfile profile) {
    return AppBottomSheet.show(
      context: context,
      title: 'Store QR & Share Link',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadii.card),
                border: Border.all(color: AppColors.border),
              ),
              child: CustomPaint(
                size: const Size.square(156),
                painter: _StoreQrPainter(data: profile.storeUrl),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(profile.name, style: AppTypography.h4, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: AppColors.border),
              ),
              child: SelectableText(
                profile.storeUrl,
                style: AppTypography.monoMedium,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              text: 'Copy Store Link',
              isFullWidth: true,
              icon: const Icon(Icons.copy_rounded, size: 16, color: Colors.white),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: profile.storeUrl));
                if (!mounted) return;
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Store URL copied to clipboard.')),
                );
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final uri = Uri.tryParse(profile.storeUrl);
                      if (uri != null) {
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      }
                    },
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('Open Store'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _downloadQrPdf(profile),
                    icon: const Icon(Icons.download_rounded, size: 16),
                    label: const Text('Download QR'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openReviewsSheet() {
    return AppBottomSheet.show(
      context: context,
      title: 'Customer Reviews',
      child: Consumer(
        builder: (ctx, sheetRef, _) {
          final summaryAsync = sheetRef.watch(storeReviewsSummaryProvider);
          final reviewsAsync = sheetRef.watch(storeReviewsProvider);

          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.65,
            ),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              shrinkWrap: true,
              children: [
                summaryAsync.when(
                  data: (summary) => AppCard(
                    backgroundColor: AppColors.primaryLighter,
                    borderColor: AppColors.primaryLight,
                    child: Row(
                      children: [
                        Column(
                          children: [
                            Text(
                              summary.averageRating.toStringAsFixed(1),
                              style: AppTypography.h1.copyWith(color: AppColors.primaryDark),
                            ),
                            Row(
                              children: List.generate(
                                5,
                                (_) => const Icon(
                                  Icons.star_rounded,
                                  size: 14,
                                  color: AppColors.warning,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text('${summary.reviewCount} reviews', style: AppTypography.caption),
                          ],
                        ),
                        const SizedBox(width: AppSpacing.lg),
                        Expanded(
                          child: Column(
                            children: [5, 4, 3, 2, 1].map((star) {
                              final count = summary.starCounts[star] ?? 0;
                              final pct = summary.reviewCount == 0
                                  ? 0.0
                                  : count / summary.reviewCount;
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  children: [
                                    Text('$star★', style: AppTypography.captionBold),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: LinearProgressIndicator(
                                        value: pct,
                                        minHeight: 6,
                                        borderRadius: BorderRadius.circular(4),
                                        backgroundColor: Colors.white,
                                        color: AppColors.warning,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text('$count', style: AppTypography.caption),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                ),
                const SizedBox(height: AppSpacing.md),
                reviewsAsync.when(
                  data: (reviews) => Column(
                    children: reviews
                        .map(
                          (rev) => Padding(
                            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                            child: AppCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(rev.userName, style: AppTypography.h4),
                                      ),
                                      AppBadge(
                                        label: '${rev.rating}.0 ★',
                                        type: rev.rating >= 4
                                            ? AppBadgeType.success
                                            : AppBadgeType.warning,
                                        showDot: false,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(rev.reviewText, style: AppTypography.bodySmall),
                                  const SizedBox(height: 4),
                                  Text(
                                    DateFormat('dd MMM yyyy').format(rev.createdAt),
                                    style: AppTypography.caption,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Text('Error loading reviews: $e'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(digitalStoreProfileProvider);
    final summaryAsync = ref.watch(storeReviewsSummaryProvider);
    final announcementsCount = ref.watch(storeAnnouncementsProvider).valueOrNull?.length ?? 0;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Digital Storefront')),
      floatingActionButton: _selectedTab == 0
          ? FloatingActionButton.extended(
              onPressed: () => StoreAnnouncementsTab.openAnnouncementSheet(context, ref),
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('New Post'),
            )
          : null,
      body: profileAsync.when(
        data: (profile) => Column(
          children: [
            // Hero Storefront Header Card
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.card),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [AppColors.primaryDarker, AppColors.primaryDark],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                      ),
                    ),
                    if (profile.bannerUrl != null && profile.bannerUrl!.isNotEmpty) ...[
                      Positioned.fill(
                        child: (profile.bannerUrl!.startsWith('http://') ||
                                profile.bannerUrl!.startsWith('https://'))
                            ? Image.network(
                                profile.bannerUrl!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const SizedBox.shrink(),
                              )
                            : Image.file(
                                File(profile.bannerUrl!),
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const SizedBox.shrink(),
                              ),
                      ),
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.black.withValues(alpha: 0.72),
                                Colors.black.withValues(alpha: 0.50),
                                Colors.black.withValues(alpha: 0.72),
                              ],
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                            ),
                          ),
                        ),
                      ),
                    ],
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                clipBehavior: Clip.antiAlias,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  shape: BoxShape.circle,
                                ),
                                child: profile.logoUrl != null && profile.logoUrl!.isNotEmpty
                                    ? (profile.logoUrl!.startsWith('http://') ||
                                            profile.logoUrl!.startsWith('https://'))
                                        ? Image.network(
                                            profile.logoUrl!,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) => const Icon(
                                              Icons.storefront_rounded,
                                              color: Colors.white,
                                              size: 24,
                                            ),
                                          )
                                        : Image.file(
                                            File(profile.logoUrl!),
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) => const Icon(
                                              Icons.storefront_rounded,
                                              color: Colors.white,
                                              size: 24,
                                            ),
                                          )
                                    : const Icon(Icons.storefront_rounded, color: Colors.white, size: 24),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      profile.name,
                                      style: AppTypography.h4.copyWith(color: Colors.white),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      profile.address,
                                      style: AppTypography.caption.copyWith(
                                        color: Colors.white.withValues(alpha: 0.85),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              InkWell(
                                onTap: () => _toggleVisibility(profile),
                                borderRadius: BorderRadius.circular(AppRadii.sm),
                                child: AppBadge(
                                  label: profile.visibleOnline ? 'LIVE' : 'OFFLINE',
                                  type: profile.visibleOnline ? AppBadgeType.success : AppBadgeType.neutral,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '${profile.followersCount} followers',
                                style: AppTypography.captionBold.copyWith(
                                  color: AppColors.primaryLight,
                                ),
                              ),
                              const Text('·', style: TextStyle(color: Colors.white54)),
                              InkWell(
                                onTap: _openReviewsSheet,
                                borderRadius: BorderRadius.circular(AppRadii.sm),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(AppRadii.sm),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.star_rounded, size: 14, color: AppColors.warning),
                                      const SizedBox(width: 4),
                                      Text(
                                        summaryAsync.when(
                                          data: (s) =>
                                              '${s.averageRating.toStringAsFixed(1)} (${s.reviewCount})',
                                          loading: () => '4.8',
                                          error: (_, _) => '4.8',
                                        ),
                                        style: AppTypography.captionBold.copyWith(color: Colors.white),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () => _openQrSheet(profile),
                                borderRadius: BorderRadius.circular(AppRadii.sm),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(AppRadii.sm),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.qr_code_rounded, size: 13, color: Colors.white),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Store QR',
                                        style: AppTypography.captionBold.copyWith(color: Colors.white),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (profile.needsSetup)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.primaryLighter,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(color: AppColors.primaryLight),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.rocket_launch_outlined, size: 16, color: AppColors.primaryDark),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Complete your Digital Store setup to go live.',
                        style: AppTypography.captionBold.copyWith(color: AppColors.primaryDark),
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.push('/setup-digital-store'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Text('Start Setup'),
                    ),
                  ],
                ),
              ),

            if (profile.vacation.enabled)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.warningBg,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.beach_access_outlined, size: 16, color: AppColors.warning),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Vacation Mode Active — Online orders paused',
                        style: AppTypography.captionBold.copyWith(color: AppColors.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),

            // Segmented Tabs
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    _tabButton(0, 'Posts ($announcementsCount)'),
                    _tabButton(1, 'Products'),
                    _tabButton(2, 'Settings'),
                  ],
                ),
              ),
            ),

            Expanded(
              child: IndexedStack(
                index: _selectedTab,
                children: [
                  const StoreAnnouncementsTab(),
                  const StoreProductsTab(),
                  StoreSettingsTab(profile: profile),
                ],
              ),
            ),
          ],
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Text('Failed to load Digital Store: $err', textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }

  Widget _tabButton(int index, String label) {
    final active = _selectedTab == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedTab = index),
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            boxShadow: active ? AppShadows.subtle : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.buttonSmall.copyWith(
              color: active ? AppColors.primaryDark : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _StoreQrPainter extends CustomPainter {
  final String data;

  const _StoreQrPainter({required this.data});

  @override
  void paint(Canvas canvas, Size size) {
    final value = data.trim().isEmpty ? 'https://inventq.store' : data.trim();
    final elements = pw.Barcode.qrCode().make(
      value,
      width: size.width,
      height: size.height,
    );
    final paint = Paint()
      ..color = AppColors.primaryDark
      ..style = PaintingStyle.fill;
    for (final element in elements) {
      if (element is pw.BarcodeBar && element.black) {
        canvas.drawRect(
          Rect.fromLTWH(element.left, element.top, element.width, element.height),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StoreQrPainter oldDelegate) => oldDelegate.data != data;
}
