import 'package:mobile_app/core/notifications/toast_service.dart';
import '../widgets/print_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../sales/data/models/sale_record_model.dart';
import '../../../settings/data/models/settings_model.dart';
import '../../../settings/data/providers/settings_providers.dart';
import '../../data/services/document_field_resolver.dart';
import '../../data/services/receipt_print_service.dart';

class InvoicePreviewScreen extends ConsumerWidget {
  final SaleRecordModel sale;

  const InvoicePreviewScreen({super.key, required this.sale});

  ShopPrintMetadata _shopInfo(WidgetRef ref) {
    final shop = ref.watch(authControllerProvider.select((s) => s.currentShop));
    final gst = ref.watch(gstConfigProvider).valueOrNull;
    return ShopPrintMetadata.resolve(shop: shop, gstConfig: gst);
  }

  PrinterDeviceConfig? _defaultInvoicePrinter(WidgetRef ref) {
    final printers = ref.read(printersListProvider).valueOrNull;
    if (printers == null || printers.isEmpty) return null;
    for (final p in printers) {
      if (p.isDefault && p.role == PrinterRole.receipt) return p;
    }
    return null;
  }

  Color _accentFor(InvoiceTemplateStyle style) {
    switch (style) {
      case InvoiceTemplateStyle.minimal:
        return Colors.black87;
      case InvoiceTemplateStyle.modern:
        return const Color(0xFF1E293B);
      case InvoiceTemplateStyle.forestGreen:
        return AppColors.primaryDark;
      case InvoiceTemplateStyle.inventq:
        return AppColors.primary;
      case InvoiceTemplateStyle.classic:
        return Colors.indigo.shade800;
    }
  }

  Future<void> _handleShare(BuildContext context, WidgetRef ref) async {
    final tpl = await ref
        .read(receiptTemplateProvider.future)
        .catchError((_) => const ReceiptTemplateConfig());
    final inv = await ref
        .read(invoiceTemplateProvider.future)
        .catchError((_) => const InvoiceTemplateSettingsData());
    final gst = ref.read(gstConfigProvider).valueOrNull;
    if (!context.mounted) return;
    final res = await ref.read(receiptPrintServiceProvider).shareSalePdf(
          sale: sale,
          shopInfo: _shopInfo(ref),
          template: tpl,
          invoiceSettings: inv,
          gstConfig: gst,
          isInvoice: true,
        );
    if (!context.mounted) return;
    showPrintFeedback(res);
  }

  Future<void> _handlePrint(BuildContext context, WidgetRef ref) async {
    final tpl = await ref
        .read(receiptTemplateProvider.future)
        .catchError((_) => const ReceiptTemplateConfig());
    final inv = await ref
        .read(invoiceTemplateProvider.future)
        .catchError((_) => const InvoiceTemplateSettingsData());
    final gst = ref.read(gstConfigProvider).valueOrNull;
    final shopInfo = _shopInfo(ref);
    final service = ref.read(receiptPrintServiceProvider);
    final res = await service.printSale(
      sale: sale,
      shopInfo: shopInfo,
      template: tpl,
      invoiceSettings: inv,
      gstConfig: gst,
      printer: _defaultInvoicePrinter(ref),
      isInvoice: true,
    );
    if (!context.mounted) return;
    showPrintFeedback(
      res,
      action: res.outcome == PrintOutcome.unsupportedTransport
          ? ToastAction(label: 'System PDF', onPressed: () async {
              final pdfRes = await service.printSale(
                sale: sale, shopInfo: shopInfo, template: tpl,
                invoiceSettings: inv, gstConfig: gst, printer: null, isInvoice: true,
              );
              if (context.mounted) showPrintFeedback(pdfRes);
            })
          : null,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customer = sale.customer;
    final totals = sale.calculationInfos;
    final shopInfo = _shopInfo(ref);
    final gst = ref.watch(gstConfigProvider).valueOrNull;
    final inv =
        ref.watch(invoiceTemplateProvider).valueOrNull ??
        const InvoiceTemplateSettingsData();

    final accent = _accentFor(inv.template);
    final isGstEnabled = (gst?.isGstRegistered ?? (shopInfo.gstin != null)) &&
        (gst?.includeGstOnInvoices ?? true);
    final visibleFields = inv.fields.where((f) => f.show).toList();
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
    final sigBytes = (inv.signatureMode != InvoiceSignatureMode.type)
        ? DocumentFieldResolver.decodeBase64DataUrl(inv.signatureImage)
        : null;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text('Tax Invoice ${sale.uiId}', style: AppTypography.h3),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.share, color: AppColors.textSecondary),
            tooltip: 'Share Tax Invoice PDF',
            onPressed: () => _handleShare(context, ref),
          ),
          IconButton(
            icon: const Icon(Icons.print, color: AppColors.textSecondary),
            tooltip: 'Print ${inv.paperSize.label} Tax Invoice',
            onPressed: () => _handlePrint(context, ref),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  AppBadge(
                    label: '${inv.paperSize.label} · ${inv.orientation.label}',
                    type: AppBadgeType.info,
                    showDot: false,
                  ),
                  const SizedBox(width: 8),
                  AppBadge(
                    label: inv.template.label,
                    type: AppBadgeType.neutral,
                    showDot: false,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.2),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isGstEnabled ? 'TAX INVOICE' : 'INVOICE',
                                style: AppTypography.monoBold.copyWith(fontSize: 18, color: accent),
                              ),
                              const SizedBox(height: 4),
                              Text(shopInfo.name, style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.bold)),
                              if (shopInfo.address.isNotEmpty)
                                Text(shopInfo.address, style: AppTypography.caption),
                              if (shopInfo.phone.isNotEmpty)
                                Text('Phone: ${shopInfo.phone}', style: AppTypography.caption),
                              if (isGstEnabled && shopInfo.gstin != null)
                                Text('GSTIN: ${shopInfo.gstin}', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text('Invoice #: ${sale.uiId}', style: AppTypography.monoBold, textAlign: TextAlign.right),
                              Text('Date: ${sale.date.day}/${sale.date.month}/${sale.date.year}', style: AppTypography.caption),
                              Text('Time: ${sale.date.hour}:${sale.date.minute.toString().padLeft(2, '0')}', style: AppTypography.caption),
                              Text('Origin: ${sale.origin}', style: AppTypography.caption, textAlign: TextAlign.right),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const Divider(height: 24),

                    Text('BILL TO (BUYER):', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1)),
                    const SizedBox(height: 4),
                    Text(customer?.name ?? 'Walk-in Customer', style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.bold)),
                    if (customer != null && customer.phone.isNotEmpty)
                      Text('Mobile: ${customer.phone}', style: AppTypography.caption),
                    if (customer != null && customer.email != null && customer.email!.isNotEmpty)
                      Text('Email: ${customer.email}', style: AppTypography.caption),
                    for (final f in customerFields)
                      if (DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale).isNotEmpty)
                        Text(
                          '${f.label}: ${DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale)}',
                          style: AppTypography.caption,
                        ),

                    const SizedBox(height: 16),

                    // Header
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(
                        children: [
                          Expanded(flex: 5, child: Text('ITEM / HSN', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                          ...itemColFields.map(
                            (f) => Expanded(
                              flex: 2,
                              child: Text(
                                f.label.toUpperCase(),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, fontSize: 10),
                              ),
                            ),
                          ),
                          Expanded(flex: 2, child: Text('QTY', textAlign: TextAlign.center, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                          Expanded(flex: 2, child: Text('RATE', textAlign: TextAlign.right, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                          if (isGstEnabled)
                            Expanded(flex: 2, child: Text('TAX', textAlign: TextAlign.right, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                          Expanded(flex: 3, child: Text('TOTAL', textAlign: TextAlign.right, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                        ],
                      ),
                    ),

                    ...sale.items.map((item) {
                      return Container(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                        decoration: const BoxDecoration(
                          border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item.name, style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold)),
                                  Text('HSN: ${item.hsnCode} · ${item.barcode}', style: AppTypography.caption.copyWith(fontSize: 10)),
                                  if (item.variantName != null)
                                    Text(item.variantName!, style: AppTypography.caption.copyWith(fontSize: 9, color: accent)),
                                  if (item.batchName != null)
                                    Text('B: ${item.batchName}', style: AppTypography.caption.copyWith(fontSize: 9, color: AppColors.info)),
                                  for (final f in itemUnderFields)
                                    if ((f.itemSource == 'product'
                                            ? DocumentFieldResolver.resolveItemAttr(item, f.attr, sale: sale)
                                            : DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale))
                                        .isNotEmpty)
                                      Text(
                                        '${f.label}: ${f.itemSource == 'product' ? DocumentFieldResolver.resolveItemAttr(item, f.attr, sale: sale) : DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale)}',
                                        style: AppTypography.caption.copyWith(fontSize: 9),
                                      ),
                                ],
                              ),
                            ),
                            ...itemColFields.map((f) {
                              final colVal = f.itemSource == 'product'
                                  ? DocumentFieldResolver.resolveItemAttr(item, f.attr, sale: sale)
                                  : DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale);
                              return Expanded(
                                flex: 2,
                                child: Text(
                                  colVal.isEmpty ? '-' : colVal,
                                  textAlign: TextAlign.center,
                                  style: AppTypography.caption.copyWith(fontSize: 10),
                                ),
                              );
                            }),
                            Expanded(
                              flex: 2,
                              child: Text(
                                '${item.quantity.toStringAsFixed(item.quantity % 1 == 0 ? 0 : 2)} ${item.unit}',
                                textAlign: TextAlign.center,
                                style: AppTypography.caption,
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text('₹${item.unitPrice.toStringAsFixed(0)}', textAlign: TextAlign.right, style: AppTypography.caption),
                            ),
                            if (isGstEnabled)
                              Expanded(
                                flex: 2,
                                child: Text('${item.gstRate.toStringAsFixed(0)}%', textAlign: TextAlign.right, style: AppTypography.caption),
                              ),
                            Expanded(
                              flex: 3,
                              child: Text('₹${item.finalInclusive.toStringAsFixed(2)}', textAlign: TextAlign.right, style: AppTypography.monoBold.copyWith(fontSize: 12)),
                            ),
                          ],
                        ),
                      );
                    }),

                    const SizedBox(height: 16),

                    if (isGstEnabled && totals.taxGroups.isNotEmpty) ...[
                      Text('GST TAX BREAKDOWN (CGST + SGST):', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 0.8)),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text('Rate', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                                Expanded(child: Text('Taxable', textAlign: TextAlign.right, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                                Expanded(child: Text('CGST', textAlign: TextAlign.right, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                                Expanded(child: Text('SGST', textAlign: TextAlign.right, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                                Expanded(child: Text('Total GST', textAlign: TextAlign.right, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                              ],
                            ),
                            const Divider(height: 10),
                            ...totals.taxGroups.map((tg) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  children: [
                                    Expanded(child: Text('${tg.rate.toStringAsFixed(0)}%', style: AppTypography.caption)),
                                    Expanded(child: Text('₹${tg.taxable.toStringAsFixed(1)}', textAlign: TextAlign.right, style: AppTypography.caption)),
                                    Expanded(child: Text('₹${tg.cgst.toStringAsFixed(1)}', textAlign: TextAlign.right, style: AppTypography.caption)),
                                    Expanded(child: Text('₹${tg.sgst.toStringAsFixed(1)}', textAlign: TextAlign.right, style: AppTypography.caption)),
                                    Expanded(child: Text('₹${tg.gstAmount.toStringAsFixed(1)}', textAlign: TextAlign.right, style: AppTypography.monoMedium.copyWith(fontSize: 10))),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 520;
                        final paymentCol = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (sale.paymentInfos.isNotEmpty) ...[
                              Text(
                                'PAYMENT',
                                style: AppTypography.caption.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                  color: AppColors.textMuted,
                                  fontSize: 9,
                                ),
                              ),
                              const SizedBox(height: 6),
                              for (final entry in sale.paymentInfos.entries)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.check_circle_rounded,
                                        size: 13,
                                        color: AppColors.success,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        entry.key.toUpperCase(),
                                        style: AppTypography.caption,
                                      ),
                                      const SizedBox(width: 12),
                                      Text(
                                        '₹${entry.value.toStringAsFixed(2)}',
                                        style: AppTypography.monoBold.copyWith(
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                            if (inv.amountInWords) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Amount in words: ${DocumentFieldResolver.amountInWordsInr(totals.payable)}',
                                style: AppTypography.caption.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                          ],
                        );

                        final totalsCol = ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: Column(
                            children: [
                              _totalRow('Base Subtotal:', '₹${totals.baseSubtotal.toStringAsFixed(2)}'),
                              if (totals.totalDiscountGiven > 0)
                                _totalRow('Total Discount:', '−₹${totals.totalDiscountGiven.toStringAsFixed(2)}', isDiscount: true),
                              if (isGstEnabled && totals.totalGst > 0) ...[
                                _totalRow('Total Taxable Value:', '₹${totals.totalTaxable.toStringAsFixed(2)}'),
                                _totalRow('Total GST Tax:', '₹${totals.totalGst.toStringAsFixed(2)}'),
                              ],
                              if (sale.deliveryFee > 0)
                                _totalRow('Delivery Fee:', '+₹${sale.deliveryFee.toStringAsFixed(2)}'),
                              if (totals.roundOff != 0)
                                _totalRow('Round Off:', '₹${totals.roundOff.toStringAsFixed(2)}'),
                              const Divider(height: 14),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      'FINAL PAYABLE',
                                      style: AppTypography.monoBold.copyWith(fontSize: 12),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '₹${totals.payable.toStringAsFixed(2)}',
                                    style: AppTypography.monoBold.copyWith(fontSize: 16, color: accent),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );

                        if (isWide) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(child: paymentCol),
                              const SizedBox(width: 24),
                              totalsCol,
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            totalsCol,
                            if (sale.paymentInfos.isNotEmpty || inv.amountInWords) ...[
                              const SizedBox(height: 12),
                              paymentCol,
                            ],
                          ],
                        );
                      },
                    ),

                    for (final f in belowFields)
                      if (DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '${f.label}: ${DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale)}',
                            style: AppTypography.caption,
                          ),
                        ),

                    const Divider(height: 28),

                    if ((inv.showUpiQr && InvoiceTemplateSettingsData.isValidUpi(inv.upiId)) ||
                        (inv.showStoreQr && inv.storeQrUrl.trim().isNotEmpty)) ...[
                      Wrap(
                        spacing: 16,
                        runSpacing: 12,
                        children: [
                          if (inv.showUpiQr && InvoiceTemplateSettingsData.isValidUpi(inv.upiId))
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                InlineQrCodeView(
                                  data: DocumentFieldResolver.buildUpiUri(
                                    upiId: inv.upiId,
                                    payeeName: shopInfo.name,
                                    amount: totals.payable,
                                    note: sale.uiId,
                                  ),
                                  size: 62,
                                ),
                                const SizedBox(width: 8),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(inv.upiCaption, style: AppTypography.captionBold),
                                    Text(inv.upiId, style: AppTypography.caption),
                                  ],
                                ),
                              ],
                            ),
                          if (inv.showStoreQr && inv.storeQrUrl.trim().isNotEmpty)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                InlineQrCodeView(data: inv.storeQrUrl.trim(), size: 62),
                                const SizedBox(width: 8),
                                Text(inv.storeQrCaption, style: AppTypography.captionBold),
                              ],
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                    ],

                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (inv.footerThanks.trim().isNotEmpty) ...[
                                Text(inv.footerThanks, style: AppTypography.captionBold),
                                const SizedBox(height: 4),
                              ],
                              if (inv.footerTermsShow && inv.footerTerms.trim().isNotEmpty) ...[
                                Text('Terms & Conditions:', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold)),
                                Text(inv.footerTerms, style: AppTypography.caption.copyWith(fontSize: 10)),
                              ],
                            ],
                          ),
                        ),
                        if (inv.signatureShow) ...[
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (sigBytes != null)
                                Image.memory(
                                  sigBytes,
                                  width: 110,
                                  height: 40,
                                  fit: BoxFit.contain,
                                )
                              else if (inv.signatureName.trim().isNotEmpty)
                                Text(
                                  inv.signatureName.trim(),
                                  style: AppTypography.h4.copyWith(fontStyle: FontStyle.italic),
                                ),
                              const SizedBox(height: 4),
                              const SizedBox(width: 110, child: Divider(height: 1)),
                              const SizedBox(height: 4),
                              if (inv.signatureDesignation.trim().isNotEmpty)
                                Text(inv.signatureDesignation, style: AppTypography.caption.copyWith(fontSize: 9)),
                              Text(
                                inv.signatureLabel.trim().isEmpty
                                    ? 'Authorized Signatory'
                                    : inv.signatureLabel.trim(),
                                style: AppTypography.caption.copyWith(fontSize: 9, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                    if (inv.showComputerGenerated) ...[
                      const SizedBox(height: 12),
                      Center(
                        child: Text(
                          'This is a computer-generated invoice.',
                          style: AppTypography.caption.copyWith(fontSize: 9, color: AppColors.textMuted),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              AppButton(
                text: 'Done & Start New Bill',
                variant: AppButtonVariant.primary,
                isFullWidth: true,
                onPressed: () => Navigator.pop(context),
              ),
              const SizedBox(height: AppSpacing.xl),
            ],
          ),
        ),
      ),
    );
  }

  Widget _totalRow(String label, String value, {bool isDiscount = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: AppTypography.caption)),
          const SizedBox(width: 8),
          Text(
            value,
            style: AppTypography.monoMedium.copyWith(
              fontSize: 11,
              color: isDiscount ? AppColors.success : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
