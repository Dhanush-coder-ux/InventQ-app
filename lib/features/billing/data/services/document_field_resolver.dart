import 'package:mobile_app/core/notifications/toast_service.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../sales/data/models/sale_record_model.dart';
import '../../../settings/data/models/settings_model.dart';

/// Shared helper to resolve custom fields, attributes, UPI URIs, Indian rupee words,
/// signature images, and shared POS/Test prompt + Settings editor UI across
/// Invoice Settings, Bill Settings, Previews, POS Checkout, and PDF generation.
class DocumentFieldResolver {
  DocumentFieldResolver._();

  static String buildUpiUri({
    required String upiId,
    required String payeeName,
    double? amount,
    String? note,
  }) {
    final cleanId = upiId.trim();
    if (cleanId.isEmpty) return '';
    final params = <String, String>{
      'pa': cleanId,
      if (payeeName.trim().isNotEmpty) 'pn': payeeName.trim(),
      if (amount != null && amount > 0) 'am': amount.toStringAsFixed(2),
      'cu': 'INR',
      if (note != null && note.trim().isNotEmpty) 'tn': note.trim(),
    };
    return Uri(scheme: 'upi', host: 'pay', queryParameters: params).toString();
  }

  static String resolveItemAttr(
    SaleItemModel item,
    String attr, {
    SaleRecordModel? sale,
  }) {
    switch (attr.trim().toLowerCase()) {
      case 'batch':
        return item.batchName?.trim() ?? '';
      case 'expiry':
        return item.expiryDate != null
            ? DateFormat('dd MMM yyyy').format(item.expiryDate!)
            : '';
      case 'hsn':
        return item.hsnCode.trim();
      case 'mrp':
        return (item.mrp != null && item.mrp! > 0)
            ? item.mrp!.toStringAsFixed(2)
            : '';
      case 'mfr':
      case 'pack':
      case 'size':
        final rawAttrs = sale?.additionalInfos['item_attrs'];
        if (rawAttrs is Map) {
          final perItem = rawAttrs[item.productId] ?? rawAttrs[item.id];
          if (perItem is Map) {
            return (perItem[attr] ?? '').toString().trim();
          }
        }
        return '';
      default:
        return '';
    }
  }

  static Map<String, String> extractSaleCustomValues(SaleRecordModel? sale) {
    if (sale == null) return const {};
    final raw = sale.additionalInfos['custom_field_values'];
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
    }
    return const {};
  }

  static String resolveCustomFieldValue(
    DocumentCustomField field, {
    SaleRecordModel? sale,
    Map<String, String>? overrides,
  }) {
    final targetId = field.id.trim();
    final targetLabel = field.label.trim();
    final targetLabelLower = targetLabel.toLowerCase();

    String? lookup(Map<String, String> source) {
      if (targetId.isNotEmpty && (source[targetId] ?? '').trim().isNotEmpty) {
        return source[targetId]!.trim();
      }
      if (targetLabel.isNotEmpty &&
          (source[targetLabel] ?? '').trim().isNotEmpty) {
        return source[targetLabel]!.trim();
      }
      if (targetLabelLower.isNotEmpty) {
        for (final entry in source.entries) {
          if (entry.key.trim().toLowerCase() == targetLabelLower &&
              entry.value.trim().isNotEmpty) {
            return entry.value.trim();
          }
        }
      }
      return null;
    }

    if (overrides != null) {
      final hit = lookup(overrides);
      if (hit != null) return hit;
    }
    final saleValues = extractSaleCustomValues(sale);
    final saleHit = lookup(saleValues);
    if (saleHit != null) return saleHit;
    if (field.mode == 'fixed' || field.value.trim().isNotEmpty) {
      return field.value.trim();
    }
    return '';
  }

  static List<DocumentCustomField> askableFields(
    List<DocumentCustomField> fields,
  ) {
    return fields.where((f) {
      if (!f.show) return false;
      if (f.placement == 'item') {
        return f.itemSource == 'ask';
      }
      return f.mode == 'ask';
    }).toList(growable: false);
  }

  static Uint8List? decodeBase64DataUrl(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return null;
    try {
      final commaIdx = s.indexOf(',');
      final b64 = commaIdx != -1 ? s.substring(commaIdx + 1) : s;
      return base64Decode(b64.replaceAll(RegExp(r'\s+'), ''));
    } catch (_) {
      return null;
    }
  }

  static String amountInWordsInr(double amount) {
    final absAmt = amount < 0 ? 0.0 : amount;
    final rupees = absAmt.floor();
    final paise = ((absAmt - rupees) * 100).round();

    const ones = [
      '',
      'One',
      'Two',
      'Three',
      'Four',
      'Five',
      'Six',
      'Seven',
      'Eight',
      'Nine',
      'Ten',
      'Eleven',
      'Twelve',
      'Thirteen',
      'Fourteen',
      'Fifteen',
      'Sixteen',
      'Seventeen',
      'Eighteen',
      'Nineteen',
    ];
    const tens = [
      '',
      '',
      'Twenty',
      'Thirty',
      'Forty',
      'Fifty',
      'Sixty',
      'Seventy',
      'Eighty',
      'Ninety',
    ];

    String twoDigits(int n) {
      if (n == 0) return '';
      if (n < 20) return ones[n];
      final t = tens[n ~/ 10];
      final o = ones[n % 10];
      return o.isEmpty ? t : '$t $o';
    }

    String convertInt(int n) {
      if (n == 0) return 'Zero';
      final parts = <String>[];
      final crore = n ~/ 10000000;
      n %= 10000000;
      final lakh = n ~/ 100000;
      n %= 100000;
      final thousand = n ~/ 1000;
      n %= 1000;
      final hundred = n ~/ 100;
      final rem = n % 100;
      if (crore > 0) parts.add('${convertInt(crore)} Crore');
      if (lakh > 0) parts.add('${twoDigits(lakh)} Lakh');
      if (thousand > 0) parts.add('${twoDigits(thousand)} Thousand');
      if (hundred > 0) parts.add('${ones[hundred]} Hundred');
      if (rem > 0) parts.add(twoDigits(rem));
      return parts.join(' ').trim();
    }

    final rupeeWords = '${convertInt(rupees)} Rupees';
    if (paise > 0) {
      return '$rupeeWords and ${twoDigits(paise)} Paise Only';
    }
    return '$rupeeWords Only';
  }
}

/// Prompts the cashier / user for runtime 'ask' custom fields configured in
/// Invoice Settings or Bill Settings before printing or completing checkout.
Future<Map<String, String>?> promptDocumentCustomFields(
  BuildContext context, {
  required List<DocumentCustomField> fields,
  String title = 'Enter Document Details',
}) {
  final askFields = DocumentFieldResolver.askableFields(fields);
  if (askFields.isEmpty) {
    return Future.value(const <String, String>{});
  }

  return AppBottomSheet.show<Map<String, String>>(
    context: context,
    title: title,
    child: _DocumentCustomFieldsPromptSheet(askFields: askFields),
  );
}

/// Self-contained stateful sheet owning its own FormState GlobalKey and
/// TextEditingControllers to prevent duplicate GlobalKey errors and premature
/// controller disposal during keyboard/route exit animations.
class _DocumentCustomFieldsPromptSheet extends StatefulWidget {
  final List<DocumentCustomField> askFields;

  const _DocumentCustomFieldsPromptSheet({required this.askFields});

  @override
  State<_DocumentCustomFieldsPromptSheet> createState() =>
      _DocumentCustomFieldsPromptSheetState();
}

class _DocumentCustomFieldsPromptSheetState
    extends State<_DocumentCustomFieldsPromptSheet> {
  final _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _controllers;

  @override
  void initState() {
    super.initState();
    _controllers = <String, TextEditingController>{
      for (var i = 0; i < widget.askFields.length; i++)
        _keyFor(widget.askFields[i], i): TextEditingController(
          text: widget.askFields[i].value,
        ),
    };
  }

  String _keyFor(DocumentCustomField f, int index) =>
      f.id.trim().isNotEmpty ? f.id.trim() : '__idx_$index';

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Fill in the configured fields to display on the generated document.',
              style: AppTypography.caption,
            ),
            const SizedBox(height: AppSpacing.md),
            for (var i = 0; i < widget.askFields.length; i++) ...[
              () {
                final f = widget.askFields[i];
                final label = f.required ? '${f.label} *' : f.label;
                final ctrl = _controllers[_keyFor(f, i)]!;
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: f.type == 'date'
                      ? InkWell(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate:
                                  DateTime.tryParse(ctrl.text) ??
                                  DateTime.now(),
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100),
                            );
                            if (picked != null) {
                              ctrl.text =
                                  DateFormat('yyyy-MM-dd').format(picked);
                            }
                          },
                          child: AbsorbPointer(
                            child: AppTextField(
                              label: label,
                              hint: 'YYYY-MM-DD',
                              controller: ctrl,
                              validator: f.required
                                  ? (v) => (v == null || v.trim().isEmpty)
                                      ? '${f.label} is required'
                                      : null
                                  : null,
                            ),
                          ),
                        )
                      : AppTextField(
                          label: label,
                          controller: ctrl,
                          keyboardType: f.type == 'number'
                              ? const TextInputType.numberWithOptions(
                                  decimal: true,
                                )
                              : (f.type == 'phone'
                                  ? TextInputType.phone
                                  : TextInputType.text),
                          validator: f.required
                              ? (v) => (v == null || v.trim().isEmpty)
                                  ? '${f.label} is required'
                                  : null
                              : null,
                        ),
                );
              }(),
            ],
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              text: 'Continue',
              isFullWidth: true,
              onPressed: () {
                if (!(_formKey.currentState?.validate() ?? false)) return;
                final result = <String, String>{};
                for (var i = 0; i < widget.askFields.length; i++) {
                  final f = widget.askFields[i];
                  final val = _controllers[_keyFor(f, i)]!.text.trim();
                  if (f.id.trim().isNotEmpty) result[f.id.trim()] = val;
                  if (f.label.trim().isNotEmpty) {
                    result[f.label.trim()] = val;
                  }
                }
                Navigator.of(context).pop(result);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Real scannable QR code renderer powered by package:pdf/barcode without extra dependencies.
class InlineQrCodeView extends StatelessWidget {
  final String data;
  final double size;

  const InlineQrCodeView({
    super.key,
    required this.data,
    this.size = 64,
  });

  @override
  Widget build(BuildContext context) {
    if (data.trim().isEmpty) {
      return Icon(Icons.qr_code_2_rounded, size: size, color: AppColors.textMuted);
    }
    return CustomPaint(
      size: Size.square(size),
      painter: _QrPainter(data.trim()),
    );
  }
}

class _QrPainter extends CustomPainter {
  final String data;

  _QrPainter(this.data);

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = Colors.white;
    canvas.drawRect(Offset.zero & size, bg);
    try {
      final barcode = pw.Barcode.qrCode();
      final elements = barcode.make(data, width: size.width, height: size.height);
      final fg = Paint()..color = Colors.black;
      for (final el in elements) {
        if (el is pw.BarcodeBar && el.black) {
          canvas.drawRect(
            Rect.fromLTWH(el.left, el.top, el.width, el.height),
            fg,
          );
        }
      }
    } catch (_) {}
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) => oldDelegate.data != data;
}

/// Shared Document Custom Fields editor used identically by Invoice Settings & Bill Settings.
class DocumentCustomFieldsEditor extends StatelessWidget {
  final String title;
  final List<DocumentCustomField> fields;
  final ValueChanged<List<DocumentCustomField>> onChanged;
  final VoidCallback? onAdd;

  const DocumentCustomFieldsEditor({
    super.key,
    required this.title,
    required this.fields,
    required this.onChanged,
    this.onAdd,
  });

  static const _attrOptions = <String, String>{
    'batch': 'Batch No.',
    'expiry': 'Expiry Date',
    'hsn': 'HSN Code',
    'mrp': 'MRP',
    'mfr': 'Manufacturer',
    'pack': 'Pack / Packaging',
    'size': 'Size / Variant',
  };

  @override
  Widget build(BuildContext context) {
    final columnCount = fields
        .where((f) => f.placement == 'item' && f.itemShow == 'column' && f.show)
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: AppTypography.h4)),
            TextButton.icon(
              onPressed: fields.length >= InvoiceTemplateSettingsData.maxFields
                  ? null
                  : () {
                      if (onAdd != null) {
                        onAdd!();
                        return;
                      }
                      final next = DocumentCustomField(
                        id: 'df_${DateTime.now().millisecondsSinceEpoch}',
                        label: 'Reference',
                      );
                      onChanged([...fields, next]);
                    },
              icon: const Icon(Icons.add, size: 17),
              label: const Text('Add Field'),
            ),
          ],
        ),
        if (fields.isEmpty)
          Text(
            'No custom document fields configured (up to 10 supported).',
            style: AppTypography.caption,
          )
        else
          ...List.generate(fields.length, (i) {
            final f = fields[i];
            final isItem = f.placement == 'item';
            final isFixed = !isItem && f.mode == 'fixed';
            return Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: f.show ? Colors.white : AppColors.background,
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
                            key: ValueKey('dcf_lbl_${f.id}'),
                            initialValue: f.label,
                            decoration: const InputDecoration(
                              labelText: 'Field Label *',
                              isDense: true,
                            ),
                            onChanged: (v) {
                              final list = [...fields];
                              list[i] = f.copyWith(label: v);
                              onChanged(list);
                            },
                          ),
                        ),
                        if (i > 0)
                          IconButton(
                            tooltip: 'Move Up',
                            icon: const Icon(Icons.arrow_upward, size: 17),
                            onPressed: () {
                              final list = [...fields];
                              final moved = list.removeAt(i);
                              list.insert(i - 1, moved);
                              onChanged(list);
                            },
                          ),
                        if (i < fields.length - 1)
                          IconButton(
                            tooltip: 'Move Down',
                            icon: const Icon(Icons.arrow_downward, size: 17),
                            onPressed: () {
                              final list = [...fields];
                              final moved = list.removeAt(i);
                              list.insert(i + 1, moved);
                              onChanged(list);
                            },
                          ),
                        IconButton(
                          tooltip: 'Remove Field',
                          icon: const Icon(
                            Icons.delete_outline,
                            color: AppColors.error,
                            size: 18,
                          ),
                          onPressed: () {
                            final list = [...fields]..removeAt(i);
                            onChanged(list);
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
                            decoration: const InputDecoration(labelText: 'Placement'),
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
                              final list = [...fields];
                              list[i] = f.copyWith(
                                placement: v,
                                mode: v == 'item'
                                    ? (f.itemSource == 'ask' ? 'ask' : 'fixed')
                                    : f.mode,
                              );
                              onChanged(list);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: f.type,
                            isDense: true,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Input Type'),
                            items: const [
                              DropdownMenuItem(value: 'text', child: Text('Text')),
                              DropdownMenuItem(value: 'number', child: Text('Number')),
                              DropdownMenuItem(value: 'date', child: Text('Date')),
                              DropdownMenuItem(value: 'phone', child: Text('Phone')),
                            ],
                            onChanged: (v) {
                              if (v == null) return;
                              final list = [...fields];
                              list[i] = f.copyWith(type: v);
                              onChanged(list);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (!isItem)
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: f.mode,
                              isDense: true,
                              isExpanded: true,
                              decoration: const InputDecoration(labelText: 'Value Source'),
                              items: const [
                                DropdownMenuItem(
                                  value: 'fixed',
                                  child: Text('Fixed Text', overflow: TextOverflow.ellipsis),
                                ),
                                DropdownMenuItem(
                                  value: 'ask',
                                  child: Text('Ask at Billing', overflow: TextOverflow.ellipsis),
                                ),
                              ],
                              onChanged: (v) {
                                if (v == null) return;
                                final list = [...fields];
                                list[i] = f.copyWith(mode: v);
                                onChanged(list);
                              },
                            ),
                          ),
                          if (isFixed) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextFormField(
                                key: ValueKey('dcf_val_${f.id}'),
                                initialValue: f.value,
                                decoration: const InputDecoration(
                                  labelText: 'Default Value',
                                  isDense: true,
                                ),
                                onChanged: (v) {
                                  final list = [...fields];
                                  list[i] = f.copyWith(value: v);
                                  onChanged(list);
                                },
                              ),
                            ),
                          ],
                        ],
                      )
                    else ...[
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: f.itemSource,
                              isDense: true,
                              isExpanded: true,
                              decoration: const InputDecoration(labelText: 'Item Source'),
                              items: const [
                                DropdownMenuItem(
                                  value: 'product',
                                  child: Text('From Product', overflow: TextOverflow.ellipsis),
                                ),
                                DropdownMenuItem(
                                  value: 'ask',
                                  child: Text('Ask at Billing', overflow: TextOverflow.ellipsis),
                                ),
                              ],
                              onChanged: (v) {
                                if (v == null) return;
                                final list = [...fields];
                                list[i] = f.copyWith(
                                  itemSource: v,
                                  mode: v == 'ask' ? 'ask' : 'fixed',
                                );
                                onChanged(list);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: f.itemShow,
                              isDense: true,
                              isExpanded: true,
                              decoration: const InputDecoration(labelText: 'Display As'),
                              items: [
                                const DropdownMenuItem(
                                  value: 'under',
                                  child: Text('Under Item Name', overflow: TextOverflow.ellipsis),
                                ),
                                DropdownMenuItem(
                                  value: 'column',
                                  enabled: f.itemShow == 'column' ||
                                      columnCount < InvoiceTemplateSettingsData.maxItemColumns,
                                  child: const Text(
                                    'Table Column (max 3)',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                              onChanged: (v) {
                                if (v == null) return;
                                if (v == 'column' &&
                                    f.itemShow != 'column' &&
                                    columnCount >= InvoiceTemplateSettingsData.maxItemColumns) {
                                  ToastService.info('Maximum 3 custom item columns allowed.');
                                  return;
                                }
                                final list = [...fields];
                                list[i] = f.copyWith(itemShow: v);
                                onChanged(list);
                              },
                            ),
                          ),
                        ],
                      ),
                      if (f.itemSource == 'product') ...[
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          initialValue: _attrOptions.containsKey(f.attr) ? f.attr : 'hsn',
                          isDense: true,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Product Attribute'),
                          items: _attrOptions.entries
                              .map(
                                (e) => DropdownMenuItem(
                                  value: e.key,
                                  child: Text(e.value),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v == null) return;
                            final list = [...fields];
                            list[i] = f.copyWith(attr: v);
                            onChanged(list);
                          },
                        ),
                      ],
                    ],
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Switch.adaptive(
                              value: f.show,
                              activeTrackColor: AppColors.primary,
                              onChanged: (v) {
                                final list = [...fields];
                                list[i] = f.copyWith(show: v);
                                onChanged(list);
                              },
                            ),
                            Text('Visible', style: AppTypography.caption),
                          ],
                        ),
                        if (f.mode == 'ask' || (isItem && f.itemSource == 'ask'))
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Switch.adaptive(
                                value: f.required,
                                activeTrackColor: AppColors.primary,
                                onChanged: (v) {
                                  final list = [...fields];
                                  list[i] = f.copyWith(required: v);
                                  onChanged(list);
                                },
                              ),
                              Text('Required', style: AppTypography.caption),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
