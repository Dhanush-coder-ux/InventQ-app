import 'package:mobile_app/core/notifications/toast_service.dart';
import '../../../billing/presentation/widgets/print_feedback.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/pricing_calculator.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../billing/data/services/document_field_resolver.dart';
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
  final _picker = ImagePicker();

  void _ensureDraft(InvoiceTemplateSettingsData loaded) {
    _draft ??= loaded;
  }

  Future<void> _save() async {
    final cfg = _draft;
    if (cfg == null) return;
    if (cfg.showUpiQr &&
        !InvoiceTemplateSettingsData.isValidUpi(cfg.upiId)) {
      ToastService.error('Enter a valid UPI ID (e.g. store@okicici) before saving.');
      return;
    }
    if (cfg.fields.any((f) => f.label.trim().isEmpty)) {
      ToastService.error('All custom invoice fields must have a label.');
      return;
    }

    setState(() => _saving = true);
    try {
      await ref.read(settingsRepositoryProvider).saveInvoiceTemplateSettings(cfg);
      ref.read(settingsDataVersionProvider.notifier).state++;
      if (!mounted) return;
      ToastService.success('Invoice template configuration saved.');
    } catch (e) {
      if (!mounted) return;
      ToastService.error('$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  SaleRecordModel _buildSampleSale({Map<String, String> customValues = const {}}) {
    return SaleRecordModel(
      id: 'inv-sample',
      uiId: 'INV-PREVIEW-001',
      date: DateTime.now(),
      items: [
        SaleItemModel(
          id: '1',
          productId: 'p1',
          name: 'Smart POS Terminal',
          barcode: 'SMPL001',
          hsnCode: '84705010',
          mrp: 1399.0,
          batchName: 'B26-01',
          expiryDate: DateTime(2027, 12, 31),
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
        totalMrp: 1399,
        totalSavings: 0,
        totalQty: 1,
        taxGroups: [
          TaxGroupBreakdown(
            rate: 18.0,
            taxable: 1000.0,
            gstAmount: 180.0,
            cgst: 90.0,
            sgst: 90.0,
          ),
        ],
      ),
      paymentInfos: const {'UPI': 1180.0},
      additionalInfos: customValues.isNotEmpty
          ? {'custom_field_values': customValues}
          : const {},
    );
  }

  Future<void> _printSampleInvoice() async {
    final cfg = _draft;
    if (cfg == null) return;
    final answers = await promptDocumentCustomFields(
      context,
      fields: cfg.fields,
      title: 'Test Invoice Details',
    );
    if (answers == null || !mounted) return;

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
      storeUrl: cfg.storeQrUrl,
      storeCaption: cfg.storeQrCaption,
      showUpiQr: cfg.showUpiQr,
      upiId: cfg.upiId,
      upiCaption: cfg.upiCaption,
      showWords: cfg.amountInWords,
      footerNote: cfg.footerThanks,
      terms: cfg.footerTermsShow ? cfg.footerTerms : '',
      showComputerGenerated: cfg.showComputerGenerated,
      customFields: cfg.fields,
    );
    final res = await ref.read(receiptPrintServiceProvider).printSale(
          sale: _buildSampleSale(customValues: answers),
          shopInfo: shopInfo,
          template: tpl,
          invoiceSettings: cfg,
          gstConfig: gst,
          isInvoice: true,
        );
    if (!mounted) return;
    showPrintFeedback(res);
  }

  Future<void> _pickSignatureImage(InvoiceTemplateSettingsData d) async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 600,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    final bytes = await File(picked.path).readAsBytes();
    if (bytes.length > 2 * 1024 * 1024) {
      if (!mounted) return;
      ToastService.error('Signature image must be smaller than 2 MB.');
      return;
    }
    final dataUrl = 'data:image/png;base64,${base64Encode(bytes)}';
    setState(() => _draft = d.copyWith(signatureImage: dataUrl));
  }

  Future<void> _openDrawSignatureDialog(InvoiceTemplateSettingsData d) async {
    final dataUrl = await showDialog<String>(
      context: context,
      builder: (_) => const _SignaturePadDialog(),
    );
    if (dataUrl != null && mounted) {
      setState(() => _draft = d.copyWith(signatureImage: dataUrl));
    }
  }

  void _addCustomField() {
    final cfg = _draft;
    if (cfg == null) return;
    if (cfg.fields.length >= InvoiceTemplateSettingsData.maxFields) {
      ToastService.info('Maximum 10 custom invoice fields reached.');
      return;
    }
    final next = DocumentCustomField(
      id: 'cf_${DateTime.now().millisecondsSinceEpoch}',
      label: 'Reference No',
    );
    setState(() => _draft = cfg.copyWith(fields: [...cfg.fields, next]));
  }

  Future<void> _resetDefaults() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Invoice Settings?'),
        content: const Text(
          'Restore all invoice template options and custom fields back to defaults?',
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
    setState(() => _draft = const InvoiceTemplateSettingsData());
    ToastService.info('Defaults restored. Tap Save Invoice Template to apply.');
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
            tooltip: 'Reset to Defaults',
            icon: const Icon(Icons.restart_alt_rounded),
            onPressed: _draft == null ? null : _resetDefaults,
          ),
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
                      : _buildTemplatesTab(d, shopInfo, gstConfig),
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
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadii.sm),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AppTypography.bodySmall.copyWith(
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? AppColors.primary : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailsTab(InvoiceTemplateSettingsData d) {
    final sigBytes =
        DocumentFieldResolver.decodeBase64DataUrl(d.signatureImage);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      children: [
        // Custom Invoice Fields (Full React Parity via shared editor)
        AppCard(
          child: DocumentCustomFieldsEditor(
            title: 'Custom Invoice Fields',
            fields: d.fields,
            onAdd: _addCustomField,
            onChanged: (next) =>
                setState(() => _draft = d.copyWith(fields: next)),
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
                      onSelected: (_) =>
                          setState(() => _draft = d.copyWith(signatureMode: m)),
                    );
                  }).toList(),
                ),
                if (d.signatureMode == InvoiceSignatureMode.upload) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _pickSignatureImage(d),
                        icon: const Icon(Icons.upload_file_outlined, size: 18),
                        label: Text(
                          sigBytes == null ? 'Upload Signature' : 'Replace Image',
                        ),
                      ),
                      if (sigBytes != null)
                        TextButton.icon(
                          onPressed: () => setState(
                            () => _draft = d.copyWith(signatureImage: ''),
                          ),
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: AppColors.error,
                          ),
                          label: const Text(
                            'Remove',
                            style: TextStyle(color: AppColors.error),
                          ),
                        ),
                    ],
                  ),
                ] else if (d.signatureMode == InvoiceSignatureMode.draw) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _openDrawSignatureDialog(d),
                        icon: const Icon(Icons.draw_outlined, size: 18),
                        label: Text(
                          sigBytes == null ? 'Draw Signature' : 'Redraw Signature',
                        ),
                      ),
                      if (sigBytes != null)
                        TextButton.icon(
                          onPressed: () => setState(
                            () => _draft = d.copyWith(signatureImage: ''),
                          ),
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: AppColors.error,
                          ),
                          label: const Text(
                            'Clear',
                            style: TextStyle(color: AppColors.error),
                          ),
                        ),
                    ],
                  ),
                ],
                if (d.signatureMode != InvoiceSignatureMode.type &&
                    sigBytes != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    height: 64,
                    width: double.infinity,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Image.memory(sigBytes, fit: BoxFit.contain),
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Signatory Name'),
                  initialValue: d.signatureName,
                  onChanged: (v) =>
                      setState(() => _draft = d.copyWith(signatureName: v)),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Designation'),
                  initialValue: d.signatureDesignation,
                  onChanged: (v) => setState(
                    () => _draft = d.copyWith(signatureDesignation: v),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Signature Label'),
                  initialValue: d.signatureLabel,
                  onChanged: (v) =>
                      setState(() => _draft = d.copyWith(signatureLabel: v)),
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
                  onChanged: (v) => setState(() => _draft = d.copyWith(upiId: v)),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'UPI Caption'),
                  initialValue: d.upiCaption,
                  onChanged: (v) =>
                      setState(() => _draft = d.copyWith(upiCaption: v)),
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
                  onChanged: (v) =>
                      setState(() => _draft = d.copyWith(storeQrUrl: v)),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Store QR Caption'),
                  initialValue: d.storeQrCaption,
                  onChanged: (v) =>
                      setState(() => _draft = d.copyWith(storeQrCaption: v)),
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
                onChanged: (v) =>
                    setState(() => _draft = d.copyWith(footerThanks: v)),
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
                  onChanged: (v) =>
                      setState(() => _draft = d.copyWith(footerTerms: v)),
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
    GstConfigSettings? gstConfig,
  ) {
    final accent = switch (d.template) {
      InvoiceTemplateStyle.minimal => Colors.black87,
      InvoiceTemplateStyle.modern => const Color(0xFF1E293B),
      InvoiceTemplateStyle.forestGreen => AppColors.primaryDark,
      InvoiceTemplateStyle.inventq => AppColors.primary,
      InvoiceTemplateStyle.classic => Colors.indigo.shade800,
    };
    final sample = _buildSampleSale();
    final isGstEnabled = (gstConfig?.isGstRegistered ?? (shopInfo.gstin != null)) &&
        (gstConfig?.includeGstOnInvoices ?? true);
    final visibleFields = d.fields.where((f) => f.show).toList();
    final customerFields =
        visibleFields.where((f) => f.placement == 'customer').toList();
    final itemColFields = visibleFields
        .where((f) => f.placement == 'item' && f.itemShow == 'column')
        .take(InvoiceTemplateSettingsData.maxItemColumns)
        .toList();
    final itemUnderFields = visibleFields
        .where((f) => f.placement == 'item' && f.itemShow != 'column')
        .toList();
    final belowFields =
        visibleFields.where((f) => f.placement == 'below').toList();
    final sigBytes = (d.signatureMode != InvoiceSignatureMode.type)
        ? DocumentFieldResolver.decodeBase64DataUrl(d.signatureImage)
        : null;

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
                          isGstEnabled ? 'TAX INVOICE' : 'INVOICE',
                          style: AppTypography.monoBold.copyWith(
                            color: accent,
                            fontSize: 15,
                          ),
                        ),
                        Text(shopInfo.name, style: AppTypography.h4),
                        if (shopInfo.address.isNotEmpty)
                          Text(shopInfo.address, style: AppTypography.caption),
                        if (isGstEnabled && shopInfo.gstin != null)
                          Text('GSTIN: ${shopInfo.gstin}', style: AppTypography.monoSmall),
                      ],
                    ),
                  ),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('INV-0042', style: TextStyle(fontWeight: FontWeight.bold)),
                      Text('Today', style: TextStyle(fontSize: 11)),
                    ],
                  ),
                ],
              ),
              if (customerFields.isNotEmpty) ...[
                const SizedBox(height: 6),
                for (final f in customerFields)
                  Text(
                    '${f.label}: ${f.mode == 'ask' ? '[Prompt at Billing]' : (f.value.isEmpty ? '—' : f.value)}',
                    style: AppTypography.caption,
                  ),
              ],
              const Divider(),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                color: accent.withValues(alpha: 0.08),
                child: Row(
                  children: [
                    const Expanded(
                      flex: 4,
                      child: Text(
                        'ITEM',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                    ...itemColFields.map(
                      (f) => Expanded(
                        flex: 2,
                        child: Text(
                          f.label.toUpperCase(),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const Expanded(
                      flex: 2,
                      child: Text(
                        'TOTAL',
                        textAlign: TextAlign.right,
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sample.items.first.name, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                        for (final f in itemUnderFields)
                          Text(
                            '${f.label}: ${f.itemSource == 'product' ? DocumentFieldResolver.resolveItemAttr(sample.items.first, f.attr, sale: sample) : (f.value.isEmpty ? '[Ask]' : f.value)}',
                            style: AppTypography.caption.copyWith(fontSize: 9),
                          ),
                      ],
                    ),
                  ),
                  ...itemColFields.map((f) {
                    final v = f.itemSource == 'product'
                        ? DocumentFieldResolver.resolveItemAttr(sample.items.first, f.attr, sale: sample)
                        : (f.value.isEmpty ? '[Ask]' : f.value);
                    return Expanded(
                      flex: 2,
                      child: Text(
                        v.isEmpty ? '-' : v,
                        textAlign: TextAlign.center,
                        style: AppTypography.caption.copyWith(fontSize: 9),
                      ),
                    );
                  }),
                  const Expanded(
                    flex: 2,
                    child: Text(
                      '₹1,180.00',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              if (d.amountInWords) ...[
                const SizedBox(height: 8),
                Text(
                  'Amount in words: ${DocumentFieldResolver.amountInWordsInr(1180)}',
                  style: AppTypography.caption,
                ),
              ],
              for (final f in belowFields)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${f.label}: ${f.mode == 'ask' ? '[Prompt at Billing]' : (f.value.isEmpty ? '—' : f.value)}',
                    style: AppTypography.caption,
                  ),
                ),
              const Divider(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (d.showUpiQr || d.showStoreQr)
                    Wrap(
                      spacing: 12,
                      children: [
                        if (d.showUpiQr)
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              InlineQrCodeView(
                                data: InvoiceTemplateSettingsData.isValidUpi(d.upiId)
                                    ? DocumentFieldResolver.buildUpiUri(
                                        upiId: d.upiId,
                                        payeeName: shopInfo.name,
                                      )
                                    : 'upi://pay?pa=store@okicici',
                                size: 44,
                              ),
                              const SizedBox(height: 2),
                              Text(d.upiCaption, style: AppTypography.caption.copyWith(fontSize: 9)),
                            ],
                          ),
                        if (d.showStoreQr)
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              InlineQrCodeView(
                                data: d.storeQrUrl.trim().isNotEmpty
                                    ? d.storeQrUrl.trim()
                                    : 'https://inventq.in',
                                size: 44,
                              ),
                              const SizedBox(height: 2),
                              Text(d.storeQrCaption, style: AppTypography.caption.copyWith(fontSize: 9)),
                            ],
                          ),
                      ],
                    ),
                  if (d.signatureShow)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (sigBytes != null)
                          Image.memory(sigBytes, width: 90, height: 32, fit: BoxFit.contain)
                        else if (d.signatureName.isNotEmpty)
                          Text(
                            d.signatureName,
                            style: AppTypography.captionBold.copyWith(fontStyle: FontStyle.italic),
                          ),
                        if (d.signatureDesignation.isNotEmpty)
                          Text(d.signatureDesignation, style: AppTypography.caption),
                        Text(d.signatureLabel, style: AppTypography.captionBold),
                      ],
                    ),
                ],
              ),
              if (d.footerThanks.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(d.footerThanks, style: AppTypography.captionBold),
              ],
              if (d.footerTermsShow && d.footerTerms.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(d.footerTerms, style: AppTypography.caption),
              ],
              if (d.showComputerGenerated) ...[
                const SizedBox(height: 6),
                Center(
                  child: Text(
                    'This is a computer-generated invoice.',
                    style: AppTypography.caption.copyWith(color: AppColors.textMuted),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SignaturePadDialog extends StatefulWidget {
  const _SignaturePadDialog();

  @override
  State<_SignaturePadDialog> createState() => _SignaturePadDialogState();
}

class _SignaturePadDialogState extends State<_SignaturePadDialog> {
  final List<List<Offset>> _strokes = [];
  static const _canvasSize = Size(280, 120);

  Future<String> _exportPngDataUrl() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      Offset.zero & _canvasSize,
      Paint()..color = Colors.white,
    );
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final stroke in _strokes) {
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, 1.3, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
      } else {
        for (int i = 0; i < stroke.length - 1; i++) {
          canvas.drawLine(stroke[i], stroke[i + 1], paint);
        }
      }
    }
    final pic = recorder.endRecording();
    final img = await pic.toImage(
      _canvasSize.width.toInt(),
      _canvasSize.height.toInt(),
    );
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData!.buffer.asUint8List();
    return 'data:image/png;base64,${base64Encode(bytes)}';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Draw Signature'),
      content: SizedBox(
        width: _canvasSize.width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: _canvasSize.width,
              height: _canvasSize.height,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadii.sm),
                border: Border.all(color: AppColors.border),
              ),
              child: GestureDetector(
                onPanStart: (details) {
                  setState(() => _strokes.add([details.localPosition]));
                },
                onPanUpdate: (details) {
                  final pos = Offset(
                    details.localPosition.dx.clamp(0, _canvasSize.width),
                    details.localPosition.dy.clamp(0, _canvasSize.height),
                  );
                  setState(() => _strokes.last.add(pos));
                },
                child: CustomPaint(
                  size: _canvasSize,
                  painter: _SignaturePainter(_strokes),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => setState(() => _strokes.clear()),
                child: const Text('Clear'),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _strokes.isEmpty
              ? null
              : () async {
                  final url = await _exportPngDataUrl();
                  if (context.mounted) Navigator.of(context).pop(url);
                },
          child: const Text('Use Signature'),
        ),
      ],
    );
  }
}

class _SignaturePainter extends CustomPainter {
  final List<List<Offset>> strokes;

  _SignaturePainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, 1.3, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
      } else {
        for (int i = 0; i < stroke.length - 1; i++) {
          canvas.drawLine(stroke[i], stroke[i + 1], paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
