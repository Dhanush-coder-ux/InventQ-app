import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/features/inventory/data/providers/inventory_controller.dart';
import 'package:mobile_app/core/theme/app_colors.dart';
import 'package:mobile_app/core/theme/app_spacing.dart';
import 'package:mobile_app/core/widgets/app_loading_indicator.dart';

class StockMovementDetailScreen extends ConsumerWidget {
  final String movementId;

  const StockMovementDetailScreen({super.key, required this.movementId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final movementAsync = ref.watch(stockMovementDetailProvider(movementId));
    final dateFormat = DateFormat('dd MMM yyyy, hh:mm a');
    final dateOnlyFormat = DateFormat('dd MMM yyyy');

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Movement Details'),
      ),
      body: movementAsync.when(
        data: (record) {
          if (record == null) {
            return const Center(child: Text('Movement record not found'));
          }

          final isPositive = record.quantity > 0;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Hero Impact Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isPositive
                      ? TransactionTypeColors.purchase.background
                      : StockStatusColors.outOfStock.background,
                  borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                  border: Border.all(
                    color: isPositive
                        ? TransactionTypeColors.purchase.border
                        : StockStatusColors.outOfStock.border,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: record.type.semanticStyle.background,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: record.type.semanticStyle.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: record.type.dotColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                record.type.label,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: record.type.semanticStyle.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          'REF: ${record.reference}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'JetBrainsMono',
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      '${record.formattedQuantity} UNITS',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: isPositive
                            ? TransactionTypeColors.positiveQtyText
                            : TransactionTypeColors.negativeQtyText,
                      ),
                    ),
                    Text(
                      isPositive ? 'Net Stock Inbound' : 'Net Stock Outbound',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 3-Card Audit Flow
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Expanded(
                            child: _statBox('Opening Stock', record.stocksBefore.toInt().toString(), AppColors.textSecondary),
                          ),
                          Icon(
                            isPositive ? Icons.add_rounded : Icons.remove_rounded,
                            size: 16,
                            color: isPositive
                                ? TransactionTypeColors.positiveQtyText
                                : TransactionTypeColors.negativeQtyText,
                          ),
                          Expanded(
                            child: _statBox(
                              'Impact',
                              record.formattedQuantity,
                              isPositive
                                  ? TransactionTypeColors.positiveQtyText
                                  : TransactionTypeColors.negativeQtyText,
                            ),
                          ),
                          const Icon(Icons.arrow_forward_rounded, size: 16, color: AppColors.textLight),
                          Expanded(
                            child: _statBox('Closing Stock', record.stocksAfter.toInt().toString(), AppColors.primary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Inventory Specification Path Card
              _cardContainer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'INVENTORY SPECIFICATION PATH',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Product level
                    _pathNode(
                      icon: Icons.layers_outlined,
                      title: 'Product Root',
                      name: record.productName,
                      subtitle: 'SKU: ${record.sku}',
                      color: AppColors.primary,
                    ),

                    // Variant level (if applicable)
                    if (record.variantName != null) ...[
                      const SizedBox(height: 8),
                      _pathNode(
                        icon: Icons.tune_rounded,
                        title: 'Variant Configuration',
                        name: record.variantName!,
                        color: const Color(0xFF7C3AED),
                      ),
                    ],

                    // Batch level (if applicable)
                    if (record.batchNumber != null) ...[
                      const SizedBox(height: 8),
                      _pathNode(
                        icon: Icons.tag_rounded,
                        title: 'Batch Identifier',
                        name: record.batchNumber!,
                        subtitle: record.expDate != null
                            ? 'EXP: ${dateOnlyFormat.format(record.expDate!)}'
                            : null,
                        color: AppColors.accentGold,
                      ),
                    ],

                    // Serials level (if applicable)
                    if (record.serialNumbers.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _pathNode(
                        icon: Icons.pin_outlined,
                        title: 'Unique Serial Numbers (${record.serialNumbers.length})',
                        name: '',
                        customContent: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: record.serialNumbers.map((s) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                s,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontFamily: 'JetBrainsMono',
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        color: const Color(0xFF2563EB),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Context & Routing Details Card
              _cardContainer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'LOGISTICS & ROUTING',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('SOURCE LOCATION', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppColors.textLight)),
                              const SizedBox(height: 2),
                              Text(record.sourceLocation, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                        const Icon(Icons.arrow_forward_rounded, size: 16, color: AppColors.textLight),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text('DESTINATION', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppColors.textLight)),
                              const SizedBox(height: 2),
                              Text(
                                record.destinationLocation,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Execution & Audit Metadata Card
              _cardContainer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'AUDIT TRAIL & METADATA',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _metadataRow(Icons.access_time_rounded, 'Processed At', dateFormat.format(record.timestamp)),
                    const SizedBox(height: 8),
                    _metadataRow(Icons.person_outline_rounded, 'Executed By', record.executedBy),
                    if (record.notes != null && record.notes!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _metadataRow(Icons.description_outlined, 'Notes / Reason', record.notes!),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
          );
        },
        loading: () => const Center(child: AppLoadingIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }

  Widget _statBox(String label, String value, Color color) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 9.5, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: color)),
      ],
    );
  }

  Widget _pathNode({
    required IconData icon,
    required String title,
    required String name,
    String? subtitle,
    Widget? customContent,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: color),
                ),
                if (name.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    name,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                  ),
                ],
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
                  ),
                ],
                if (customContent != null) ...[
                  const SizedBox(height: 6),
                  customContent,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metadataRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: AppColors.textSecondary),
        const SizedBox(width: 6),
        Text(
          '$label: ',
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          ),
        ),
      ],
    );
  }

  Widget _cardContainer({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}
