import 'package:mobile_app/core/notifications/toast_service.dart';
import '../../../billing/presentation/widgets/print_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../billing/data/services/document_field_resolver.dart';
import '../../../billing/data/services/receipt_print_service.dart';
import '../../../billing/presentation/widgets/thermal_receipt_view.dart';
import '../../data/models/settings_model.dart';
import '../../data/providers/settings_providers.dart';

class BillReceiptSettingsScreen extends ConsumerStatefulWidget {
  const BillReceiptSettingsScreen({super.key});

  @override
  ConsumerState<BillReceiptSettingsScreen> createState() =>
      _BillReceiptSettingsScreenState();
}

class _BillReceiptSettingsScreenState
    extends ConsumerState<BillReceiptSettingsScreen> {
  ReceiptTemplateConfig? _draft;
  bool _saving = false;

  Future<void> _save() async {
    final tpl = _draft;
    if (tpl == null) return;
    if (tpl.showUpiQr &&
        !InvoiceTemplateSettingsData.isValidUpi(tpl.upiId)) {
      ToastService.error('Enter a valid UPI ID (e.g. store@okicici).');
      return;
    }
    if (tpl.customFields.any((f) => f.label.trim().isEmpty)) {
      ToastService.error('All custom receipt fields must have a label.');
      return;
    }

    setState(() => _saving = true);
    try {
      final repo = ref.read(settingsRepositoryProvider);
      await repo.saveReceiptTemplate(tpl);
      // Sync paper width & template preferences to the default receipt printer (matches React printerService)
      final printers = await repo.getPrinters();
      final defaultPrinter = printers
              .where((p) => p.isDefault && p.role == PrinterRole.receipt)
              .firstOrNull ??
          printers.where((p) => p.isDefault).firstOrNull;
      if (defaultPrinter != null &&
          (tpl.paperWidth == PaperWidth.mm58 ||
              tpl.paperWidth == PaperWidth.mm80)) {
        await repo.savePrinter(
          defaultPrinter.copyWith(
            paperWidth: tpl.paperWidth,
            templateId: tpl.templateId,
            includeDigitalStoreQr: tpl.showStoreQr,
          ),
        );
      }
      ref.read(settingsDataVersionProvider.notifier).state++;
      if (!mounted) return;
      ToastService.success('Billing & thermal receipt settings saved.');
    } catch (e) {
      if (!mounted) return;
      ToastService.error('$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _printTestSlip() async {
    final tpl = _draft;
    if (tpl == null) return;
    final answers = await promptDocumentCustomFields(
      context,
      fields: tpl.customFields,
      title: 'Sample Receipt Details',
    );
    if (answers == null || !mounted) return;

    var sample = ReceiptPrintService.buildDiagnosticSampleSale();
    if (answers.isNotEmpty) {
      sample = sample.copyWith(additionalInfos: {'custom_field_values': answers});
    }

    final shop = ref.read(authControllerProvider.select((s) => s.currentShop));
    final gst = ref.read(gstConfigProvider).valueOrNull;
    final printers = ref.read(printersListProvider).valueOrNull ?? const [];
    final defaultPrinter = printers.where((p) => p.isDefault).firstOrNull;
    final res = await ref.read(receiptPrintServiceProvider).printSale(
          sale: sample,
          shopInfo: ShopPrintMetadata.resolve(shop: shop, gstConfig: gst),
          template: tpl,
          gstConfig: gst,
          printer: defaultPrinter,
        );
    if (!mounted) return;
    showPrintFeedback(res);
  }

  Future<void> _resetDefaults() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Bill Settings?'),
        content: const Text(
          'Restore all receipt template options and custom fields back to defaults?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _draft = const ReceiptTemplateConfig());
    ToastService.info('Defaults restored. Tap Save Bill Settings to apply.');
  }

  @override
  Widget build(BuildContext context) {
    final tplAsync = ref.watch(receiptTemplateProvider);
    final shop = ref.watch(authControllerProvider.select((s) => s.currentShop));
    final gst = ref.watch(gstConfigProvider).valueOrNull;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Bill & Receipt Settings'),
        actions: [
          IconButton(
            tooltip: 'Reset to Defaults',
            icon: const Icon(Icons.restart_alt_rounded),
            onPressed: _draft == null ? null : _resetDefaults,
          ),
          IconButton(
            tooltip: 'Print Test Slip',
            icon: const Icon(Icons.print_outlined),
            onPressed: _draft == null ? null : _printTestSlip,
          ),
        ],
      ),
      body: tplAsync.when(
        data: (loaded) {
          _draft ??= loaded;
          final d = _draft!;
          return SafeArea(
            top: false,
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    children: [
                      // Paper Format & Style
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Paper Width & Slip Style', style: AppTypography.h4),
                            const SizedBox(height: AppSpacing.xs),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: PaperWidth.values.map((w) {
                                return ChoiceChip(
                                  label: Text(w.label),
                                  selected: d.paperWidth == w,
                                  onSelected: (_) =>
                                      setState(() => _draft = d.copyWith(paperWidth: w)),
                                );
                              }).toList(),
                            ),
                            if (d.paperWidth == PaperWidth.a4 ||
                                d.paperWidth == PaperWidth.a5) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                children: ['portrait', 'landscape'].map((o) {
                                  return ChoiceChip(
                                    label: Text(o[0].toUpperCase() + o.substring(1)),
                                    selected: d.orientation == o,
                                    onSelected: (_) => setState(
                                      () => _draft = d.copyWith(orientation: o),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Text('Receipt Layout', style: AppTypography.label),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: const [
                                ('classic', 'Classic B&W'),
                                ('modern', 'Modern Thermal'),
                                ('compact', 'Compact Roll'),
                                ('gst', 'Detailed GST'),
                              ].map((pair) {
                                return ChoiceChip(
                                  label: Text(pair.$2),
                                  selected: d.templateId == pair.$1,
                                  onSelected: (_) => setState(
                                    () => _draft = d.copyWith(templateId: pair.$1),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 10),
                            Text('Print Copies', style: AppTypography.label),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              children: const [1, 2, 3].map((c) {
                                return ChoiceChip(
                                  label: Text('$c ${c == 1 ? 'Copy' : 'Copies'}'),
                                  selected: d.copies == c,
                                  onSelected: (_) => setState(
                                    () => _draft = d.copyWith(copies: c),
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // Store Header & Contact
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Store Header & Contact', style: AppTypography.h4),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showStoreName,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Show Store Display Name'),
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(showStoreName: v)),
                            ),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showLogo,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Show Store Logo'),
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(showLogo: v)),
                            ),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showAddress,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Show Store Address'),
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(showAddress: v)),
                            ),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showPhone,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Show Store Phone'),
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(showPhone: v)),
                            ),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showGstin,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Show Shop GSTIN'),
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(showGstin: v)),
                            ),
                            TextFormField(
                              decoration: const InputDecoration(
                                labelText: 'Store Tagline (optional)',
                              ),
                              initialValue: d.tagline,
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(tagline: v)),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            TextFormField(
                              decoration: const InputDecoration(
                                labelText: 'Header Title / Copy Type',
                              ),
                              initialValue: d.headerNote,
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(headerNote: v)),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            TextFormField(
                              decoration: const InputDecoration(
                                labelText: 'FSSAI / License No (optional)',
                              ),
                              initialValue: d.fssaiNo,
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(fssaiNo: v)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // Meta, Cashier & Token
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Bill Metadata & Columns', style: AppTypography.h4),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showCustomerDetails,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Customer Details'),
                              onChanged: (v) => setState(
                                () => _draft = d.copyWith(showCustomerDetails: v),
                              ),
                            ),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showCashier,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Show Cashier Name'),
                              onChanged: (v) => setState(
                                () => _draft = d.copyWith(showCashier: v),
                              ),
                            ),
                            if (d.showCashier) ...[
                              TextFormField(
                                decoration: const InputDecoration(labelText: 'Cashier Name'),
                                initialValue: d.cashierName,
                                onChanged: (v) =>
                                    setState(() => _draft = d.copyWith(cashierName: v)),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                            ],
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showTokenNo,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Show Token / Order No'),
                              onChanged: (v) => setState(
                                () => _draft = d.copyWith(showTokenNo: v),
                              ),
                            ),
                            if (d.showTokenNo) ...[
                              TextFormField(
                                decoration: const InputDecoration(labelText: 'Token Prefix'),
                                initialValue: d.tokenPrefix,
                                onChanged: (v) =>
                                    setState(() => _draft = d.copyWith(tokenPrefix: v)),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                            ],
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showCode,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Show Item Barcode / SKU'),
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(showCode: v)),
                            ),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showUnit,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Show Item Unit'),
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(showUnit: v)),
                            ),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showRate,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Show Unit Rate Column'),
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(showRate: v)),
                            ),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showDiscountLine,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Show Discount Savings'),
                              onChanged: (v) => setState(
                                () => _draft = d.copyWith(showDiscountLine: v),
                              ),
                            ),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showGstBreakup,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Show GST Breakup'),
                              onChanged: (v) => setState(
                                () => _draft = d.copyWith(showGstBreakup: v),
                              ),
                            ),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showWords,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Amount in Words'),
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(showWords: v)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // Custom Receipt Fields (shared full editor)
                      AppCard(
                        child: DocumentCustomFieldsEditor(
                          title: 'Custom Receipt Fields',
                          fields: d.customFields,
                          onChanged: (next) =>
                              setState(() => _draft = d.copyWith(customFields: next)),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // QR & Footer
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('QR Codes & Receipt Footer', style: AppTypography.h4),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showUpiQr,
                              activeTrackColor: AppColors.primary,
                              title: const Text('UPI Payment QR'),
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(showUpiQr: v)),
                            ),
                            if (d.showUpiQr) ...[
                              TextFormField(
                                decoration: const InputDecoration(
                                  labelText: 'UPI ID *',
                                  hintText: 'store@okicici',
                                ),
                                initialValue: d.upiId,
                                onChanged: (v) =>
                                    setState(() => _draft = d.copyWith(upiId: v)),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              TextFormField(
                                decoration: const InputDecoration(labelText: 'UPI QR Caption'),
                                initialValue: d.upiCaption,
                                onChanged: (v) =>
                                    setState(() => _draft = d.copyWith(upiCaption: v)),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                            ],
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showStoreQr,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Digital Store QR'),
                              onChanged: (v) => setState(
                                () => _draft = d.copyWith(showStoreQr: v),
                              ),
                            ),
                            if (d.showStoreQr) ...[
                              TextFormField(
                                decoration: const InputDecoration(
                                  labelText: 'Storefront URL',
                                  hintText: 'https://store.inventq.in/myshop',
                                ),
                                initialValue: d.storeUrl,
                                onChanged: (v) =>
                                    setState(() => _draft = d.copyWith(storeUrl: v)),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              TextFormField(
                                decoration: const InputDecoration(labelText: 'Store QR Caption'),
                                initialValue: d.storeCaption,
                                onChanged: (v) =>
                                    setState(() => _draft = d.copyWith(storeCaption: v)),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                            ],
                            TextFormField(
                              decoration: const InputDecoration(labelText: 'Footer Greeting'),
                              initialValue: d.footerNote,
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(footerNote: v)),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            TextFormField(
                              decoration: const InputDecoration(
                                labelText: 'Return Policy / Terms',
                              ),
                              initialValue: d.terms,
                              maxLines: 2,
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(terms: v)),
                            ),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showComputerGenerated,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Computer-Generated Receipt Notice'),
                              onChanged: (v) => setState(
                                () => _draft = d.copyWith(showComputerGenerated: v),
                              ),
                            ),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: d.showTearLine,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Show Paper Cut Tear Line'),
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(showTearLine: v)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),

                      Text('Live Thermal Slip Preview', style: AppTypography.label),
                      const SizedBox(height: AppSpacing.xs),
                      Center(
                        child: ThermalReceiptView(
                          sale: ReceiptPrintService.buildDiagnosticSampleSale(),
                          shop: shop,
                          gstConfig: gst,
                          template: d,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: AppButton(
                    text: 'Save Bill Settings',
                    isFullWidth: true,
                    isLoading: _saving,
                    onPressed: _save,
                  ),
                ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }
}
