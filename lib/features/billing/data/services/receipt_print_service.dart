import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../../../core/utils/pricing_calculator.dart';
import '../../../auth/data/models/shop_model.dart';
import '../../../sales/data/models/sale_record_model.dart';
import '../../../settings/data/models/settings_model.dart';
import 'document_field_resolver.dart';

class ShopPrintMetadata {
  final String name;
  final String address;
  final String? gstin;
  final String phone;
  final String logoUrl;

  const ShopPrintMetadata({
    required this.name,
    required this.address,
    this.gstin,
    this.phone = '',
    this.logoUrl = '',
  });

  factory ShopPrintMetadata.resolve({
    ShopModel? shop,
    GstConfigSettings? gstConfig,
  }) {
    final resolvedName = (shop?.name ?? '').trim().isNotEmpty
        ? shop!.name.trim()
        : ((gstConfig?.legalBusinessName ?? '').trim().isNotEmpty
            ? gstConfig!.legalBusinessName.trim()
            : 'Store');

    final addressParts = <String>[
      if ((shop?.addressLine ?? '').trim().isNotEmpty) shop!.addressLine!.trim(),
      if ((shop?.city ?? '').trim().isNotEmpty) shop!.city!.trim(),
      if ((shop?.state ?? '').trim().isNotEmpty) shop!.state!.trim(),
      if ((shop?.zipCode ?? '').trim().isNotEmpty) shop!.zipCode!.trim(),
    ];
    final resolvedAddress = addressParts.isNotEmpty
        ? addressParts.join(', ')
        : (gstConfig?.stateName.trim() ?? '');

    final rawGstin = (shop?.gstin ?? '').trim().isNotEmpty
        ? shop!.gstin!.trim().toUpperCase()
        : (gstConfig?.gstin ?? '').trim().toUpperCase();
    final isRegistered = gstConfig != null
        ? gstConfig.isGstRegistered
        : rawGstin.isNotEmpty;

    final phones = shop?.mobileNumbers ?? const <String>[];
    final phone = phones.isNotEmpty ? phones.first.trim() : '';

    return ShopPrintMetadata(
      name: resolvedName,
      address: resolvedAddress,
      gstin: (isRegistered && rawGstin.isNotEmpty) ? rawGstin : null,
      phone: phone,
      logoUrl: shop?.logoUrl?.trim() ?? '',
    );
  }
}

enum PrintOutcome {
  successEscPos,
  successSystemPrint,
  sharedPdf,
  cancelled,
  unsupportedTransport,
  failed,
}

class PrintExecutionResult {
  final bool success;
  final PrintOutcome outcome;
  final String message;

  const PrintExecutionResult({
    required this.success,
    required this.outcome,
    required this.message,
  });
}

typedef PdfLayoutHandler = Future<bool> Function({
  required Uint8List bytes,
  required String name,
  required PdfPageFormat format,
});

typedef PdfShareHandler = Future<bool> Function({
  required Uint8List bytes,
  required String filename,
});

typedef TcpSocketSender = Future<void> Function({
  required String host,
  required int port,
  required List<int> bytes,
  required Duration timeout,
});

class ReceiptPrintService {
  final PdfLayoutHandler _layoutPdf;
  final PdfShareHandler _sharePdf;
  final TcpSocketSender _sendTcp;

  ReceiptPrintService({
    PdfLayoutHandler? layoutPdf,
    PdfShareHandler? sharePdf,
    TcpSocketSender? sendTcp,
  })  : _layoutPdf = layoutPdf ?? _defaultLayoutPdf,
        _sharePdf = sharePdf ?? _defaultSharePdf,
        _sendTcp = sendTcp ?? _defaultSendTcp;

  static Future<bool> _defaultLayoutPdf({
    required Uint8List bytes,
    required String name,
    required PdfPageFormat format,
  }) {
    return Printing.layoutPdf(
      name: name,
      format: format,
      onLayout: (_) async => bytes,
    );
  }

  static Future<bool> _defaultSharePdf({
    required Uint8List bytes,
    required String filename,
  }) {
    return Printing.sharePdf(bytes: bytes, filename: filename);
  }

  static Future<void> _defaultSendTcp({
    required String host,
    required int port,
    required List<int> bytes,
    required Duration timeout,
  }) async {
    final socket = await Socket.connect(host, port, timeout: timeout);
    try {
      socket.add(bytes);
      await socket.flush();
    } finally {
      await socket.close();
    }
  }

  PdfPageFormat _pageFormatForWidth(
    PaperWidth width, {
    required bool isInvoice,
    String orientation = 'portrait',
  }) {
    final base = () {
      if (isInvoice && width != PaperWidth.a5) return PdfPageFormat.a4;
      switch (width) {
        case PaperWidth.mm58:
          return PdfPageFormat.roll57;
        case PaperWidth.mm80:
          return PdfPageFormat.roll80;
        case PaperWidth.a4:
          return PdfPageFormat.a4;
        case PaperWidth.a5:
          return PdfPageFormat.a5;
      }
    }();
    if ((width == PaperWidth.a4 || width == PaperWidth.a5 || isInvoice) &&
        orientation == 'landscape') {
      return base.landscape;
    }
    return base;
  }

  PdfPageFormat _resolveFormat({
    required PaperWidth width,
    required bool isInvoice,
    String orientation = 'portrait',
    InvoiceTemplateSettingsData? invoiceSettings,
  }) {
    if (isInvoice && invoiceSettings != null) {
      final base = invoiceSettings.paperSize == InvoicePaperSize.a5
          ? PdfPageFormat.a5
          : PdfPageFormat.a4;
      return invoiceSettings.orientation == InvoiceOrientation.landscape
          ? base.landscape
          : base;
    }
    return _pageFormatForWidth(
      width,
      isInvoice: isInvoice,
      orientation: orientation,
    );
  }

  PdfColor _invoiceAccentColor(InvoiceTemplateStyle style) {
    switch (style) {
      case InvoiceTemplateStyle.minimal:
        return PdfColors.black;
      case InvoiceTemplateStyle.modern:
        return PdfColor.fromInt(0xFF1E293B);
      case InvoiceTemplateStyle.forestGreen:
        return PdfColor.fromInt(0xFF166534);
      case InvoiceTemplateStyle.inventq:
        return PdfColor.fromInt(0xFF15803D);
      case InvoiceTemplateStyle.classic:
        return PdfColor.fromInt(0xFF3730A3);
    }
  }

  /// Generates real mobile-compatible PDF bytes for a thermal receipt or A4/A5 invoice.
  Future<Uint8List> buildSalePdfBytes({
    required SaleRecordModel sale,
    required ShopPrintMetadata shopInfo,
    ReceiptTemplateConfig template = const ReceiptTemplateConfig(),
    InvoiceTemplateSettingsData? invoiceSettings,
    GstConfigSettings? gstConfig,
    bool isInvoice = false,
  }) async {
    final doc = pw.Document(title: '${isInvoice ? 'Invoice' : 'Receipt'} ${sale.uiId}');
    final format = _resolveFormat(
      width: template.paperWidth,
      isInvoice: isInvoice,
      orientation: template.orientation,
      invoiceSettings: invoiceSettings,
    );

    if (isInvoice) {
      final inv = invoiceSettings ??
          InvoiceTemplateSettingsData(
            paperSize: template.paperWidth == PaperWidth.a5
                ? InvoicePaperSize.a5
                : InvoicePaperSize.a4,
            orientation: template.orientation == 'landscape'
                ? InvoiceOrientation.landscape
                : InvoiceOrientation.portrait,
            fields: template.customFields,
            showStoreQr: template.showStoreQr,
            storeQrUrl: template.storeUrl,
            storeQrCaption: template.storeCaption,
            showUpiQr: template.showUpiQr,
            upiId: template.upiId,
            upiCaption: template.upiCaption,
            footerThanks: template.footerNote,
            footerTermsShow: template.terms.trim().isNotEmpty,
            footerTerms: template.terms,
            amountInWords: template.showWords,
            showComputerGenerated: template.showComputerGenerated,
          );
      return _buildInvoicePdfBytes(
        doc: doc,
        format: format,
        sale: sale,
        shopInfo: shopInfo,
        inv: inv,
        gstConfig: gstConfig,
      );
    }

    final showGst = (gstConfig?.isGstRegistered ?? (shopInfo.gstin != null)) &&
        template.showGstin;
    final showGstBreakup = (gstConfig?.isGstRegistered ?? true) &&
        (gstConfig?.includeGstOnInvoices ?? true) &&
        template.showGstBreakup;
    final dateText = DateFormat('dd MMM yyyy - hh:mm a').format(sale.date);
    final totals = sale.calculationInfos;
    final visibleFields = template.customFields.where((f) => f.show).toList();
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
    final isCompact = template.templateId == 'compact';
    final baseFont = isCompact ? 6.5 : 7.0;

    doc.addPage(
      pw.Page(
        pageFormat: format,
        margin: const pw.EdgeInsets.all(10),
        build: (ctx) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              if (template.showStoreName)
                pw.Center(
                  child: pw.Text(
                    shopInfo.name.toUpperCase(),
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: isCompact ? 10 : 11.5,
                    ),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              if (template.tagline.trim().isNotEmpty)
                pw.Center(
                  child: pw.Text(
                    template.tagline.trim(),
                    style: pw.TextStyle(fontSize: baseFont),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              if (template.showAddress && shopInfo.address.isNotEmpty)
                pw.Center(
                  child: pw.Text(
                    shopInfo.address,
                    style: pw.TextStyle(fontSize: baseFont),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              if (template.showPhone && shopInfo.phone.isNotEmpty)
                pw.Center(
                  child: pw.Text(
                    'Ph: ${shopInfo.phone}',
                    style: pw.TextStyle(fontSize: baseFont),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              if (showGst && shopInfo.gstin != null)
                pw.Center(
                  child: pw.Text(
                    'GSTIN: ${shopInfo.gstin}',
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: baseFont,
                    ),
                  ),
                ),
              if (template.fssaiNo.trim().isNotEmpty)
                pw.Center(
                  child: pw.Text(
                    'FSSAI: ${template.fssaiNo.trim()}',
                    style: pw.TextStyle(fontSize: baseFont),
                  ),
                ),
              if (template.headerNote.trim().isNotEmpty) ...[
                pw.SizedBox(height: 2),
                pw.Center(
                  child: pw.Text(
                    template.headerNote.trim(),
                    style: pw.TextStyle(fontSize: baseFont),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              ],
              pw.Divider(thickness: 0.7),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Bill: ${sale.uiId}',
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: baseFont + 1,
                    ),
                  ),
                  pw.Text(dateText, style: pw.TextStyle(fontSize: baseFont)),
                ],
              ),
              if (template.showCashier && template.cashierName.trim().isNotEmpty)
                pw.Text(
                  'Cashier: ${template.cashierName.trim()}',
                  style: pw.TextStyle(fontSize: baseFont),
                ),
              if (template.showTokenNo)
                pw.Text(
                  'Token: ${template.tokenPrefix}${sale.uiId.split('-').last}',
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: baseFont,
                  ),
                ),
              if (template.showCustomerDetails && sale.customer != null)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 2),
                  child: pw.Text(
                    'Customer: ${sale.customer!.name}${sale.customer!.phone.isNotEmpty ? ' (${sale.customer!.phone})' : ''}',
                    style: pw.TextStyle(fontSize: baseFont),
                  ),
                ),
              ...customerFields.map((f) {
                final val = DocumentFieldResolver.resolveCustomFieldValue(
                  f,
                  sale: sale,
                );
                if (val.isEmpty) return pw.SizedBox();
                return pw.Text(
                  '${f.label}: $val',
                  style: pw.TextStyle(fontSize: baseFont),
                );
              }),
              pw.Divider(thickness: 0.7),
              pw.Row(
                children: [
                  pw.Expanded(
                    flex: 5,
                    child: pw.Text(
                      'ITEM',
                      style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        fontSize: baseFont,
                      ),
                    ),
                  ),
                  ...itemColFields.map(
                    (f) => pw.Expanded(
                      flex: 2,
                      child: pw.Text(
                        f.label.toUpperCase(),
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: baseFont - 0.5,
                        ),
                      ),
                    ),
                  ),
                  pw.Expanded(
                    flex: 2,
                    child: pw.Text(
                      'QTY',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        fontSize: baseFont,
                      ),
                    ),
                  ),
                  if (template.showRate)
                    pw.Expanded(
                      flex: 2,
                      child: pw.Text(
                        'RATE',
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: baseFont,
                        ),
                      ),
                    ),
                  pw.Expanded(
                    flex: 3,
                    child: pw.Text(
                      'TOTAL',
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        fontSize: baseFont,
                      ),
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 3),
              ...sale.items.map((item) {
                final underNotes = <String>[
                  if (template.showCode && item.barcode.trim().isNotEmpty)
                    item.barcode.trim(),
                  if (item.variantName != null) item.variantName!,
                  if (item.batchName != null) 'B:${item.batchName}',
                  if (item.serialNumbers.isNotEmpty)
                    'SN:${item.serialNumbers.join(",")}',
                  for (final f in itemUnderFields)
                    if ((f.itemSource == 'product'
                            ? DocumentFieldResolver.resolveItemAttr(item, f.attr, sale: sale)
                            : DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale))
                        .isNotEmpty)
                      '${f.label}: ${f.itemSource == 'product' ? DocumentFieldResolver.resolveItemAttr(item, f.attr, sale: sale) : DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale)}',
                ];
                return pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 2),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        flex: 5,
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(item.name, style: pw.TextStyle(fontSize: baseFont)),
                            if (underNotes.isNotEmpty)
                              pw.Text(
                                underNotes.join(' - '),
                                style: pw.TextStyle(fontSize: baseFont - 1),
                              ),
                          ],
                        ),
                      ),
                      ...itemColFields.map((f) {
                        final colVal = f.itemSource == 'product'
                            ? DocumentFieldResolver.resolveItemAttr(
                                item,
                                f.attr,
                                sale: sale,
                              )
                            : DocumentFieldResolver.resolveCustomFieldValue(
                                f,
                                sale: sale,
                              );
                        return pw.Expanded(
                          flex: 2,
                          child: pw.Text(
                            colVal.isEmpty ? '-' : colVal,
                            textAlign: pw.TextAlign.center,
                            style: pw.TextStyle(fontSize: baseFont - 0.5),
                          ),
                        );
                      }),
                      pw.Expanded(
                        flex: 2,
                        child: pw.Text(
                          '${item.quantity.toStringAsFixed(item.quantity % 1 == 0 ? 0 : 2)}${template.showUnit ? ' ${item.unit}' : ''}',
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(fontSize: baseFont),
                        ),
                      ),
                      if (template.showRate)
                        pw.Expanded(
                          flex: 2,
                          child: pw.Text(
                            item.unitPrice.toStringAsFixed(0),
                            textAlign: pw.TextAlign.right,
                            style: pw.TextStyle(fontSize: baseFont),
                          ),
                        ),
                      pw.Expanded(
                        flex: 3,
                        child: pw.Text(
                          'INR ${item.finalInclusive.toStringAsFixed(2)}',
                          textAlign: pw.TextAlign.right,
                          style: pw.TextStyle(fontSize: baseFont),
                        ),
                      ),
                    ],
                  ),
                );
              }),
              pw.Divider(thickness: 0.7),
              _pdfRow('Subtotal', 'INR ${totals.baseSubtotal.toStringAsFixed(2)}', false),
              if (template.showDiscountLine && totals.totalDiscountGiven > 0)
                _pdfRow(
                  'Discount',
                  '-INR ${totals.totalDiscountGiven.toStringAsFixed(2)}',
                  false,
                ),
              if (showGstBreakup && totals.totalGst > 0) ...[
                _pdfRow('Taxable Value', 'INR ${totals.totalTaxable.toStringAsFixed(2)}', false),
                _pdfRow('CGST', 'INR ${(totals.totalGst / 2).toStringAsFixed(2)}', false),
                _pdfRow('SGST', 'INR ${(totals.totalGst / 2).toStringAsFixed(2)}', false),
              ],
              if (totals.roundOff != 0)
                _pdfRow('Round Off', 'INR ${totals.roundOff.toStringAsFixed(2)}', false),
              pw.Divider(thickness: 0.7),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'NET PAYABLE',
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: baseFont + 2,
                    ),
                  ),
                  pw.Text(
                    'INR ${totals.payable.toStringAsFixed(2)}',
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: baseFont + 2,
                    ),
                  ),
                ],
              ),
              if (template.showWords) ...[
                pw.SizedBox(height: 3),
                pw.Text(
                  DocumentFieldResolver.amountInWordsInr(totals.payable),
                  style: pw.TextStyle(fontSize: baseFont - 0.5),
                ),
              ],
              if (sale.paymentInfos.isNotEmpty) ...[
                pw.SizedBox(height: 4),
                pw.Text(
                  'Payment: ${sale.paymentInfos.entries.map((e) => '${e.key}: INR ${e.value.toStringAsFixed(2)}').join(', ')}',
                  style: pw.TextStyle(fontSize: baseFont - 0.5),
                ),
              ],
              ...belowFields.map((f) {
                final val = DocumentFieldResolver.resolveCustomFieldValue(
                  f,
                  sale: sale,
                );
                if (val.isEmpty) return pw.SizedBox();
                return pw.Text(
                  '${f.label}: $val',
                  style: pw.TextStyle(fontSize: baseFont - 0.5),
                );
              }),
              if ((template.showUpiQr &&
                      InvoiceTemplateSettingsData.isValidUpi(template.upiId)) ||
                  (template.showStoreQr && template.storeUrl.trim().isNotEmpty)) ...[
                pw.SizedBox(height: 8),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
                  children: [
                    if (template.showUpiQr &&
                        InvoiceTemplateSettingsData.isValidUpi(template.upiId))
                      pw.Column(
                        children: [
                          pw.BarcodeWidget(
                            barcode: pw.Barcode.qrCode(),
                            data: DocumentFieldResolver.buildUpiUri(
                              upiId: template.upiId,
                              payeeName: shopInfo.name,
                              amount: totals.payable,
                              note: sale.uiId,
                            ),
                            width: 48,
                            height: 48,
                          ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            template.upiCaption.trim().isEmpty
                                ? 'UPI Pay'
                                : template.upiCaption.trim(),
                            style: pw.TextStyle(fontSize: baseFont - 1),
                          ),
                        ],
                      ),
                    if (template.showStoreQr &&
                        template.storeUrl.trim().isNotEmpty)
                      pw.Column(
                        children: [
                          pw.BarcodeWidget(
                            barcode: pw.Barcode.qrCode(),
                            data: template.storeUrl.trim(),
                            width: 48,
                            height: 48,
                          ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            template.storeCaption.trim().isEmpty
                                ? 'Digital Store'
                                : template.storeCaption.trim(),
                            style: pw.TextStyle(fontSize: baseFont - 1),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
              if (template.footerNote.trim().isNotEmpty) ...[
                pw.SizedBox(height: 6),
                pw.Center(
                  child: pw.Text(
                    template.footerNote.trim(),
                    style: pw.TextStyle(fontSize: baseFont - 0.5),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              ],
              if (template.terms.trim().isNotEmpty) ...[
                pw.SizedBox(height: 3),
                pw.Text(
                  template.terms.trim(),
                  style: pw.TextStyle(fontSize: baseFont - 1),
                  textAlign: pw.TextAlign.center,
                ),
              ],
              if (template.showComputerGenerated) ...[
                pw.SizedBox(height: 3),
                pw.Center(
                  child: pw.Text(
                    'This is a computer-generated receipt.',
                    style: pw.TextStyle(fontSize: baseFont - 1),
                  ),
                ),
              ],
              if (template.showTearLine) ...[
                pw.SizedBox(height: 6),
                pw.Center(
                  child: pw.Text(
                    '--------------------------------',
                    style: pw.TextStyle(fontSize: baseFont - 1),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  Future<Uint8List> _buildInvoicePdfBytes({
    required pw.Document doc,
    required PdfPageFormat format,
    required SaleRecordModel sale,
    required ShopPrintMetadata shopInfo,
    required InvoiceTemplateSettingsData inv,
    GstConfigSettings? gstConfig,
  }) async {
    final accent = _invoiceAccentColor(inv.template);
    final isGstEnabled = (gstConfig?.isGstRegistered ?? (shopInfo.gstin != null)) &&
        (gstConfig?.includeGstOnInvoices ?? true);
    final dateText = DateFormat('dd MMM yyyy · hh:mm a').format(sale.date);
    final totals = sale.calculationInfos;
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

    doc.addPage(
      pw.MultiPage(
        pageFormat: format,
        margin: pw.EdgeInsets.all(inv.paperSize == InvoicePaperSize.a5 ? 18 : 24),
        build: (_) => [
          pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 10),
            decoration: pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: accent, width: 1.5)),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        isGstEnabled ? 'TAX INVOICE' : 'INVOICE',
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 16,
                          color: accent,
                        ),
                      ),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        shopInfo.name,
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      if (shopInfo.address.isNotEmpty)
                        pw.Text(shopInfo.address, style: const pw.TextStyle(fontSize: 9)),
                      if (shopInfo.phone.isNotEmpty)
                        pw.Text('Phone: ${shopInfo.phone}', style: const pw.TextStyle(fontSize: 9)),
                      if (isGstEnabled && shopInfo.gstin != null)
                        pw.Text(
                          'GSTIN: ${shopInfo.gstin}',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 9,
                          ),
                        ),
                    ],
                  ),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'Invoice #: ${sale.uiId}',
                      style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 10,
                      ),
                    ),
                    pw.Text(dateText, style: const pw.TextStyle(fontSize: 9)),
                    pw.Text('Origin: ${sale.origin}', style: const pw.TextStyle(fontSize: 8)),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'BILL TO',
                      style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 8.5,
                        color: accent,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      sale.customer?.name ?? 'Walk-in Customer',
                      style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 10,
                      ),
                    ),
                    if (sale.customer != null && sale.customer!.phone.isNotEmpty)
                      pw.Text(
                        'Mobile: ${sale.customer!.phone}',
                        style: const pw.TextStyle(fontSize: 8.5),
                      ),
                    if (sale.customer?.uiId != null &&
                        sale.customer!.uiId.trim().isNotEmpty)
                      pw.Text(
                        'Customer ID: ${sale.customer!.uiId}',
                        style: const pw.TextStyle(fontSize: 8.5),
                      ),
                  ],
                ),
              ),
              if (customerFields.isNotEmpty)
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: customerFields.map((f) {
                      final val = DocumentFieldResolver.resolveCustomFieldValue(
                        f,
                        sale: sale,
                      );
                      if (val.isEmpty) return pw.SizedBox();
                      return pw.Text(
                        '${f.label}: $val',
                        style: const pw.TextStyle(fontSize: 8.5),
                      );
                    }).toList(),
                  ),
                ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Container(
            color: PdfColors.grey200,
            padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 6),
            child: pw.Row(
              children: [
                pw.Expanded(
                  flex: 5,
                  child: pw.Text(
                    'ITEM',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5),
                  ),
                ),
                ...itemColFields.map(
                  (f) => pw.Expanded(
                    flex: 2,
                    child: pw.Text(
                      f.label.toUpperCase(),
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8),
                    ),
                  ),
                ),
                pw.Expanded(
                  flex: 2,
                  child: pw.Text(
                    'QTY',
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5),
                  ),
                ),
                pw.Expanded(
                  flex: 2,
                  child: pw.Text(
                    'RATE',
                    textAlign: pw.TextAlign.right,
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5),
                  ),
                ),
                if (isGstEnabled)
                  pw.Expanded(
                    flex: 2,
                    child: pw.Text(
                      'TAX',
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5),
                    ),
                  ),
                pw.Expanded(
                  flex: 3,
                  child: pw.Text(
                    'TOTAL',
                    textAlign: pw.TextAlign.right,
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5),
                  ),
                ),
              ],
            ),
          ),
          ...sale.items.map((item) {
            final underNotes = <String>[
              if (item.hsnCode.trim().isNotEmpty) 'HSN: ${item.hsnCode}',
              if (item.variantName != null) item.variantName!,
              if (item.batchName != null) 'B:${item.batchName}',
              for (final f in itemUnderFields)
                if ((f.itemSource == 'product'
                        ? DocumentFieldResolver.resolveItemAttr(item, f.attr, sale: sale)
                        : DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale))
                    .isNotEmpty)
                  '${f.label}: ${f.itemSource == 'product' ? DocumentFieldResolver.resolveItemAttr(item, f.attr, sale: sale) : DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale)}',
            ];
            return pw.Container(
              padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 6),
              decoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300)),
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    flex: 5,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(item.name, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9)),
                        if (underNotes.isNotEmpty)
                          pw.Text(underNotes.join(' · '), style: const pw.TextStyle(fontSize: 7.5)),
                      ],
                    ),
                  ),
                  ...itemColFields.map((f) {
                    final v = f.itemSource == 'product'
                        ? DocumentFieldResolver.resolveItemAttr(item, f.attr, sale: sale)
                        : DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale);
                    return pw.Expanded(
                      flex: 2,
                      child: pw.Text(
                        v.isEmpty ? '-' : v,
                        textAlign: pw.TextAlign.center,
                        style: const pw.TextStyle(fontSize: 8),
                      ),
                    );
                  }),
                  pw.Expanded(
                    flex: 2,
                    child: pw.Text(
                      '${item.quantity.toStringAsFixed(item.quantity % 1 == 0 ? 0 : 2)} ${item.unit}',
                      textAlign: pw.TextAlign.center,
                      style: const pw.TextStyle(fontSize: 8.5),
                    ),
                  ),
                  pw.Expanded(
                    flex: 2,
                    child: pw.Text(
                      'INR ${item.unitPrice.toStringAsFixed(2)}',
                      textAlign: pw.TextAlign.right,
                      style: const pw.TextStyle(fontSize: 8.5),
                    ),
                  ),
                  if (isGstEnabled)
                    pw.Expanded(
                      flex: 2,
                      child: pw.Text(
                        '${item.gstRate.toStringAsFixed(0)}%',
                        textAlign: pw.TextAlign.right,
                        style: const pw.TextStyle(fontSize: 8.5),
                      ),
                    ),
                  pw.Expanded(
                    flex: 3,
                    child: pw.Text(
                      'INR ${item.finalInclusive.toStringAsFixed(2)}',
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
                    ),
                  ),
                ],
              ),
            );
          }),
          pw.SizedBox(height: 12),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 6,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    if (isGstEnabled && totals.taxGroups.isNotEmpty) ...[
                      pw.Text(
                        'GST BREAKDOWN (CGST + SGST)',
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontSize: 8.5,
                          color: accent,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      ...totals.taxGroups.map(
                        (tg) => pw.Text(
                          '${tg.rate.toStringAsFixed(0)}% · Taxable: INR ${tg.taxable.toStringAsFixed(2)} | CGST: INR ${tg.cgst.toStringAsFixed(2)} | SGST: INR ${tg.sgst.toStringAsFixed(2)}',
                          style: const pw.TextStyle(fontSize: 8),
                        ),
                      ),
                      pw.SizedBox(height: 6),
                    ],
                    if (inv.amountInWords) ...[
                      pw.Text(
                        'Amount in words:',
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5),
                      ),
                      pw.Text(
                        DocumentFieldResolver.amountInWordsInr(totals.payable),
                        style: const pw.TextStyle(fontSize: 8.5),
                      ),
                      pw.SizedBox(height: 6),
                    ],
                    ...belowFields.map((f) {
                      final val = DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale);
                      if (val.isEmpty) return pw.SizedBox();
                      return pw.Text(
                        '${f.label}: $val',
                        style: const pw.TextStyle(fontSize: 8.5),
                      );
                    }),
                  ],
                ),
              ),
              pw.SizedBox(width: 16),
              pw.Expanded(
                flex: 4,
                child: pw.Column(
                  children: [
                    _pdfRow('Base Subtotal', 'INR ${totals.baseSubtotal.toStringAsFixed(2)}', true),
                    if (totals.totalDiscountGiven > 0)
                      _pdfRow('Discount', '-INR ${totals.totalDiscountGiven.toStringAsFixed(2)}', true),
                    if (isGstEnabled && totals.totalGst > 0) ...[
                      _pdfRow('Taxable Value', 'INR ${totals.totalTaxable.toStringAsFixed(2)}', true),
                      _pdfRow('Total GST', 'INR ${totals.totalGst.toStringAsFixed(2)}', true),
                    ],
                    if (totals.roundOff != 0)
                      _pdfRow('Round Off', 'INR ${totals.roundOff.toStringAsFixed(2)}', true),
                    pw.Divider(thickness: 0.8),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                          'NET PAYABLE',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 10.5,
                            color: accent,
                          ),
                        ),
                        pw.Text(
                          'INR ${totals.payable.toStringAsFixed(2)}',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 11,
                            color: accent,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Divider(thickness: 0.7),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Expanded(
                flex: 6,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    if ((inv.showUpiQr && InvoiceTemplateSettingsData.isValidUpi(inv.upiId)) ||
                        (inv.showStoreQr && inv.storeQrUrl.trim().isNotEmpty)) ...[
                      pw.Row(
                        children: [
                          if (inv.showUpiQr && InvoiceTemplateSettingsData.isValidUpi(inv.upiId))
                            pw.Padding(
                              padding: const pw.EdgeInsets.only(right: 14),
                              child: pw.Column(
                                children: [
                                  pw.BarcodeWidget(
                                    barcode: pw.Barcode.qrCode(),
                                    data: DocumentFieldResolver.buildUpiUri(
                                      upiId: inv.upiId,
                                      payeeName: shopInfo.name,
                                      amount: totals.payable,
                                      note: sale.uiId,
                                    ),
                                    width: 52,
                                    height: 52,
                                  ),
                                  pw.SizedBox(height: 2),
                                  pw.Text(inv.upiCaption, style: const pw.TextStyle(fontSize: 7.5)),
                                ],
                              ),
                            ),
                          if (inv.showStoreQr && inv.storeQrUrl.trim().isNotEmpty)
                            pw.Column(
                              children: [
                                pw.BarcodeWidget(
                                  barcode: pw.Barcode.qrCode(),
                                  data: inv.storeQrUrl.trim(),
                                  width: 52,
                                  height: 52,
                                ),
                                pw.SizedBox(height: 2),
                                pw.Text(inv.storeQrCaption, style: const pw.TextStyle(fontSize: 7.5)),
                              ],
                            ),
                        ],
                      ),
                      pw.SizedBox(height: 8),
                    ],
                    if (inv.footerThanks.trim().isNotEmpty)
                      pw.Text(
                        inv.footerThanks.trim(),
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5),
                      ),
                    if (inv.footerTermsShow && inv.footerTerms.trim().isNotEmpty) ...[
                      pw.SizedBox(height: 3),
                      pw.Text(
                        inv.footerTerms.trim(),
                        style: const pw.TextStyle(fontSize: 8),
                      ),
                    ],
                  ],
                ),
              ),
              if (inv.signatureShow)
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    if (sigBytes != null)
                      pw.Image(
                        pw.MemoryImage(sigBytes),
                        width: 110,
                        height: 38,
                        fit: pw.BoxFit.contain,
                      )
                    else if (inv.signatureName.trim().isNotEmpty)
                      pw.Text(
                        inv.signatureName.trim(),
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          fontStyle: pw.FontStyle.italic,
                          fontSize: 12,
                        ),
                      ),
                    pw.SizedBox(height: 4),
                    pw.Container(width: 110, height: 0.6, color: PdfColors.grey600),
                    pw.SizedBox(height: 3),
                    if (inv.signatureDesignation.trim().isNotEmpty)
                      pw.Text(
                        inv.signatureDesignation.trim(),
                        style: const pw.TextStyle(fontSize: 8),
                      ),
                    pw.Text(
                      inv.signatureLabel.trim().isEmpty
                          ? 'Authorized Signatory'
                          : inv.signatureLabel.trim(),
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5),
                    ),
                  ],
                ),
            ],
          ),
          if (inv.showComputerGenerated) ...[
            pw.SizedBox(height: 10),
            pw.Center(
              child: pw.Text(
                'This is a computer-generated invoice.',
                style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700),
              ),
            ),
          ],
        ],
      ),
    );
    return doc.save();
  }

  pw.Widget _pdfRow(String label, String value, bool isInvoice) {
    final fontSize = isInvoice ? 9.0 : 7.0;
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(label, style: pw.TextStyle(fontSize: fontSize)),
        pw.Text(value, style: pw.TextStyle(fontSize: fontSize)),
      ],
    );
  }

  /// Generates ESC/POS thermal printer binary commands.
  List<int> buildEscPosBytes({
    required SaleRecordModel sale,
    required ShopPrintMetadata shopInfo,
    ReceiptTemplateConfig template = const ReceiptTemplateConfig(),
    PrinterDeviceConfig? printer,
  }) {
    final cols = printer?.paperWidth.charColumns ?? template.paperWidth.charColumns;
    final buf = <int>[];

    void cmd(List<int> bytes) => buf.addAll(bytes);
    void line(String text) {
      buf.addAll(latin1.encode('$text\n'));
    }

    String lr(String left, String right) {
      final avail = cols - right.length - 1;
      final l = left.length > avail && avail > 0 ? left.substring(0, avail) : left;
      final pad = (cols - l.length - right.length).clamp(1, cols);
      return '$l${' ' * pad}$right';
    }

    // ESC @ (Initialize printer)
    cmd([0x1B, 0x40]);
    // Center align + Bold on
    cmd([0x1B, 0x61, 0x01]);
    if (template.showStoreName) {
      cmd([0x1B, 0x45, 0x01]);
      line(shopInfo.name);
      cmd([0x1B, 0x45, 0x00]);
    }
    if (template.tagline.trim().isNotEmpty) line(template.tagline.trim());
    if (template.showAddress && shopInfo.address.isNotEmpty) line(shopInfo.address);
    if (template.showPhone && shopInfo.phone.isNotEmpty) line('Ph: ${shopInfo.phone}');
    if (template.showGstin && shopInfo.gstin != null) {
      line('GSTIN: ${shopInfo.gstin}');
    }
    if (template.fssaiNo.trim().isNotEmpty) line('FSSAI: ${template.fssaiNo.trim()}');
    line('-' * cols);

    // Left align metadata
    cmd([0x1B, 0x61, 0x00]);
    line(lr('Bill: ${sale.uiId}', DateFormat('dd/MM/yy HH:mm').format(sale.date)));
    if (template.showCashier && template.cashierName.trim().isNotEmpty) {
      line('Cashier: ${template.cashierName.trim()}');
    }
    if (template.showTokenNo) {
      line('Token: ${template.tokenPrefix}${sale.uiId.split('-').last}');
    }
    if (template.showCustomerDetails && sale.customer != null) {
      line('Cust: ${sale.customer!.name}');
    }
    for (final f in template.customFields.where((f) => f.show && f.placement == 'customer')) {
      final val = DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale);
      if (val.isNotEmpty) line('${f.label}: $val');
    }
    line('-' * cols);

    for (final item in sale.items) {
      line(item.name);
      final q = item.quantity.toStringAsFixed(item.quantity % 1 == 0 ? 0 : 2);
      final unitLabel = template.showUnit ? ' ${item.unit}' : '';
      final leftPart = template.showRate
          ? '  $q$unitLabel x ${item.unitPrice.toStringAsFixed(2)}'
          : '  Qty: $q$unitLabel';
      line(lr(leftPart, item.finalInclusive.toStringAsFixed(2)));
    }
    line('-' * cols);

    final totals = sale.calculationInfos;
    if (template.showDiscountLine && totals.totalDiscountGiven > 0) {
      line(lr('Discount:', '-${totals.totalDiscountGiven.toStringAsFixed(2)}'));
    }
    if (template.showGstBreakup && totals.totalGst > 0) {
      line(lr('Taxable:', totals.totalTaxable.toStringAsFixed(2)));
      line(lr('GST:', totals.totalGst.toStringAsFixed(2)));
    }
    cmd([0x1B, 0x45, 0x01]);
    line(lr('NET PAYABLE:', 'Rs.${totals.payable.toStringAsFixed(2)}'));
    cmd([0x1B, 0x45, 0x00]);
    if (template.showWords) {
      line(DocumentFieldResolver.amountInWordsInr(totals.payable));
    }
    line('-' * cols);

    cmd([0x1B, 0x61, 0x01]);
    if (template.footerNote.trim().isNotEmpty) {
      line(template.footerNote.trim());
    }
    if (template.terms.trim().isNotEmpty) {
      line(template.terms.trim());
    }
    line('');
    line('');
    line('');

    if (printer?.openCashDrawer == true) {
      cmd([0x1B, 0x70, 0x00, 0x19, 0xFA]);
    }
    if (printer?.autoCut ?? true) {
      cmd([0x1D, 0x56, 0x00]);
    }

    return buf;
  }

  Future<PrintExecutionResult> shareSalePdf({
    required SaleRecordModel sale,
    required ShopPrintMetadata shopInfo,
    ReceiptTemplateConfig template = const ReceiptTemplateConfig(),
    InvoiceTemplateSettingsData? invoiceSettings,
    GstConfigSettings? gstConfig,
    bool isInvoice = false,
  }) async {
    try {
      final bytes = await buildSalePdfBytes(
        sale: sale,
        shopInfo: shopInfo,
        template: template,
        invoiceSettings: invoiceSettings,
        gstConfig: gstConfig,
        isInvoice: isInvoice,
      );
      final shared = await _sharePdf(
        bytes: bytes,
        filename: '${sale.uiId.isEmpty ? 'document' : sale.uiId}.pdf',
      );
      return PrintExecutionResult(
        success: shared,
        outcome: shared ? PrintOutcome.sharedPdf : PrintOutcome.cancelled,
        message: shared
            ? 'PDF ready to share.'
            : 'PDF share sheet was closed without sharing.',
      );
    } catch (e) {
      return PrintExecutionResult(
        success: false,
        outcome: PrintOutcome.failed,
        message: 'Failed to generate PDF: $e',
      );
    }
  }

  Future<PrintExecutionResult> printSale({
    required SaleRecordModel sale,
    required ShopPrintMetadata shopInfo,
    ReceiptTemplateConfig template = const ReceiptTemplateConfig(),
    InvoiceTemplateSettingsData? invoiceSettings,
    GstConfigSettings? gstConfig,
    PrinterDeviceConfig? printer,
    bool isInvoice = false,
  }) async {
    if (!isInvoice && printer != null) {
      if (printer.connectionType == PrinterConnectionType.network) {
        final host = printer.addressOrIp.trim();
        if (host.isEmpty) {
          return const PrintExecutionResult(
            success: false,
            outcome: PrintOutcome.failed,
            message: 'LAN printer IP address is missing.',
          );
        }
        try {
          final escPos = buildEscPosBytes(
            sale: sale,
            shopInfo: shopInfo,
            template: template,
            printer: printer,
          );
          final copies = template.copies < 1 ? 1 : template.copies;
          final allBytes = <int>[for (var i = 0; i < copies; i++) ...escPos];
          await _sendTcp(
            host: host,
            port: printer.port,
            bytes: allBytes,
            timeout: const Duration(seconds: 4),
          );
          return PrintExecutionResult(
            success: true,
            outcome: PrintOutcome.successEscPos,
            message: 'Printed to ${printer.name} ($host:${printer.port}).',
          );
        } catch (e) {
          return PrintExecutionResult(
            success: false,
            outcome: PrintOutcome.failed,
            message: 'Failed to print to LAN printer $host:${printer.port}: $e',
          );
        }
      }

      if (printer.connectionType == PrinterConnectionType.bluetooth ||
          printer.connectionType == PrinterConnectionType.usb) {
        return PrintExecutionResult(
          success: false,
          outcome: PrintOutcome.unsupportedTransport,
          message:
              'Direct ${printer.connectionType.label} ESC/POS printing is not supported in this build. Use System Print / PDF instead.',
        );
      }
    }

    try {
      final bytes = await buildSalePdfBytes(
        sale: sale,
        shopInfo: shopInfo,
        template: template,
        invoiceSettings: invoiceSettings,
        gstConfig: gstConfig,
        isInvoice: isInvoice,
      );
      final format = _resolveFormat(
        width: template.paperWidth,
        isInvoice: isInvoice,
        orientation: template.orientation,
        invoiceSettings: invoiceSettings,
      );
      final ok = await _layoutPdf(
        bytes: bytes,
        name: '${isInvoice ? 'Invoice' : 'Receipt'} ${sale.uiId}',
        format: format,
      );
      return PrintExecutionResult(
        success: ok,
        outcome: ok ? PrintOutcome.successSystemPrint : PrintOutcome.cancelled,
        message: ok ? 'Print job submitted.' : 'Print job was cancelled.',
      );
    } catch (e) {
      return PrintExecutionResult(
        success: false,
        outcome: PrintOutcome.failed,
        message: 'Printing failed: $e',
      );
    }
  }

  static SaleRecordModel buildDiagnosticSampleSale() {
    return SaleRecordModel(
      id: 'test-print',
      uiId: 'TEST-PRINT',
      date: DateTime.now(),
      items: const [
        SaleItemModel(
          id: 'test-1',
          productId: 'test',
          name: 'Printer Connection Test',
          barcode: 'TEST',
          quantity: 1,
          unitPrice: 100.0,
          finalInclusive: 100.0,
          taxableValue: 100.0,
          gstRate: 0.0,
        ),
      ],
      calculationInfos: _emptyTotals,
      paymentInfos: const {'CASH': 100.0},
    );
  }

  Future<PrintExecutionResult> runDiagnosticTestPrint({
    required PrinterDeviceConfig printer,
    required ShopPrintMetadata shopInfo,
    ReceiptTemplateConfig template = const ReceiptTemplateConfig(),
  }) {
    return printSale(
      sale: buildDiagnosticSampleSale(),
      shopInfo: shopInfo,
      template: template,
      printer: printer,
      isInvoice: false,
    );
  }
}

const _emptyTotals = BillTotals(
  baseSubtotal: 100.0,
  subtotal: 100.0,
  productDiscountTotal: 0.0,
  lineDiscountTotal: 0.0,
  billDiscountTotal: 0.0,
  totalDiscountGiven: 0.0,
  totalTaxable: 100.0,
  totalGst: 0.0,
  gross: 100.0,
  roundOff: 0.0,
  payable: 100.0,
  totalMrp: 100.0,
  totalSavings: 0.0,
  totalQty: 1.0,
);

final receiptPrintServiceProvider = Provider<ReceiptPrintService>((ref) {
  return ReceiptPrintService();
});
