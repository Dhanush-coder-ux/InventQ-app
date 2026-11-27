import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid UPI ID (e.g. store@okicici).'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await ref.read(settingsRepositoryProvider).saveReceiptTemplate(tpl);
      ref.read(settingsDataVersionProvider.notifier).state++;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('POS bill & thermal receipt settings saved.'),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: AppColors.error),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _printTestSlip() async {
    final tpl = _draft;
    if (tpl == null) return;
    final shop = ref.read(authControllerProvider.select((s) => s.currentShop));
    final gst = ref.read(gstConfigProvider).valueOrNull;
    final printers = ref.read(printersListProvider).valueOrNull ?? const [];
    final defaultPrinter = printers.where((p) => p.isDefault).firstOrNull;
    final res = await ref.read(receiptPrintServiceProvider).printSale(
          sale: ReceiptPrintService.buildDiagnosticSampleSale(),
          shopInfo: ShopPrintMetadata.resolve(shop: shop, gstConfig: gst),
          template: tpl,
          printer: defaultPrinter,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(res.message)),
    );
  }

  void _addCustomField() {
    final tpl = _draft;
    if (tpl == null) return;
    if (tpl.customFields.length >= 10) return;
    final next = DocumentCustomField(
      id: 'rf_${DateTime.now().millisecondsSinceEpoch}',
      label: 'Doctor / Ref Name',
    );
    setState(
      () => _draft = tpl.copyWith(customFields: [...tpl.customFields, next]),
    );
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
                                  selectedColor: AppColors.primaryLighter,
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
                                    selectedColor: AppColors.primaryLighter,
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
                                  selectedColor: AppColors.primaryLighter,
                                  onSelected: (_) => setState(
                                    () => _draft = d.copyWith(templateId: pair.$1),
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
                              value: d.showGstin,
                              activeTrackColor: AppColors.primary,
                              title: const Text('Show Shop GSTIN'),
                              onChanged: (v) =>
                                  setState(() => _draft = d.copyWith(showGstin: v)),
                            ),
                            TextFormField(
                              decoration: const InputDecoration(
                                labelText: 'Header Subtitle / Tagline',
                              ),
                              initialValue: d.headerNote,
                              onChanged: (v) =>
                                  _draft = _draft!.copyWith(headerNote: v),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            TextFormField(
                              decoration: const InputDecoration(
                                labelText: 'FSSAI / License No (optional)',
                              ),
                              initialValue: d.fssaiNo,
                              onChanged: (v) =>
                                  _draft = _draft!.copyWith(fssaiNo: v),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // Custom Receipt Fields
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Custom Receipt Fields',
                                    style: AppTypography.h4,
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: _addCustomField,
                                  icon: const Icon(Icons.add, size: 17),
                                  label: const Text('Add'),
                                ),
                              ],
                            ),
                            if (d.customFields.isEmpty)
                              Text(
                                'Add fields such as Doctor Name, Vehicle No, or Batch note.',
                                style: AppTypography.caption,
                              )
                            else
                              ...List.generate(d.customFields.length, (i) {
                                final f = d.customFields[i];
                                return Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          initialValue: f.label,
                                          decoration: const InputDecoration(
                                            labelText: 'Field Label',
                                            isDense: true,
                                          ),
                                          onChanged: (v) {
                                            final list = [...d.customFields];
                                            list[i] = f.copyWith(label: v);
                                            _draft = d.copyWith(customFields: list);
                                          },
                                        ),
                                      ),
                                      if (i > 0)
                                        IconButton(
                                          icon: const Icon(Icons.arrow_upward, size: 17),
                                          onPressed: () {
                                            final list = [...d.customFields];
                                            final moved = list.removeAt(i);
                                            list.insert(i - 1, moved);
                                            setState(() => _draft = d.copyWith(customFields: list));
                                          },
                                        ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          color: AppColors.error,
                                          size: 18,
                                        ),
                                        onPressed: () {
                                          final list = [...d.customFields]..removeAt(i);
                                          setState(() => _draft = d.copyWith(customFields: list));
                                        },
                                      ),
                                    ],
                                  ),
                                );
                              }),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // Items, Tax & QR
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Items, Totals & QR Codes', style: AppTypography.h4),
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
                                    _draft = _draft!.copyWith(upiId: v),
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
                            TextFormField(
                              decoration: const InputDecoration(
                                labelText: 'Footer Greeting',
                              ),
                              initialValue: d.footerNote,
                              onChanged: (v) =>
                                  _draft = _draft!.copyWith(footerNote: v),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            TextFormField(
                              decoration: const InputDecoration(
                                labelText: 'Return Policy / Terms',
                              ),
                              initialValue: d.terms,
                              maxLines: 2,
                              onChanged: (v) =>
                                  _draft = _draft!.copyWith(terms: v),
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
