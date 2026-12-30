import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../settings/data/providers/settings_providers.dart';
import '../../data/models/sale_record_model.dart';

class SaleItemsTab extends ConsumerWidget {
  final SaleRecordModel sale;

  const SaleItemsTab({super.key, required this.sale});

  static String _fmtDate(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]} ${d.year}';
  }

  static String _fmtQty(double q) => (q - q.roundToDouble()).abs() < 0.001
      ? q.round().toString()
      : q.toStringAsFixed(2);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isGstRegistered =
        ref.watch(gstConfigProvider).valueOrNull?.isGstRegistered ?? true;
    final exchangeRecordsWithReplacements = sale.returns
        .where(
          (r) =>
              r.mode.toLowerCase() == 'exchange' &&
              r.replacementItems.isNotEmpty,
        )
        .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (var idx = 0; idx < sale.items.length; idx++) ...[
          _buildItemCard(sale.items[idx], isGstRegistered: isGstRegistered),
          if (idx < sale.items.length - 1)
            const SizedBox(height: AppSpacing.sm),
        ],
        if (exchangeRecordsWithReplacements.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          Text(
            'EXCHANGE REPLACEMENT ITEMS',
            style: AppTypography.caption.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
              color: AppColors.info,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final exch in exchangeRecordsWithReplacements) ...[
            for (final rep in exch.replacementItems) ...[
              _buildReplacementCard(exch.returnUiId, rep),
              const SizedBox(height: AppSpacing.sm),
            ],
          ],
        ],
      ],
    );
  }

  Widget _buildItemCard(SaleItemModel item, {required bool isGstRegistered}) {
    final qty = item.quantity > 0 ? item.quantity : 1.0;
    final hasDiscount = item.discountAmount > 0;
    final effectiveUnitPrice = hasDiscount
        ? item.finalInclusive / qty
        : item.unitPrice;
    final unitGst = item.gstAmount / qty;
    final preDiscountTotal = item.unitPrice * qty;

    return AppCard(
      padding: const EdgeInsets.all(12),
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
                      item.name,
                      style: AppTypography.bodyMedium.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (item.barcode.isNotEmpty) 'SKU: ${item.barcode}',
                        if (item.hsnCode.isNotEmpty) 'HSN: ${item.hsnCode}',
                      ].join(' · '),
                      style: AppTypography.caption.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (item.status != null && item.status!.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: item.status!.toUpperCase() == 'EXCHANGED'
                        ? AppColors.info.withValues(alpha: 0.1)
                        : AppColors.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    item.returnedQuantity > 0
                        ? '${item.status!} (${_fmtQty(item.returnedQuantity)})'
                        : item.status!,
                    style: AppTypography.caption.copyWith(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: item.status!.toUpperCase() == 'EXCHANGED'
                          ? AppColors.info
                          : AppColors.error,
                    ),
                  ),
                ),
            ],
          ),

          // Badges row: Category, MRP, GST %, Discount, Reason
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (item.categoryName != null && item.categoryName!.isNotEmpty)
                _miniBadge(item.categoryName!, const Color(0xFF7E22CE)),
              if (item.mrp != null && item.mrp! > item.unitPrice)
                Text(
                  'MRP: ${CurrencyFormatter.format(item.mrp!)}',
                  style: AppTypography.caption.copyWith(
                    fontSize: 10,
                    color: AppColors.textMuted,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              if (isGstRegistered)
                _miniBadge(
                  'GST ${_fmtQty(item.gstRate)}%',
                  const Color(0xFF4F46E5),
                ),
              if (item.productDiscountAmount > 0)
                _miniBadge(
                  'Offer −${CurrencyFormatter.format(item.productDiscountAmount)}',
                  AppColors.success,
                )
              else if (hasDiscount)
                _miniBadge(
                  'Discount −${CurrencyFormatter.format(item.discountAmount)}',
                  AppColors.success,
                ),
              if (item.variantName != null && item.variantName!.isNotEmpty)
                AttributeBadge.variant(label: item.variantName!),
              if (item.reason != null && item.reason!.isNotEmpty)
                _miniBadge('Reason: ${item.reason!}', AppColors.textSecondary),
            ],
          ),

          // Batch Card with MFG & EXP
          if (item.batchName != null && item.batchName!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Batch: ${item.batchName}',
                        style: AppTypography.caption.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Qty: ${_fmtQty(item.quantity)} ${item.unit}',
                        style: AppTypography.caption.copyWith(
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF4F46E5),
                        ),
                      ),
                    ],
                  ),
                  if (item.mfgDate != null || item.expiryDate != null) ...[
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 12,
                      children: [
                        if (item.mfgDate != null &&
                            item.mfgDate!.millisecondsSinceEpoch > 0)
                          Text(
                            'MFG: ${_fmtDate(item.mfgDate!)}',
                            style: AppTypography.caption.copyWith(
                              fontSize: 10,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        if (item.expiryDate != null &&
                            item.expiryDate!.millisecondsSinceEpoch > 0)
                          Text(
                            'EXP: ${_fmtDate(item.expiryDate!)}',
                            style: AppTypography.caption.copyWith(
                              fontSize: 10,
                              color: AppColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],

          // Serial Numbers
          if (item.serialNumbers.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                Text(
                  'SN:',
                  style: AppTypography.caption.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.textSecondary,
                  ),
                ),
                ...item.serialNumbers.map(
                  (sn) => _miniBadge(sn, const Color(0xFF4F46E5)),
                ),
              ],
            ),
          ],

          const Divider(height: 16),

          // Pricing Breakdown Row (Qty × Unit Price vs Total Billed)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_fmtQty(item.quantity)} ${item.unit} × ${CurrencyFormatter.format(effectiveUnitPrice)}',
                      style: AppTypography.bodySmall.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (hasDiscount)
                      Text(
                        'Orig: ${CurrencyFormatter.format(item.unitPrice)} / ${item.unit}',
                        style: AppTypography.caption.copyWith(
                          fontSize: 10,
                          color: AppColors.textMuted,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (hasDiscount)
                    Text(
                      CurrencyFormatter.format(preDiscountTotal),
                      style: AppTypography.caption.copyWith(
                        fontSize: 10,
                        color: AppColors.textMuted,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                  Text(
                    CurrencyFormatter.format(item.finalInclusive),
                    style: AppTypography.monoBold.copyWith(fontSize: 15),
                  ),
                ],
              ),
            ],
          ),

          if (isGstRegistered) ...[
            const SizedBox(height: 6),
            // Taxable & GST/Unit row matching React Items table columns
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    'Taxable: ${CurrencyFormatter.format(item.taxableValue)}',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'GST/Unit: ${CurrencyFormatter.format(unitGst)}'
                    '${item.gstRate > 0 ? ' @${_fmtQty(item.gstRate)}%' : ''}'
                    '${item.quantity > 1 ? ' (Total: ${CurrencyFormatter.format(item.gstAmount)})' : ''}',
                    textAlign: TextAlign.right,
                    style: AppTypography.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],

          if (hasDiscount) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 10,
              runSpacing: 2,
              children: [
                Text(
                  'Discount: −${CurrencyFormatter.format(item.discountAmount)}',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.success,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (item.productDiscountAmount > 0)
                  Text(
                    'Offer: −${CurrencyFormatter.format(item.productDiscountAmount)}',
                    style: AppTypography.caption.copyWith(
                      fontSize: 10,
                      color: AppColors.textSecondary,
                    ),
                  ),
                if (item.lineDiscountAmount > 0)
                  Text(
                    'Line: −${CurrencyFormatter.format(item.lineDiscountAmount)}',
                    style: AppTypography.caption.copyWith(
                      fontSize: 10,
                      color: AppColors.textSecondary,
                    ),
                  ),
                if (item.billDiscountShare > 0)
                  Text(
                    'Bill: −${CurrencyFormatter.format(item.billDiscountShare)}',
                    style: AppTypography.caption.copyWith(
                      fontSize: 10,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ],

          if (item.returnedQuantity > 0) ...[
            const SizedBox(height: 4),
            Text(
              '${_fmtQty(item.returnedQuantity)} ${item.unit} already returned',
              style: AppTypography.caption.copyWith(
                color: AppColors.error,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReplacementCard(String exchUiId, SaleReturnItemModel rep) {
    final qty = rep.quantity > 0 ? rep.quantity : 1.0;
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  rep.name,
                  style: AppTypography.bodyMedium.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (exchUiId.isNotEmpty) _miniBadge(exchUiId, AppColors.info),
            ],
          ),
          if (rep.variantName != null || rep.batchName != null) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              children: [
                if (rep.variantName != null)
                  AttributeBadge.variant(label: rep.variantName!),
                if (rep.batchName != null)
                  AttributeBadge.batch(label: 'Batch: ${rep.batchName}'),
              ],
            ),
          ],
          const Divider(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${_fmtQty(qty)} ${rep.unit} × ${CurrencyFormatter.format(rep.unitPrice)}',
                style: AppTypography.bodySmall,
              ),
              Text(
                CurrencyFormatter.format(rep.amount),
                style: AppTypography.monoBold.copyWith(color: AppColors.info),
              ),
            ],
          ),
          if (rep.gstAmount > 0) ...[
            const SizedBox(height: 2),
            Text(
              'GST: ${CurrencyFormatter.format(rep.gstAmount)}',
              style: AppTypography.caption.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _miniBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: AppTypography.caption.copyWith(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
