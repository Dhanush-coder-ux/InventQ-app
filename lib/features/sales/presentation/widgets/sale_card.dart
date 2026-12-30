import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../data/models/sale_record_model.dart';

class SaleCard extends StatelessWidget {
  final SaleRecordModel sale;
  final VoidCallback onTap;

  const SaleCard({super.key, required this.sale, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final customerName = sale.customer?.name ?? 'Walk-in Customer';
    final primaryPayment = sale.primaryPaymentMode;
    final totalUnits = sale.totalUnits;
    final isOnline = sale.origin.toUpperCase().contains('ONLINE');
    final isReturn =
        sale.origin == 'OFFLINE_SALES_RETURN' || sale.status == 'Refunded';
    final displayAmount = isOnline
        ? (sale.calculationInfos.payable - sale.deliveryFee).clamp(
            0.0,
            double.infinity,
          )
        : sale.calculationInfos.payable;

    final gstLabel = _resolveGstLabel(sale);

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row: Order ID, Origin pill, and Time
          Row(
            children: [
              Flexible(
                child: Text(
                  sale.uiId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.monoBold.copyWith(
                    fontSize: 13,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _originPill(isOnline: isOnline, isReturn: isReturn),
              const SizedBox(width: 8),
              const Spacer(),
              Text(
                '${sale.date.day}/${sale.date.month} ${sale.date.hour}:${sale.date.minute.toString().padLeft(2, '0')}',
                style: AppTypography.caption.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Customer and Amount Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customerName,
                      style: AppTypography.bodyMedium.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${sale.items.length} items · ${totalUnits.toStringAsFixed(0)} units',
                      style: AppTypography.caption.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '₹${displayAmount.toStringAsFixed(2)}',
                    style: AppTypography.monoBold.copyWith(fontSize: 16),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          primaryPayment,
                          style: AppTypography.caption.copyWith(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (sale.billingType == 'INVOICE' ||
                          gstLabel != null) ...[
                        const SizedBox(width: 4),
                        AttributeBadge.gst(label: gstLabel ?? 'GST'),
                      ],
                    ],
                  ),
                ],
              ),
            ],
          ),
          if (sale.hasReturn || sale.hasExchange || sale.hasDiscount) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (sale.hasReturn)
                  const TransactionBadge(
                    kind: SemanticTransactionKind.salesReturn,
                    label: 'Returned',
                    compact: true,
                  ),
                if (sale.hasExchange)
                  const TransactionBadge(
                    kind: SemanticTransactionKind.sales,
                    label: 'Exchanged',
                    compact: true,
                  ),
                if (sale.hasDiscount)
                  const TransactionBadge(
                    kind: SemanticTransactionKind.purchase,
                    label: 'Discounted',
                    compact: true,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String? _resolveGstLabel(SaleRecordModel sale) {
    final rates = <double>{};
    for (final item in sale.items) {
      if (item.gstRate > 0) {
        rates.add((item.gstRate * 10).round() / 10.0);
      }
    }
    if (rates.isNotEmpty) {
      final sorted = rates.toList()..sort();
      final formatted = sorted
          .map(
            (r) => r == r.roundToDouble()
                ? '${r.toInt()}%'
                : '${r.toStringAsFixed(1)}%',
          )
          .join(', ');
      return 'GST $formatted';
    }
    final totalTax = sale.calculationInfos.totalGst;
    final taxable = sale.calculationInfos.totalTaxable;
    if (totalTax > 0 && taxable > 0) {
      final derived = ((totalTax / taxable) * 100).round();
      if (derived > 0 && derived <= 100) return 'GST $derived%';
    }
    if (totalTax > 0) return 'GST';
    return null;
  }

  Widget _originPill({required bool isOnline, required bool isReturn}) {
    if (isReturn) {
      return const TransactionBadge(
        kind: SemanticTransactionKind.salesReturn,
        label: 'Sales Return',
        compact: true,
      );
    }
    if (isOnline) {
      return StatusBadge.digitalStore(
        isListed: true,
        listedLabel: 'Online',
        compact: true,
      );
    }
    return const TransactionBadge(
      kind: SemanticTransactionKind.sales,
      label: 'Offline',
      compact: true,
    );
  }
}
