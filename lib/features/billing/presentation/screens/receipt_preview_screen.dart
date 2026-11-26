import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../sales/data/models/sale_record_model.dart';
import '../../data/providers/pos_controller.dart';
import '../widgets/thermal_receipt_view.dart';

class ReceiptPreviewScreen extends ConsumerWidget {
  final SaleRecordModel sale;

  const ReceiptPreviewScreen({super.key, required this.sale});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        title: Text('Receipt ${sale.uiId}', style: AppTypography.h3),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined, color: AppColors.textSecondary),
            tooltip: 'Share Receipt',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Sharing thermal receipt...')),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        child: Center(
          child: Column(
            children: [
              ThermalReceiptView(sale: sale),
              const SizedBox(height: AppSpacing.xl),

              // Action Buttons
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppButton(
                    text: 'Print Receipt',
                    icon: const Icon(Icons.print, size: 16, color: Colors.white),
                    variant: AppButtonVariant.primary,
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Sending to thermal printer...')),
                      );
                    },
                  ),
                  const SizedBox(width: AppSpacing.md),
                  AppButton(
                    text: 'Next Bill',
                    icon: const Icon(Icons.add, size: 16, color: AppColors.primary),
                    variant: AppButtonVariant.outline,
                    onPressed: () {
                      ref.read(posControllerProvider.notifier).startNextBill();
                      Navigator.pop(context);
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
            ],
          ),
        ),
      ),
    );
  }
}
