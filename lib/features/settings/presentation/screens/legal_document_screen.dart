import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_card.dart';

enum LegalDocType {
  terms(
    title: 'Terms of Service',
    route: '/terms',
    effectiveDate: 'Updated November 2026',
    intro:
        'These Terms govern your use of inventQ Merchant ERP, Billing POS, Inventory Ledger, and Digital Storefront services operated for retail merchants in India.',
    sections: [
      LegalSection(
        heading: '1. Merchant Account & Store Operations',
        body:
            'Merchants are responsible for maintaining accurate GST registration numbers, HSN/SAC tax rates, stock quantities, batch expiry dates, and serial identifiers recorded across their shops.',
      ),
      LegalSection(
        heading: '2. Financial, Credit & Ledger Integrity',
        body:
            'All POS bills, invoices, sales returns, exchanges, supplier purchases, and Khata payments are logged per shop workspace. Merchants must ensure payment instruments and credit limits match their commercial agreements.',
      ),
      LegalSection(
        heading: '3. Subscriptions, Add-ons & Renewals',
        body:
            'Paid plans, extra shop seats, and add-ons are billed according to the active billing cycle via Razorpay checkout. Cancellation of auto-renewal keeps access active until the current billing period ends.',
      ),
      LegalSection(
        heading: '4. Acceptable Use',
        body:
            'Bypassing RBAC staff permissions, tampering with audit logs, or submitting fraudulent tax or payment records is strictly prohibited and may result in workspace suspension.',
      ),
    ],
  ),
  privacy(
    title: 'Privacy Policy',
    route: '/privacy',
    effectiveDate: 'Updated November 2026',
    intro:
        'inventQ respects the confidentiality of merchant, employee, supplier, and customer data stored inside your workspace.',
    sections: [
      LegalSection(
        heading: '1. Information Collected',
        body:
            'We process business profile details (shop name, address, GSTIN, support contacts), product catalog & stock ledgers, order receipts, customer Khata balances, and device session identifiers strictly to operate ERP workflows.',
      ),
      LegalSection(
        heading: '2. Workspace Isolation & Sharing',
        body:
            'Each shop tenant is isolated by shop_id and role permissions. inventQ never sells merchant customer lists or supplier pricing to third parties.',
      ),
      LegalSection(
        heading: '3. Camera, Storage & Printer Access',
        body:
            'Camera permissions are requested solely for barcode/serial scanning and product photo capture. Storage access is used only when picking or sharing spreadsheets and PDF invoices.',
      ),
      LegalSection(
        heading: '4. Retention & Support',
        body:
            'Statutory tax and invoice ledgers are retained for audit continuity unless a verified deletion request is completed.',
      ),
    ],
  ),
  security(
    title: 'Security Policy',
    route: '/security',
    effectiveDate: 'Updated November 2026',
    intro:
        'inventQ enforces multi-layer authentication, transport security, and role-based access controls to safeguard retail operations.',
    sections: [
      LegalSection(
        heading: '1. Authentication & Token Hygiene',
        body:
            'Merchant sign-in uses OAuth DAuth verification with short-lived access tokens, encrypted secure storage on device, and server-side refresh validation.',
      ),
      LegalSection(
        heading: '2. Role-Based Access Control (RBAC)',
        body:
            'Owners configure module-level Read and Write privileges per employee role. Destructive actions and staff permission changes are recorded in the shop Activity Log.',
      ),
      LegalSection(
        heading: '3. Payment Verification Safeguards',
        body:
            'Subscription upgrades and order checkouts verify Razorpay signatures server-side before activating entitlements.',
      ),
      LegalSection(
        heading: '4. Reporting Security Issues',
        body:
            'Report suspected unauthorized access or security concerns immediately to our merchant security desk at security@inventq.store.',
      ),
    ],
  ),
  deletionPolicy(
    title: 'Account & Data Deletion Policy',
    route: '/deletion-policy',
    effectiveDate: 'Updated November 2026',
    intro:
        'Merchants may request shop archival or account deletion while complying with Indian GST and financial recordkeeping requirements.',
    sections: [
      LegalSection(
        heading: '1. Pre-Deletion Checks',
        body:
            'Before closing a store permanently, settle pending online orders, clear active subscriptions/auto-renewals, and export your GST sales & purchase registers.',
      ),
      LegalSection(
        heading: '2. Request & Confirmation Window',
        body:
            'Shop deletion uses a two-step request and confirmation flow in Settings > Shop Profile to protect against accidental data loss.',
      ),
      LegalSection(
        heading: '3. How to Contact Support',
        body:
            'For assistance removing personal profile data or recovering an accidental deletion request during the grace period, contact privacy@inventq.store or call merchant support.',
      ),
    ],
  );

  final String title;
  final String route;
  final String effectiveDate;
  final String intro;
  final List<LegalSection> sections;

  const LegalDocType({
    required this.title,
    required this.route,
    required this.effectiveDate,
    required this.intro,
    required this.sections,
  });
}

class LegalSection {
  final String heading;
  final String body;

  const LegalSection({required this.heading, required this.body});
}

class LegalDocumentScreen extends StatelessWidget {
  final LegalDocType docType;

  const LegalDocumentScreen({super.key, required this.docType});

  Future<void> _launchSupportCall(BuildContext context, String phone) async {
    final clean = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri(scheme: 'tel', path: clean);
    try {
      final ok = await launchUrl(uri);
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open dialer for $phone')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Dial $phone from your phone app.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(docType.title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(docType.title, style: AppTypography.h3),
                const SizedBox(height: 4),
                Text(
                  docType.effectiveDate,
                  style: AppTypography.caption.copyWith(color: AppColors.primary),
                ),
                const SizedBox(height: 10),
                Text(docType.intro, style: AppTypography.bodyMedium),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          ...docType.sections.map(
            (section) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(section.heading, style: AppTypography.h4),
                    const SizedBox(height: 6),
                    Text(
                      section.body,
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Related Legal Documents', style: AppTypography.h4),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: LegalDocType.values.map((doc) {
                    final active = doc == docType;
                    return ActionChip(
                      label: Text(doc.title),
                      backgroundColor:
                          active ? AppColors.primaryLighter : AppColors.surface,
                      onPressed: active ? null : () => context.push(doc.route),
                    );
                  }).toList(),
                ),
                const Divider(height: 20),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Merchant Helpline:', style: AppTypography.caption),
                    TextButton.icon(
                      onPressed: () =>
                          _launchSupportCall(context, '+91 8248692839'),
                      icon: const Icon(Icons.call_outlined, size: 16),
                      label: const Text('+91 8248692839'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
