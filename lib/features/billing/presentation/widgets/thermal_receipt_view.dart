import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../auth/data/models/shop_model.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../sales/data/models/sale_record_model.dart';
import '../../../settings/data/models/settings_model.dart';
import '../../../settings/data/providers/settings_providers.dart';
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

    return Container(
      constraints: const BoxConstraints(maxWidth: 320),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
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
            const Icon(Icons.storefront_rounded, size: 22, color: AppColors.primary),
            const SizedBox(height: 4),
          ],
          // Store Header
          Text(
            shopInfo.name.toUpperCase(),
            textAlign: TextAlign.center,
            style: AppTypography.monoBold.copyWith(fontSize: 18, letterSpacing: 1.5),
          ),
          if (shopInfo.address.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              shopInfo.address,
              textAlign: TextAlign.center,
              style: AppTypography.caption.copyWith(fontSize: 9),
            ),
          ],
          if (tpl.showGstin && shopInfo.gstin != null)
            Text(
              'GSTIN: ${shopInfo.gstin}',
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
          const SizedBox(height: 12),
          _dashedDivider(),
          const SizedBox(height: 8),

          // Bill Metadata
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
          const SizedBox(height: 8),
          _dashedDivider(),
          const SizedBox(height: 8),

          // Itemized Table Header
          Row(
            children: [
              Expanded(flex: 5, child: Text('ITEM', style: AppTypography.monoBold.copyWith(fontSize: 10))),
              Expanded(flex: 2, child: Text('QTY', textAlign: TextAlign.center, style: AppTypography.monoBold.copyWith(fontSize: 10))),
              Expanded(flex: 3, child: Text('PRICE', textAlign: TextAlign.right, style: AppTypography.monoBold.copyWith(fontSize: 10))),
              Expanded(flex: 3, child: Text('TOTAL', textAlign: TextAlign.right, style: AppTypography.monoBold.copyWith(fontSize: 10))),
            ],
          ),
          const SizedBox(height: 6),

          // Item rows
          ...sale.items.map((item) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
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
                          style: AppTypography.bodySmall.copyWith(fontSize: 10, fontWeight: FontWeight.bold),
                          maxLines: 2,
                        ),
                        if (item.variantName != null)
                          Text(' ${item.variantName}', style: AppTypography.caption.copyWith(fontSize: 8)),
                        if (item.batchName != null)
                          Text(' B: ${item.batchName}', style: AppTypography.caption.copyWith(fontSize: 8)),
                        if (item.serialNumbers.isNotEmpty)
                          Text(' SN: ${item.serialNumbers.first}', style: AppTypography.caption.copyWith(fontSize: 8)),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      item.quantity.toStringAsFixed(item.quantity % 1 == 0 ? 0 : 2),
                      textAlign: TextAlign.center,
                      style: AppTypography.caption.copyWith(fontSize: 10),
                    ),
                  ),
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

          // Financial Summary
          _summaryRow('Subtotal:', '₹${sale.calculationInfos.baseSubtotal.toStringAsFixed(2)}'),
          if (tpl.showDiscountLine && sale.calculationInfos.totalDiscountGiven > 0)
            _summaryRow('Discount Savings:', '−₹${sale.calculationInfos.totalDiscountGiven.toStringAsFixed(2)}', isDiscount: true),
          if (tpl.showGstBreakup) ...[
            _summaryRow('Taxable Value:', '₹${sale.calculationInfos.totalTaxable.toStringAsFixed(2)}'),
            _summaryRow('GST Tax Total:', '₹${sale.calculationInfos.totalGst.toStringAsFixed(2)}'),
          ],
          if (sale.calculationInfos.roundOff != 0)
            _summaryRow('Round Off:', '₹${sale.calculationInfos.roundOff.toStringAsFixed(2)}'),

          const SizedBox(height: 6),
          _dashedDivider(),
          const SizedBox(height: 6),

          // Grand Total
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('NET PAYABLE', style: AppTypography.monoBold.copyWith(fontSize: 13)),
              Text('₹${sale.calculationInfos.payable.toStringAsFixed(2)}', style: AppTypography.monoBold.copyWith(fontSize: 16)),
            ],
          ),

          const SizedBox(height: 8),
          _dashedDivider(),
          const SizedBox(height: 8),

          // Payment Tender Breakdown
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('PAYMENT:', style: AppTypography.caption.copyWith(fontSize: 10, fontWeight: FontWeight.bold)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  sale.paymentInfos.entries.map((e) => '${e.key}: ₹${e.value.toStringAsFixed(0)}').join(', '),
                  textAlign: TextAlign.right,
                  style: AppTypography.caption.copyWith(fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),

          if (sale.calculationInfos.totalSavings > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '★ You saved ₹${sale.calculationInfos.totalSavings.toStringAsFixed(2)} on this order! ★',
                textAlign: TextAlign.center,
                style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, color: AppColors.success, fontSize: 10),
              ),
            ),
          ],

          if (tpl.showStoreQr) ...[
            const SizedBox(height: 16),
            // Barcode Graphic Simulation
            Container(
              height: 36,
              width: 220,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.black26),
                color: Colors.white,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(40, (i) {
                  return Container(
                    width: (i % 3 == 0) ? 3 : 1.5,
                    color: Colors.black,
                  );
                }),
              ),
            ),
            const SizedBox(height: 4),
            Text(sale.uiId, style: AppTypography.monoMedium.copyWith(fontSize: 9, letterSpacing: 2)),
          ],

          const SizedBox(height: 12),
          Text(
            tpl.footerNote.trim().isNotEmpty
                ? tpl.footerNote.trim()
                : 'Thank you for shopping with us!',
            textAlign: TextAlign.center,
            style: AppTypography.caption.copyWith(fontSize: 9, fontStyle: FontStyle.italic),
          ),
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
          children: List.generate(count, (_) {
            return const SizedBox(width: 3, height: 1, child: DecoratedBox(decoration: BoxDecoration(color: Colors.black26)));
          }),
        );
      },
    );
  }
}
