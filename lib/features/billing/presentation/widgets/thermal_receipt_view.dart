import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../sales/data/models/sale_record_model.dart';

class ThermalReceiptView extends StatelessWidget {
  final SaleRecordModel sale;

  const ThermalReceiptView({super.key, required this.sale});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 320,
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
          // Store Header
          Text(
            'inventQ RETAIL',
            style: AppTypography.monoBold.copyWith(fontSize: 18, letterSpacing: 1.5),
          ),
          const SizedBox(height: 2),
          Text(
            'Store #104 · Koramangala, Bengaluru',
            style: AppTypography.caption.copyWith(fontSize: 9),
          ),
          Text(
            'GSTIN: 29ABCDE1234F1Z5',
            style: AppTypography.caption.copyWith(fontSize: 9),
          ),
          const SizedBox(height: 12),
          _dashedDivider(),
          const SizedBox(height: 8),

          // Bill Metadata
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Bill: ${sale.uiId}', style: AppTypography.monoBold.copyWith(fontSize: 11)),
              Text(
                '${sale.date.day}/${sale.date.month}/${sale.date.year} ${sale.date.hour}:${sale.date.minute.toString().padLeft(2, '0')}',
                style: AppTypography.caption.copyWith(fontSize: 10),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Customer: ${sale.customer?.name ?? "Walk-in"}',
                style: AppTypography.caption.copyWith(fontSize: 10),
              ),
              if (sale.customer != null && sale.customer!.phone.isNotEmpty)
                Text(
                  sale.customer!.phone,
                  style: AppTypography.caption.copyWith(fontSize: 10),
                ),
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
          if (sale.calculationInfos.totalDiscountGiven > 0)
            _summaryRow('Discount Savings:', '−₹${sale.calculationInfos.totalDiscountGiven.toStringAsFixed(2)}', isDiscount: true),
          _summaryRow('Taxable Value:', '₹${sale.calculationInfos.totalTaxable.toStringAsFixed(2)}'),
          _summaryRow('GST Tax Total:', '₹${sale.calculationInfos.totalGst.toStringAsFixed(2)}'),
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('PAYMENT:', style: AppTypography.caption.copyWith(fontSize: 10, fontWeight: FontWeight.bold)),
              Text(
                sale.paymentInfos.entries.map((e) => '${e.key}: ₹${e.value.toStringAsFixed(0)}').join(', '),
                style: AppTypography.caption.copyWith(fontSize: 10, fontWeight: FontWeight.bold),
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

          const SizedBox(height: 12),
          Text('Thank you for shopping with us!', style: AppTypography.caption.copyWith(fontSize: 9, fontStyle: FontStyle.italic)),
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
          Text(label, style: AppTypography.caption.copyWith(fontSize: 9)),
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
