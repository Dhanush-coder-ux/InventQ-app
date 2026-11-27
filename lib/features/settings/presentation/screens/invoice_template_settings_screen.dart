import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/pricing_calculator.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../billing/data/services/receipt_print_service.dart';
import '../../../sales/data/models/sale_record_model.dart';
import '../../data/models/settings_model.dart';
import '../../data/providers/settings_providers.dart';

class InvoiceTemplateSettingsScreen extends ConsumerStatefulWidget {
  const InvoiceTemplateSettingsScreen({super.key});

  @override
  ConsumerState<InvoiceTemplateSettingsScreen> createState() =>
      _InvoiceTemplateSettingsScreenState();
}

class _InvoiceTemplateSettingsScreenState
    extends ConsumerState<InvoiceTemplateSettingsScreen> {
  int _selectedTab = 0; // 0: Details & Fields, 1: Templates & Paper
  InvoiceTemplateSettingsData? _draft;
  bool _saving = false;

  void _ensureDraft(InvoiceTemplateSettingsData loaded) {
    _draft ??= loaded;
  }

  Future<void> _save() async {
    final cfg = _draft;
    if (cfg == null) return;
    if (cfg.showUpiQr &&
        !InvoiceTemplateSettingsData.isValidUpi(cfg.upiId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid UPI ID (e.g. store@okicici) before saving.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }
    if (cfg.fields.any((f) => f.label.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('All custom invoice fields must have a label.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await ref.read(settingsRepositoryProvider).saveInvoiceTemplateSettings(cfg);
      ref.read(settingsDataVersionProvider.notifier).state++;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invoice template configuration saved.'),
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

  Future<void> _printSampleInvoice() async {
    final cfg = _draft;
    if (cfg == null) return;
    final shop = ref.read(authControllerProvider.select((s) => s.currentShop));
    final gst = ref.read(gstConfigProvider).valueOrNull;
    final shopInfo = ShopPrintMetadata.resolve(shop: shop, gstConfig: gst);
    final tpl = ReceiptTemplateConfig(
      paperWidth: cfg.paperSize == InvoicePaperSize.a5
          ? PaperWidth.a5
          : PaperWidth.a4,
      orientation: cfg.orientation.name,
      showGstin: gst?.isGstRegistered ?? true,
      showStoreQr: cfg.showStoreQr,
      footerNote: cfg.footerThanks,
    );
    final sample = SaleRecordModel(
      id: 'inv-sample',
      uiId: 'INV-PREVIEW-001',
      date: DateTime.now(),
      items: const [
        SaleItemModel(
          id: '1',
          productId: 'p1',
          name: 'Sample Hardware Device',
          barcode: 'SMPL001',
          quantity: 1,
          unitPrice: 1180.0,
          finalInclusive: 1180.0,
          taxableValue: 1000.0,
          gstRate: 18.0,
          gstAmount: 180.0,
        ),
      ],
      calculationInfos: const BillTotals(
        baseSubtotal: 1180,
        subtotal: 1180,
        productDiscountTotal: 0,
        lineDiscountTotal: 0,
        billDiscountTotal: 0,
        totalDiscountGiven: 0,
        totalTaxable: 1000,
        totalGst: 180,
        gross: 1180,
        roundOff: 0,
        payable: 1180,
        totalMrp: 1180,
        totalSavings: 0,
        totalQty: 1,
      ),
      paymentInfos: const {'UPI': 1180.0},
    );
    final res = await ref.read(receiptPrintServiceProvider).printSale(
          sale: sample,
          shopInfo: shopInfo,
          template: tpl,
          isInvoice: true,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(res.message)),
    );
  }

  void _addCustomField() {
    final cfg = _draft;
    if (cfg == null) return;
    if (cfg.fields.length >= InvoiceTemplateSettingsData.maxFields) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Maximum 10 custom invoice fields reached.'),
        ),
      );
      return;
    }
    final next = DocumentCustomField(
      id: 'cf_${DateTime.now().millisecondsSinceEpoch}',
      label: 'Reference No',
    );
    setState(() => _draft = cfg.copyWith(fields: [...cfg.fields, next]));
  }

  @override
  Widget build(BuildContext context) {
    final invAsync = ref.watch(invoiceTemplateProvider);
    final activeShop =
        ref.watch(authControllerProvider.select((s) => s.currentShop));
    final gstConfig = ref.watch(gstConfigProvider).valueOrNull;
    final shopInfo = ShopPrintMetadata.resolve(
      shop: activeShop,
      gstConfig: gstConfig,
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Invoice Settings (A4/A5)'),
        actions: [
          IconButton(
            tooltip: 'Print Sample PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: _draft == null ? null : _printSampleInvoice,
          ),
        ],
      ),
      body: invAsync.when(
        data: (loaded) {
          _ensureDraft(loaded);
          final d = _draft!;
          return SafeArea(
            top: false,
            child: Column(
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
                        _tabBtn(0, 'Details & Fields'),
                        _tabBtn(1, 'Templates & Preview'),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: _selectedTab == 0
                      ? _buildDetailsTab(d)
                      : _buildTemplatesTab(d, shopInfo),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: AppButton(
                    text: 'Save Invoice Template',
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

  Widget _tabBtn(int idx, String label) {
    final active = _selectedTab == idx;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedTab = idx),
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

  Widget _buildDetailsTab(InvoiceTemplateSettingsData d) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      children: [
        // Custom Invoice Fields
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('Custom Invoice Fields', style: AppTypography.h4),
                  ),
                  TextButton.icon(
                    onPressed: _addCustomField,
                    icon: const Icon(Icons.add, size: 17),
                    label: const Text('Add Field'),
                  ),
                ],
              ),
              if (d.fields.isEmpty)
                Text(
                  'No custom invoice fields configured (up to 10 supported).',
                  style: AppTypography.caption,
                )
              else
                ...List.generate(d.fields.length, (i) {
                  final f = d.fields[i];
                  return Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.border),
                        borderRadius: BorderRadius.circular(AppRadii.md),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  initialValue: f.label,
                                  decoration: const InputDecoration(
                                    labelText: 'Field Label *',
                                    isDense: true,
                                  ),
                                  onChanged: (v) {
                                    final list = [...d.fields];
                                    list[i] = f.copyWith(label: v);
                                    setState(() => _draft = d.copyWith(fields: list));
                                  },
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: AppColors.error,
                                  size: 18,
                                ),
                                onPressed: () {
                                  final list = [...d.fields]..removeAt(i);
                                  setState(() => _draft = d.copyWith(fields: list));
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: f.placement,
                                  isDense: true,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Placement',
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: 'customer',
                                      child: Text('Customer Info', overflow: TextOverflow.ellipsis),
                                    ),
                                    DropdownMenuItem(
                                      value: 'item',
                                      child: Text('Line Item', overflow: TextOverflow.ellipsis),
                                    ),
                                    DropdownMenuItem(
                                      value: 'below',
                                      child: Text('Below Table', overflow: TextOverflow.ellipsis),
                                    ),
                                  ],
                                  onChanged: (v) {
                                    if (v == null) return;
                                    final list = [...d.fields];
                                    list[i] = f.copyWith(placement: v);
                                    setState(() => _draft = d.copyWith(fields: list));
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: f.type,
                                  isDense: true,
                                  isExpanded: true,
                                  decoration: const InputDecoration(labelText: 'Type'),
                                  items: const [
                                    DropdownMenuItem(value: 'text', child: Text('Text')),
                                    DropdownMenuItem(value: 'number', child: Text('Number')),
                                    DropdownMenuItem(value: 'date', child: Text('Date')),
                                    DropdownMenuItem(value: 'phone', child: Text('Phone')),
                                  ],
                                  onChanged: (v) {
                                    if (v == null) return;
                                    final list = [...d.fields];
                                    list[i] = f.copyWith(type: v);
                                    setState(() => _draft = d.copyWith(fields: list));
                                  },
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
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Authorized Signature
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: d.signatureShow,
                activeTrackColor: AppColors.primary,
                title: Text('Authorized Signature Block', style: AppTypography.h4),
                onChanged: (v) =>
                    setState(() => _draft = d.copyWith(signatureShow: v)),
              ),
              if (d.signatureShow) ...[
                Wrap(
                  spacing: 8,
                  children: InvoiceSignatureMode.values.map((m) {
                    return ChoiceChip(
                      label: Text(m.label),
                      selected: d.signatureMode == m,
                      selectedColor: AppColors.primaryLighter,
                      onSelected: (_) =>
                          setState(() => _draft = d.copyWith(signatureMode: m)),
                    );
                  }).toList(),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Signatory Name'),
                  initialValue: d.signatureName,
                  onChanged: (v) =>
                      _draft = _draft!.copyWith(signatureName: v),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Designation'),
                  initialValue: d.signatureDesignation,
                  onChanged: (v) =>
                      _draft = _draft!.copyWith(signatureDesignation: v),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Signature Label'),
                  initialValue: d.signatureLabel,
                  onChanged: (v) =>
                      _draft = _draft!.copyWith(signatureLabel: v),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // UPI & Digital Store QR
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('QR Codes on Invoice', style: AppTypography.h4),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: d.showUpiQr,
                activeTrackColor: AppColors.primary,
                title: const Text('Show UPI Payment QR'),
                onChanged: (v) =>
                    setState(() => _draft = d.copyWith(showUpiQr: v)),
              ),
              if (d.showUpiQr) ...[
                TextFormField(
                  decoration: const InputDecoration(
                    labelText: 'Merchant UPI ID *',
                    hintText: 'store@okicici',
                  ),
                  initialValue: d.upiId,
                  onChanged: (v) => _draft = _draft!.copyWith(upiId: v),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'UPI Caption'),
                  initialValue: d.upiCaption,
                  onChanged: (v) => _draft = _draft!.copyWith(upiCaption: v),
                ),
              ],
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: d.showStoreQr,
                activeTrackColor: AppColors.primary,
                title: const Text('Show Digital Store QR'),
                onChanged: (v) =>
                    setState(() => _draft = d.copyWith(showStoreQr: v)),
              ),
              if (d.showStoreQr) ...[
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Storefront URL'),
                  initialValue: d.storeQrUrl,
                  onChanged: (v) => _draft = _draft!.copyWith(storeQrUrl: v),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Store QR Caption'),
                  initialValue: d.storeQrCaption,
                  onChanged: (v) =>
                      _draft = _draft!.copyWith(storeQrCaption: v),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),

        // Footer & Legal Notes
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Footer & Legal Declarations', style: AppTypography.h4),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                decoration: const InputDecoration(labelText: 'Thank You Note'),
                initialValue: d.footerThanks,
                onChanged: (v) => _draft = _draft!.copyWith(footerThanks: v),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: d.footerTermsShow,
                activeTrackColor: AppColors.primary,
                title: const Text('Show Terms & Conditions'),
                onChanged: (v) =>
                    setState(() => _draft = d.copyWith(footerTermsShow: v)),
              ),
              if (d.footerTermsShow)
                TextFormField(
                  initialValue: d.footerTerms,
                  maxLength: 300,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Terms & Conditions (max 300 chars)',
                  ),
                  onChanged: (v) => _draft = _draft!.copyWith(footerTerms: v),
                ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: d.amountInWords,
                activeTrackColor: AppColors.primary,
                title: const Text('Show Amount in Words'),
                onChanged: (v) =>
                    setState(() => _draft = d.copyWith(amountInWords: v)),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: d.showComputerGenerated,
                activeTrackColor: AppColors.primary,
                title: const Text('Computer-Generated Notice'),
                onChanged: (v) => setState(
                  () => _draft = d.copyWith(showComputerGenerated: v),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTemplatesTab(
    InvoiceTemplateSettingsData d,
    ShopPrintMetadata shopInfo,
  ) {
    final accent = switch (d.template) {
      InvoiceTemplateStyle.minimal => Colors.black87,
      InvoiceTemplateStyle.modern => const Color(0xFF1E293B),
      InvoiceTemplateStyle.forestGreen => AppColors.primaryDark,
      InvoiceTemplateStyle.inventq => AppColors.primary,
      InvoiceTemplateStyle.classic => Colors.indigo.shade800,
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Paper Format & Orientation', style: AppTypography.h4),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: 8,
                children: InvoicePaperSize.values.map((s) {
                  return ChoiceChip(
                    label: Text(s.label),
                    selected: d.paperSize == s,
                    selectedColor: AppColors.primaryLighter,
                    onSelected: (_) =>
                        setState(() => _draft = d.copyWith(paperSize: s)),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: InvoiceOrientation.values.map((o) {
                  return ChoiceChip(
                    label: Text(o.label),
                    selected: d.orientation == o,
                    selectedColor: AppColors.primaryLighter,
                    onSelected: (_) =>
                        setState(() => _draft = d.copyWith(orientation: o)),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Invoice Theme (${InvoiceTemplateStyle.values.length} Themes)',
                  style: AppTypography.h4),
              const SizedBox(height: AppSpacing.sm),
              ...InvoiceTemplateStyle.values.map((style) {
                final selected = d.template == style;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    onTap: () => setState(() => _draft = d.copyWith(template: style)),
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadii.md),
                        border: Border.all(
                          color: selected ? AppColors.primary : AppColors.border,
                          width: selected ? 1.6 : 1,
                        ),
                        color: selected
                            ? AppColors.primaryLighter.withValues(alpha: 0.4)
                            : Colors.white,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(style.label, style: AppTypography.h4),
                                Text(style.description, style: AppTypography.caption),
                              ],
                            ),
                          ),
                          if (selected)
                            const AppBadge(
                              label: 'ACTIVE',
                              type: AppBadgeType.success,
                              showDot: false,
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Live Invoice Preview (${d.paperSize.label} · ${d.orientation.label})',
          style: AppTypography.label,
        ),
        const SizedBox(height: AppSpacing.xs),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(color: accent, width: 1.4),
          ),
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
                        Text(
                          'TAX INVOICE',
                          style: AppTypography.monoBold.copyWith(
                            color: accent,
                            fontSize: 15,
                          ),
                        ),
                        Text(shopInfo.name, style: AppTypography.h4),
                        if (shopInfo.address.isNotEmpty)
                          Text(shopInfo.address, style: AppTypography.caption),
                        if (shopInfo.gstin != null)
                          Text('GSTIN: ${shopInfo.gstin}', style: AppTypography.monoSmall),
                      ],
                    ),
                  ),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('INV-0042', style: TextStyle(fontWeight: FontWeight.bold)),
                      Text('27 Nov 2026', style: TextStyle(fontSize: 11)),
                    ],
                  ),
                ],
              ),
              const Divider(),
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: Text('Smart POS Terminal', style: TextStyle(fontSize: 12))),
                  Text('₹1,180.00', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                ],
              ),
              if (d.amountInWords) ...[
                const SizedBox(height: 6),
                Text(
                  'Amount in words: One Thousand One Hundred Eighty Rupees Only',
                  style: AppTypography.caption,
                ),
              ],
              const Divider(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (d.showUpiQr || d.showStoreQr)
                    Row(
                      children: [
                        const Icon(Icons.qr_code_2_rounded, size: 32),
                        const SizedBox(width: 6),
                        Text(
                          d.showUpiQr ? d.upiCaption : d.storeQrCaption,
                          style: AppTypography.caption,
                        ),
                      ],
                    ),
                  if (d.signatureShow)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          d.signatureName.isNotEmpty
                              ? d.signatureName
                              : d.signatureLabel,
                          style: AppTypography.captionBold,
                        ),
                        Text(d.signatureDesignation, style: AppTypography.caption),
                      ],
                    ),
                ],
              ),
              if (d.footerTermsShow && d.footerTerms.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(d.footerTerms, style: AppTypography.caption),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
