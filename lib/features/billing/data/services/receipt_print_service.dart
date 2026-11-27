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

class ShopPrintMetadata {
  final String name;
  final String address;
  final String? gstin;

  const ShopPrintMetadata({
    required this.name,
    required this.address,
    this.gstin,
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

    return ShopPrintMetadata(
      name: resolvedName,
      address: resolvedAddress,
      gstin: (isRegistered && rawGstin.isNotEmpty) ? rawGstin : null,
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

  /// Generates real mobile-compatible PDF bytes for a thermal receipt or A4 invoice.
  Future<Uint8List> buildSalePdfBytes({
    required SaleRecordModel sale,
    required ShopPrintMetadata shopInfo,
    ReceiptTemplateConfig template = const ReceiptTemplateConfig(),
    bool isInvoice = false,
  }) async {
    final doc = pw.Document(title: '${isInvoice ? 'Invoice' : 'Receipt'} ${sale.uiId}');
    final format = _pageFormatForWidth(
      template.paperWidth,
      isInvoice: isInvoice,
      orientation: template.orientation,
    );
    final dateText = DateFormat('dd MMM yyyy - hh:mm a').format(sale.date);
    final totals = sale.calculationInfos;

    doc.addPage(
      pw.Page(
        pageFormat: format,
        margin: pw.EdgeInsets.all(isInvoice ? 24 : 10),
        build: (ctx) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Center(
                child: pw.Text(
                  shopInfo.name,
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: isInvoice ? 16 : 11,
                  ),
                ),
              ),
              if (shopInfo.address.isNotEmpty)
                pw.Center(
                  child: pw.Text(
                    shopInfo.address,
                    style: pw.TextStyle(fontSize: isInvoice ? 9 : 7),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              if (template.showGstin && shopInfo.gstin != null)
                pw.Center(
                  child: pw.Text(
                    'GSTIN: ${shopInfo.gstin}',
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: isInvoice ? 9 : 7,
                    ),
                  ),
                ),
              if (template.headerNote.trim().isNotEmpty) ...[
                pw.SizedBox(height: 3),
                pw.Center(
                  child: pw.Text(
                    template.headerNote.trim(),
                    style: pw.TextStyle(fontSize: isInvoice ? 9 : 7),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              ],
              pw.Divider(thickness: 0.7),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    '${isInvoice ? 'Invoice' : 'Bill'}: ${sale.uiId}',
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: isInvoice ? 10 : 8,
                    ),
                  ),
                  pw.Text(
                    dateText,
                    style: pw.TextStyle(fontSize: isInvoice ? 9 : 7),
                  ),
                ],
              ),
              if (template.showCustomerDetails && sale.customer != null)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 2),
                  child: pw.Text(
                    'Customer: ${sale.customer!.name}${sale.customer!.phone.isNotEmpty ? ' (${sale.customer!.phone})' : ''}',
                    style: pw.TextStyle(fontSize: isInvoice ? 9 : 7),
                  ),
                ),
              pw.Divider(thickness: 0.7),
              pw.Row(
                children: [
                  pw.Expanded(
                    flex: 5,
                    child: pw.Text(
                      'ITEM',
                      style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        fontSize: isInvoice ? 9 : 7,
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
                        fontSize: isInvoice ? 9 : 7,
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
                        fontSize: isInvoice ? 9 : 7,
                      ),
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 4),
              ...sale.items.map(
                (item) => pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 2),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        flex: 5,
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              item.name,
                              style: pw.TextStyle(fontSize: isInvoice ? 9 : 7),
                            ),
                            if (item.variantName != null ||
                                item.batchName != null ||
                                item.serialNumbers.isNotEmpty)
                              pw.Text(
                                [
                                  if (item.variantName != null) item.variantName!,
                                  if (item.batchName != null) 'B:${item.batchName}',
                                  if (item.serialNumbers.isNotEmpty)
                                    'SN:${item.serialNumbers.join(",")}',
                                ].join(' - '),
                                style: pw.TextStyle(fontSize: isInvoice ? 7.5 : 6),
                              ),
                          ],
                        ),
                      ),
                      pw.Expanded(
                        flex: 2,
                        child: pw.Text(
                          '${item.quantity.toStringAsFixed(item.quantity % 1 == 0 ? 0 : 2)} ${item.unit}',
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(fontSize: isInvoice ? 9 : 7),
                        ),
                      ),
                      pw.Expanded(
                        flex: 3,
                        child: pw.Text(
                          'INR ${item.finalInclusive.toStringAsFixed(2)}',
                          textAlign: pw.TextAlign.right,
                          style: pw.TextStyle(fontSize: isInvoice ? 9 : 7),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.Divider(thickness: 0.7),
              _pdfRow('Subtotal', 'INR ${totals.baseSubtotal.toStringAsFixed(2)}', isInvoice),
              if (template.showDiscountLine && totals.totalDiscountGiven > 0)
                _pdfRow(
                  'Discount',
                  '-INR ${totals.totalDiscountGiven.toStringAsFixed(2)}',
                  isInvoice,
                ),
              if (template.showGstBreakup && totals.totalGst > 0) ...[
                _pdfRow('Taxable Value', 'INR ${totals.totalTaxable.toStringAsFixed(2)}', isInvoice),
                _pdfRow('Total GST', 'INR ${totals.totalGst.toStringAsFixed(2)}', isInvoice),
              ],
              if (totals.roundOff != 0)
                _pdfRow('Round Off', 'INR ${totals.roundOff.toStringAsFixed(2)}', isInvoice),
              pw.Divider(thickness: 0.7),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'NET PAYABLE',
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: isInvoice ? 11 : 9,
                    ),
                  ),
                  pw.Text(
                    'INR ${totals.payable.toStringAsFixed(2)}',
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      fontSize: isInvoice ? 11 : 9,
                    ),
                  ),
                ],
              ),
              if (sale.paymentInfos.isNotEmpty) ...[
                pw.SizedBox(height: 4),
                pw.Text(
                  'Payment: ${sale.paymentInfos.entries.map((e) => '${e.key}: INR ${e.value.toStringAsFixed(2)}').join(', ')}',
                  style: pw.TextStyle(fontSize: isInvoice ? 8.5 : 6.5),
                ),
              ],
              if (template.footerNote.trim().isNotEmpty) ...[
                pw.SizedBox(height: 8),
                pw.Center(
                  child: pw.Text(
                    template.footerNote.trim(),
                    style: pw.TextStyle(fontSize: isInvoice ? 8.5 : 6.5),
                    textAlign: pw.TextAlign.center,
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
    cmd([0x1B, 0x45, 0x01]);
    line(shopInfo.name);
    cmd([0x1B, 0x45, 0x00]);
    if (shopInfo.address.isNotEmpty) line(shopInfo.address);
    if (template.showGstin && shopInfo.gstin != null) {
      line('GSTIN: ${shopInfo.gstin}');
    }
    line('-' * cols);

    // Left align metadata
    cmd([0x1B, 0x61, 0x00]);
    line(lr('Bill: ${sale.uiId}', DateFormat('dd/MM/yy HH:mm').format(sale.date)));
    if (template.showCustomerDetails && sale.customer != null) {
      line('Cust: ${sale.customer!.name}');
    }
    line('-' * cols);

    for (final item in sale.items) {
      line(item.name);
      final q = item.quantity.toStringAsFixed(item.quantity % 1 == 0 ? 0 : 2);
      line(lr('  $q ${item.unit} x ${item.unitPrice.toStringAsFixed(2)}', item.finalInclusive.toStringAsFixed(2)));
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
    line('-' * cols);

    cmd([0x1B, 0x61, 0x01]);
    if (template.footerNote.trim().isNotEmpty) {
      line(template.footerNote.trim());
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
    bool isInvoice = false,
  }) async {
    try {
      final bytes = await buildSalePdfBytes(
        sale: sale,
        shopInfo: shopInfo,
        template: template,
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
        isInvoice: isInvoice,
      );
      final format = _pageFormatForWidth(
      template.paperWidth,
      isInvoice: isInvoice,
      orientation: template.orientation,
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
