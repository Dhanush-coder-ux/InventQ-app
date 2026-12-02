import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../auth/data/models/shop_model.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../sales/data/models/sale_record_model.dart';
import '../../../settings/data/models/settings_model.dart';
import '../../../settings/data/providers/settings_providers.dart';
import '../../data/services/document_field_resolver.dart';
import '../../data/services/receipt_print_service.dart';

class ThermalReceiptView extends ConsumerWidget {
  final SaleRecordModel sale;
  final ShopModel? shop;
  final GstConfigSettings? gstConfig;
  final ReceiptTemplateConfig? template;

  const ThermalReceiptView({
    super.key,
    required this.sale,
    this.shop,
    this.gstConfig,
    this.template,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeShop =
        shop ?? ref.watch(authControllerProvider.select((s) => s.currentShop));
    final activeGst = gstConfig ?? ref.watch(gstConfigProvider).valueOrNull;
    final tpl =
        template ??
        ref.watch(receiptTemplateProvider).valueOrNull ??
        const ReceiptTemplateConfig();
    final shopInfo = ShopPrintMetadata.resolve(
      shop: activeShop,
      gstConfig: activeGst,
    );

    final isCompact = tpl.templateId == 'compact';
    final isModern = tpl.templateId == 'modern';
    final isGstStyle = tpl.templateId == 'gst';
    final showGst =
        (activeGst?.isGstRegistered ?? (shopInfo.gstin != null)) && tpl.showGstin;
    final showGstBreakup = (activeGst?.isGstRegistered ?? true) &&
        (activeGst?.includeGstOnInvoices ?? true) &&
        tpl.showGstBreakup;

    final visibleFields = tpl.customFields.where((f) => f.show).toList();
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

    final maxW = switch (tpl.paperWidth) {
      PaperWidth.mm58 => 270.0,
      PaperWidth.mm80 => 328.0,
      PaperWidth.a5 => 380.0,
      PaperWidth.a4 => 420.0,
    };

    return Container(
      constraints: BoxConstraints(maxWidth: maxW),
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 14 : 20,
        vertical: isCompact ? 16 : 24,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: isModern || isGstStyle
            ? Border(
                top: BorderSide(
                  color: isGstStyle ? AppColors.primaryDark : AppColors.primary,
                  width: 4,
                ),
              )
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (tpl.showLogo) ...[
            Icon(
              Icons.storefront_rounded,
              size: isCompact ? 18 : 22,
              color: isModern || isGstStyle ? AppColors.primary : Colors.black87,
            ),
            const SizedBox(height: 4),
          ],
          if (tpl.showStoreName)
            Text(
              shopInfo.name.toUpperCase(),
              textAlign: TextAlign.center,
              style: AppTypography.monoBold.copyWith(
                fontSize: isCompact ? 15 : 18,
                letterSpacing: 1.4,
              ),
            ),
          if (tpl.tagline.trim().isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              tpl.tagline.trim(),
              textAlign: TextAlign.center,
              style: AppTypography.caption.copyWith(fontSize: 9.5),
            ),
          ],
          if (tpl.showAddress && shopInfo.address.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              shopInfo.address,
              textAlign: TextAlign.center,
              style: AppTypography.caption.copyWith(fontSize: 9),
            ),
          ],
          if (tpl.showPhone && shopInfo.phone.isNotEmpty)
            Text(
              'Ph: ${shopInfo.phone}',
              textAlign: TextAlign.center,
              style: AppTypography.caption.copyWith(fontSize: 9),
            ),
          if (showGst && shopInfo.gstin != null)
            Text(
              'GSTIN: ${shopInfo.gstin}',
              style: AppTypography.caption.copyWith(
                fontSize: 9,
                fontWeight: FontWeight.w600,
              ),
            ),
          if (tpl.fssaiNo.trim().isNotEmpty)
            Text(
              'FSSAI: ${tpl.fssaiNo.trim()}',
              style: AppTypography.caption.copyWith(fontSize: 9),
            ),
          if (tpl.headerNote.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              tpl.headerNote.trim(),
              textAlign: TextAlign.center,
              style: AppTypography.caption.copyWith(fontSize: 9),
            ),
          ],
          const SizedBox(height: 10),
          _dashedDivider(),
          const SizedBox(height: 8),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Bill: ${sale.uiId}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.monoBold.copyWith(fontSize: 11),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${sale.date.day}/${sale.date.month}/${sale.date.year} ${sale.date.hour}:${sale.date.minute.toString().padLeft(2, '0')}',
                style: AppTypography.caption.copyWith(fontSize: 10),
              ),
            ],
          ),
          if (tpl.showCashier && tpl.cashierName.trim().isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Cashier: ${tpl.cashierName.trim()}',
                style: AppTypography.caption.copyWith(fontSize: 9.5),
              ),
            ),
          if (tpl.showTokenNo)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Token: ${tpl.tokenPrefix}${sale.uiId.split('-').last}',
                style: AppTypography.monoBold.copyWith(fontSize: 10),
              ),
            ),
          if (tpl.showCustomerDetails)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Customer: ${sale.customer?.name ?? "Walk-in"}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption.copyWith(fontSize: 10),
                  ),
                ),
                if (sale.customer != null && sale.customer!.phone.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Text(
                    sale.customer!.phone,
                    style: AppTypography.caption.copyWith(fontSize: 10),
                  ),
                ],
              ],
            ),
          for (final f in customerFields)
            if (DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale)
                .isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${f.label}: ${DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale)}',
                  style: AppTypography.caption.copyWith(fontSize: 9.5),
                ),
              ),
          const SizedBox(height: 8),
          _dashedDivider(),
          const SizedBox(height: 8),

          // Table Header
          Row(
            children: [
              Expanded(
                flex: 5,
                child: Text(
                  'ITEM',
                  style: AppTypography.monoBold.copyWith(fontSize: 10),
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
                    style: AppTypography.monoBold.copyWith(fontSize: 8.5),
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  'QTY',
                  textAlign: TextAlign.center,
                  style: AppTypography.monoBold.copyWith(fontSize: 10),
                ),
              ),
              if (tpl.showRate)
                Expanded(
                  flex: 3,
                  child: Text(
                    'PRICE',
                    textAlign: TextAlign.right,
                    style: AppTypography.monoBold.copyWith(fontSize: 10),
                  ),
                ),
              Expanded(
                flex: 3,
                child: Text(
                  'TOTAL',
                  textAlign: TextAlign.right,
                  style: AppTypography.monoBold.copyWith(fontSize: 10),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          ...sale.items.map((item) {
            return Padding(
              padding: EdgeInsets.symmetric(vertical: isCompact ? 2 : 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: AppTypography.bodySmall.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 2,
                        ),
                        if (tpl.showCode && item.barcode.trim().isNotEmpty)
                          Text(
                            item.barcode.trim(),
                            style: AppTypography.caption.copyWith(fontSize: 8),
                          ),
                        if (item.variantName != null)
                          Text(
                            ' ${item.variantName}',
                            style: AppTypography.caption.copyWith(fontSize: 8),
                          ),
                        if (item.batchName != null)
                          Text(
                            ' B: ${item.batchName}',
                            style: AppTypography.caption.copyWith(fontSize: 8),
                          ),
                        if (item.serialNumbers.isNotEmpty)
                          Text(
                            ' SN: ${item.serialNumbers.first}',
                            style: AppTypography.caption.copyWith(fontSize: 8),
                          ),
                        for (final f in itemUnderFields)
                          if ((f.itemSource == 'product'
                                  ? DocumentFieldResolver.resolveItemAttr(item, f.attr, sale: sale)
                                  : DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale))
                              .isNotEmpty)
                            Text(
                              ' ${f.label}: ${f.itemSource == 'product' ? DocumentFieldResolver.resolveItemAttr(item, f.attr, sale: sale) : DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale)}',
                              style: AppTypography.caption.copyWith(fontSize: 8),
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
                        style: AppTypography.caption.copyWith(fontSize: 8.5),
                      ),
                    );
                  }),
                  Expanded(
                    flex: 2,
                    child: Text(
                      '${item.quantity.toStringAsFixed(item.quantity % 1 == 0 ? 0 : 2)}${tpl.showUnit ? ' ${item.unit}' : ''}',
                      textAlign: TextAlign.center,
                      style: AppTypography.caption.copyWith(fontSize: 9.5),
                    ),
                  ),
                  if (tpl.showRate)
                    Expanded(
                      flex: 3,
                      child: Text(
                        '₹${item.unitPrice.toStringAsFixed(0)}',
                        textAlign: TextAlign.right,
                        style: AppTypography.caption.copyWith(fontSize: 10),
                      ),
                    ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      '₹${item.finalInclusive.toStringAsFixed(2)}',
                      textAlign: TextAlign.right,
                      style: AppTypography.monoBold.copyWith(fontSize: 10),
                    ),
                  ),
                ],
              ),
            );
          }),

          const SizedBox(height: 8),
          _dashedDivider(),
          const SizedBox(height: 8),

          _summaryRow('Subtotal:', '₹${sale.calculationInfos.baseSubtotal.toStringAsFixed(2)}'),
          if (tpl.showDiscountLine && sale.calculationInfos.totalDiscountGiven > 0)
            _summaryRow(
              'Discount Savings:',
              '−₹${sale.calculationInfos.totalDiscountGiven.toStringAsFixed(2)}',
              isDiscount: true,
            ),
          if (showGstBreakup) ...[
            _summaryRow('Taxable Value:', '₹${sale.calculationInfos.totalTaxable.toStringAsFixed(2)}'),
            if (isGstStyle) ...[
              _summaryRow('CGST:', '₹${(sale.calculationInfos.totalGst / 2).toStringAsFixed(2)}'),
              _summaryRow('SGST:', '₹${(sale.calculationInfos.totalGst / 2).toStringAsFixed(2)}'),
            ] else
              _summaryRow('GST Tax Total:', '₹${sale.calculationInfos.totalGst.toStringAsFixed(2)}'),
          ],
          if (sale.calculationInfos.roundOff != 0)
            _summaryRow('Round Off:', '₹${sale.calculationInfos.roundOff.toStringAsFixed(2)}'),

          const SizedBox(height: 6),
          _dashedDivider(),
          const SizedBox(height: 6),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('NET PAYABLE', style: AppTypography.monoBold.copyWith(fontSize: 13)),
              Text(
                '₹${sale.calculationInfos.payable.toStringAsFixed(2)}',
                style: AppTypography.monoBold.copyWith(fontSize: 16),
              ),
            ],
          ),
          if (tpl.showWords) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                DocumentFieldResolver.amountInWordsInr(sale.calculationInfos.payable),
                style: AppTypography.caption.copyWith(fontSize: 8.5),
              ),
            ),
          ],

          const SizedBox(height: 8),
          _dashedDivider(),
          const SizedBox(height: 8),

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'PAYMENT:',
                style: AppTypography.caption.copyWith(fontSize: 10, fontWeight: FontWeight.bold),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  sale.paymentInfos.entries
                      .map((e) => '${e.key}: ₹${e.value.toStringAsFixed(0)}')
                      .join(', '),
                  textAlign: TextAlign.right,
                  style: AppTypography.caption.copyWith(fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),

          for (final f in belowFields)
            if (DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale)
                .isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${f.label}: ${DocumentFieldResolver.resolveCustomFieldValue(f, sale: sale)}',
                    style: AppTypography.caption.copyWith(fontSize: 9.5),
                  ),
                ),
              ),

          if (sale.calculationInfos.totalSavings > 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '★ You saved ₹${sale.calculationInfos.totalSavings.toStringAsFixed(2)} on this order! ★',
                textAlign: TextAlign.center,
                style: AppTypography.caption.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.success,
                  fontSize: 10,
                ),
              ),
            ),
          ],

          if ((tpl.showUpiQr && InvoiceTemplateSettingsData.isValidUpi(tpl.upiId)) ||
              (tpl.showStoreQr && tpl.storeUrl.trim().isNotEmpty)) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 16,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                if (tpl.showUpiQr && InvoiceTemplateSettingsData.isValidUpi(tpl.upiId))
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InlineQrCodeView(
                        data: DocumentFieldResolver.buildUpiUri(
                          upiId: tpl.upiId,
                          payeeName: shopInfo.name,
                          amount: sale.calculationInfos.payable,
                          note: sale.uiId,
                        ),
                        size: 62,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tpl.upiCaption.trim().isEmpty ? 'Scan & Pay' : tpl.upiCaption.trim(),
                        style: AppTypography.caption.copyWith(fontSize: 8.5),
                      ),
                    ],
                  ),
                if (tpl.showStoreQr && tpl.storeUrl.trim().isNotEmpty)
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InlineQrCodeView(data: tpl.storeUrl.trim(), size: 62),
                      const SizedBox(height: 4),
                      Text(
                        tpl.storeCaption.trim().isEmpty ? 'Digital Store' : tpl.storeCaption.trim(),
                        style: AppTypography.caption.copyWith(fontSize: 8.5),
                      ),
                    ],
                  ),
              ],
            ),
          ],

          const SizedBox(height: 12),
          Text(
            tpl.footerNote.trim().isNotEmpty
                ? tpl.footerNote.trim()
                : 'Thank you for shopping with us!',
            textAlign: TextAlign.center,
            style: AppTypography.caption.copyWith(fontSize: 9, fontStyle: FontStyle.italic),
          ),
          if (tpl.terms.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              tpl.terms.trim(),
              textAlign: TextAlign.center,
              style: AppTypography.caption.copyWith(fontSize: 8),
            ),
          ],
          if (tpl.showComputerGenerated) ...[
            const SizedBox(height: 4),
            Text(
              'Computer-generated receipt.',
              style: AppTypography.caption.copyWith(fontSize: 8, color: AppColors.textMuted),
            ),
          ],
          if (tpl.showTearLine) ...[
            const SizedBox(height: 8),
            _dashedDivider(),
          ],
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, {bool isDiscount = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(fontSize: 9),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: AppTypography.monoMedium.copyWith(
              fontSize: 10,
              color: isDiscount ? AppColors.success : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _dashedDivider() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = (constraints.maxWidth / 6).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(count < 1 ? 1 : count, (_) {
            return const SizedBox(
              width: 3,
              height: 1,
              child: DecoratedBox(decoration: BoxDecoration(color: Colors.black26)),
            );
          }),
        );
      },
    );
  }
}
