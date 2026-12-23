import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/sale_record_model.dart';

class SaleReturnsTab extends StatelessWidget {
  final SaleRecordModel sale;

  const SaleReturnsTab({super.key, required this.sale});

  static String _fmtDateTime(DateTime dt) {
    if (dt.millisecondsSinceEpoch == 0) return '—';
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
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    final min = dt.minute.toString().padLeft(2, '0');
    return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}, $h12:$min $ampm';
  }

  static String _fmtQty(double q) =>
      (q - q.roundToDouble()).abs() < 0.001
      ? q.round().toString()
      : q.toStringAsFixed(2);

  static String _formatPaymentSplits(SaleReturnRecordModel ret) {
    if (ret.paymentSplits.isNotEmpty) {
      return ret.paymentSplits.entries
          .map((e) => '${e.key} (${CurrencyFormatter.format(e.value)})')
          .join(', ');
    }
    return ret.paymentMode.isNotEmpty ? ret.paymentMode : 'Cash';
  }

  @override
  Widget build(BuildContext context) {
    if (sale.returns.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.assignment_return_outlined,
                size: 48,
                color: AppColors.textMuted,
              ),
              const SizedBox(height: 12),
              Text(
                'No Returns or Exchanges',
                style: AppTypography.h3,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                'No returns or exchanges have been processed for this order.',
                style: AppTypography.caption.copyWith(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: sale.returns.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (context, idx) {
        final ret = sale.returns[idx];
        final isExchange = ret.mode.toLowerCase() == 'exchange';
        return isExchange ? _buildExchangeCard(ret) : _buildRefundCard(ret);
      },
    );
  }

  Widget _buildExchangeCard(SaleReturnRecordModel ret) {
    final diff = ret.replacementAmount - ret.amount;
    final diffLabel = diff > 0.01
        ? 'Collected Extra: ${CurrencyFormatter.format(diff)}'
        : diff < -0.01
        ? 'Refunded: ${CurrencyFormatter.format(diff.abs())}'
        : 'Even Value Exchange';
    final diffColor = diff > 0.01
        ? AppColors.warning
        : diff < -0.01
        ? AppColors.success
        : AppColors.info;

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  ret.returnUiId.isNotEmpty ? ret.returnUiId : 'Exchange',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.monoBold.copyWith(
                    fontSize: 13,
                    color: AppColors.info,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _badge(ret.status.toUpperCase(), AppColors.info),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _badge(diffLabel, diffColor),
              _badge(
                '${diff < -0.01 ? "Refund Mode" : "Payment Mode"}: ${_formatPaymentSplits(ret)}',
                const Color(0xFF4F46E5),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _fmtDateTime(ret.date),
            style: AppTypography.caption.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Returned Value',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        CurrencyFormatter.format(ret.amount),
                        style: AppTypography.monoBold.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Replacement Value',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        CurrencyFormatter.format(ret.replacementAmount),
                        style: AppTypography.monoBold.copyWith(
                          color: AppColors.success,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (ret.reason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Reason: ${ret.reason}', style: AppTypography.caption),
          ],
          const Divider(height: 16),
          Text(
            'Returned by Customer',
            style: AppTypography.caption.copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.error,
            ),
          ),
          const SizedBox(height: 4),
          if (ret.returnedItems.isNotEmpty)
            ...ret.returnedItems.map((it) => _buildSubItemRow(it, AppColors.error))
          else
            ...ret.returnedItemNames.map((n) => _bulletRow(n)),
          if (ret.replacementItems.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Replacement Items',
              style: AppTypography.caption.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.success,
              ),
            ),
            const SizedBox(height: 4),
            ...ret.replacementItems.map(
              (it) => _buildSubItemRow(it, AppColors.success),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRefundCard(SaleReturnRecordModel ret) {
    final itemCount = ret.returnedItems.isNotEmpty
        ? ret.returnedItems.length
        : ret.returnedItemNames.length;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  ret.returnUiId.isNotEmpty ? ret.returnUiId : 'Return',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.monoBold.copyWith(
                    fontSize: 13,
                    color: AppColors.error,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _badge('REFUND', AppColors.error),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _fmtDateTime(ret.date),
            style: AppTypography.caption.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Refund: ${CurrencyFormatter.format(ret.amount)} via ${_formatPaymentSplits(ret)}',
            style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold),
          ),
          if (ret.reason.isNotEmpty)
            Text('Reason: ${ret.reason}', style: AppTypography.caption),
          const Divider(height: 16),
          Text(
            'Returned Items ($itemCount)',
            style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          if (ret.returnedItems.isNotEmpty)
            ...ret.returnedItems.map((it) => _buildSubItemRow(it, AppColors.error))
          else
            ...ret.returnedItemNames.map((n) => _bulletRow(n)),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'Settlement: Total refund of ${CurrencyFormatter.format(ret.amount)} issued for $itemCount returned item(s) · Refund Mode: ${_formatPaymentSplits(ret)}',
              style: AppTypography.caption.copyWith(
                fontSize: 10.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubItemRow(SaleReturnItemModel it, Color accent) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  it.name,
                  style: AppTypography.caption.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Text(
                CurrencyFormatter.format(it.amount),
                style: AppTypography.monoBold.copyWith(
                  fontSize: 12,
                  color: accent,
                ),
              ),
            ],
          ),
          Text(
            [
              'Qty: ${_fmtQty(it.quantity)}${it.unit.isNotEmpty ? ' ${it.unit}' : ''}',
              if (it.unitPrice > 0)
                'Unit: ${CurrencyFormatter.format(it.unitPrice)}',
              if (it.gstAmount > 0)
                'GST: ${CurrencyFormatter.format(it.gstAmount)}',
              if (it.date != null && it.date!.millisecondsSinceEpoch > 0)
                _fmtDateTime(it.date!),
            ].join(' · '),
            style: AppTypography.caption.copyWith(
              fontSize: 10.5,
              color: AppColors.textSecondary,
            ),
          ),
          if (it.variantName != null || it.batchName != null)
            Text(
              [
                if (it.variantName != null) 'Variant: ${it.variantName}',
                if (it.batchName != null) 'Batch: ${it.batchName}',
              ].join(' · '),
              style: AppTypography.caption.copyWith(
                fontSize: 10,
                color: AppColors.textSecondary,
              ),
            ),
          if (it.serialNumbers.isNotEmpty)
            Text(
              'SN: ${it.serialNumbers.join(', ')}',
              style: AppTypography.caption.copyWith(
                fontSize: 10,
                color: const Color(0xFF4F46E5),
              ),
            ),
          if (it.reason.isNotEmpty)
            Text(
              'Reason: ${it.reason}',
              style: AppTypography.caption.copyWith(
                fontSize: 10,
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }

  Widget _bulletRow(String name) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        children: [
          const Icon(Icons.circle, size: 5, color: AppColors.textSecondary),
          const SizedBox(width: 6),
          Expanded(child: Text(name, style: AppTypography.caption)),
        ],
      ),
    );
  }

  Widget _badge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: AppTypography.caption.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}
