import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/utils/device_file_ops.dart';
import '../../../../core/utils/spreadsheet_codec.dart';
import '../../../auth/data/models/shop_model.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/models/sale_record_model.dart';
import '../../data/models/sales_filter_model.dart';
import '../../data/repositories/sales_repository.dart';

/// Builds the 15-column React parity Sales Export dataset and landscape PDF report.
class SalesExportBuilder {
  SalesExportBuilder._();

  static final _dtFmt = DateFormat('dd/MM/yyyy HH:mm');

  static const headers = <String>[
    'Sl No',
    'Date & Time',
    'Order ID',
    'Channel',
    'Customer Name',
    'Customer ID',
    'Customer Mobile',
    'Items Count',
    'Items Summary',
    'Taxable Subtotal (₹)',
    'GST Amount (₹)',
    'Discount (₹)',
    'Total Billed (₹)',
    'Payment Method',
    'Status',
  ];

  static List<List<dynamic>> buildRows(List<SaleRecordModel> sales) {
    final rows = <List<dynamic>>[];
    for (var i = 0; i < sales.length; i++) {
      final s = sales[i];
      final cust = s.customer;
      final custName = cust == null || cust.isWalkIn ? 'Walk-in' : cust.name;
      final custId = cust == null || cust.isWalkIn ? '-' : cust.uiId;
      final custPhone =
          cust == null || cust.phone.trim().isEmpty ? '-' : cust.phone.trim();
      final itemCount = s.items.fold<double>(0, (sum, it) => sum + it.quantity);
      final itemsSummary = s.items
          .map((it) => '${it.name} x${it.quantity.toStringAsFixed(it.quantity == it.quantity.roundToDouble() ? 0 : 2)}')
          .join('; ');
      final payMethods = s.paymentInfos.isEmpty
          ? s.primaryPaymentMode
          : s.paymentInfos.entries
              .map((e) => '${e.key}: ₹${e.value.toStringAsFixed(2)}')
              .join(' | ');

      rows.add(<dynamic>[
        i + 1,
        _dtFmt.format(s.date),
        s.uiId,
        s.origin,
        custName,
        custId,
        custPhone,
        itemCount == itemCount.roundToDouble()
            ? itemCount.toInt()
            : double.parse(itemCount.toStringAsFixed(2)),
        itemsSummary,
        double.parse(s.calculationInfos.totalTaxable.toStringAsFixed(2)),
        double.parse(s.calculationInfos.totalGst.toStringAsFixed(2)),
        double.parse(s.calculationInfos.totalDiscountGiven.toStringAsFixed(2)),
        double.parse(s.calculationInfos.payable.toStringAsFixed(2)),
        payMethods,
        s.status,
      ]);
    }
    return rows;
  }

  static Future<Uint8List> buildLandscapePdf({
    required List<SaleRecordModel> sales,
    ShopModel? shop,
    String scopeLabel = 'Sales Report',
  }) async {
    final doc = pw.Document();
    final rows = buildRows(sales);
    final totalBilled = sales.fold<double>(
      0,
      (sum, s) => sum + s.calculationInfos.payable,
    );
    final totalGst = sales.fold<double>(
      0,
      (sum, s) => sum + s.calculationInfos.totalGst,
    );

    final shopName = (shop?.name.trim().isNotEmpty ?? false)
        ? shop!.name.trim()
        : 'inventQ Store';
    final addressParts = [
      if ((shop?.addressLine ?? '').trim().isNotEmpty) shop!.addressLine!.trim(),
      if ((shop?.city ?? '').trim().isNotEmpty) shop!.city!.trim(),
      if ((shop?.state ?? '').trim().isNotEmpty) shop!.state!.trim(),
    ];

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(20),
        build: (ctx) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    shopName,
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  if (addressParts.isNotEmpty)
                    pw.Text(
                      addressParts.join(', '),
                      style: const pw.TextStyle(fontSize: 9),
                    ),
                  if ((shop?.gstin ?? '').trim().isNotEmpty)
                    pw.Text(
                      'GSTIN: ${shop!.gstin!.trim()}',
                      style: const pw.TextStyle(fontSize: 9),
                    ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'Sales Register ($scopeLabel)',
                    style: pw.TextStyle(
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    'Generated: ${_dtFmt.format(DateTime.now())}',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                  pw.Text(
                    'Orders: ${sales.length} | Taxable+GST Total: INR ${totalBilled.toStringAsFixed(2)} (GST: INR ${totalGst.toStringAsFixed(2)})',
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontSize: 7,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.teal800),
            cellStyle: const pw.TextStyle(fontSize: 6.5),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            headers: headers,
            data: rows
                .map(
                  (r) => r.map((v) => v.toString()).toList(),
                )
                .toList(),
          ),
        ],
      ),
    );

    return doc.save();
  }
}

class SalesExportSheet extends ConsumerStatefulWidget {
  final SalesFilterModel activeFilter;
  final List<SaleRecordModel> visibleSales;

  const SalesExportSheet({
    super.key,
    required this.activeFilter,
    required this.visibleSales,
  });

  static Future<void> show(
    BuildContext context, {
    required SalesFilterModel activeFilter,
    required List<SaleRecordModel> visibleSales,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SalesExportSheet(
        activeFilter: activeFilter,
        visibleSales: visibleSales,
      ),
    );
  }

  @override
  ConsumerState<SalesExportSheet> createState() => _SalesExportSheetState();
}

class _SalesExportSheetState extends ConsumerState<SalesExportSheet> {
  String _format = 'xlsx';
  String _scope = 'visible';
  bool _exporting = false;
  String? _errorText;

  Future<void> _export() async {
    setState(() {
      _exporting = true;
      _errorText = null;
    });
    try {
      final sales = _scope == 'all'
          ? await ref
              .read(salesRepositoryProvider)
              .getSales(filters: widget.activeFilter, limit: 1000)
          : widget.visibleSales;
      if (sales.isEmpty) {
        throw StateError('No sales records match the selected export scope.');
      }

      final dateTag = DateTime.now().toIso8601String().split('T').first;
      final fileName = 'sales_export_$dateTag.$_format';

      if (_format == 'pdf') {
        final shop = ref.read(authControllerProvider).currentShop;
        final pdfBytes = await SalesExportBuilder.buildLandscapePdf(
          sales: sales,
          shop: shop,
          scopeLabel: _scope == 'all' ? 'All Matching' : 'Current View',
        );
        if (DeviceFileOps.testShareOverride != null) {
          await DeviceFileOps.shareBytes(
            fileName: fileName,
            bytes: pdfBytes,
            mimeType: 'application/pdf',
            subject: 'inventQ Sales Register',
          );
        } else {
          await Printing.sharePdf(bytes: pdfBytes, filename: fileName);
        }
      } else {
        final rows = SalesExportBuilder.buildRows(sales);
        final bytes = _format == 'csv'
            ? SpreadsheetCodec.encodeCsv(SalesExportBuilder.headers, rows)
            : SpreadsheetCodec.encodeXlsx(
                SalesExportBuilder.headers,
                rows,
                sheetName: 'Sales',
              );
        await DeviceFileOps.shareBytes(
          fileName: fileName,
          bytes: bytes,
          mimeType: _format == 'csv'
              ? 'text/csv'
              : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          subject: 'inventQ Sales Export',
        );
      }

      if (!mounted) return;
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Exported $fileName (${sales.length} orders)'),
          backgroundColor: AppColors.primary,
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _errorText = 'Export failed: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.file_download_outlined, color: AppColors.primary),
              const SizedBox(width: 8),
              Text('Export Sales Register', style: AppTypography.h4),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text('Format', style: AppTypography.label),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Excel (.xlsx)'),
                selected: _format == 'xlsx',
                onSelected: (_) => setState(() => _format = 'xlsx'),
              ),
              ChoiceChip(
                label: const Text('CSV (.csv)'),
                selected: _format == 'csv',
                onSelected: (_) => setState(() => _format = 'csv'),
              ),
              ChoiceChip(
                label: const Text('PDF Landscape'),
                selected: _format == 'pdf',
                onSelected: (_) => setState(() => _format = 'pdf'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text('Scope', style: AppTypography.label),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text('Visible (${widget.visibleSales.length})'),
                selected: _scope == 'visible',
                onSelected: (_) => setState(() => _scope = 'visible'),
              ),
              ChoiceChip(
                label: const Text('All Matching (up to 1000)'),
                selected: _scope == 'all',
                onSelected: (_) => setState(() => _scope = 'all'),
              ),
            ],
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorText!,
              style: AppTypography.bodySmall.copyWith(color: AppColors.error),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _exporting ? null : _export,
              icon: _exporting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.ios_share_rounded),
              label: Text(_exporting ? 'Generating File...' : 'Export & Share'),
            ),
          ),
        ],
      ),
    );
  }
}
