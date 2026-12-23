import 'package:mobile_app/core/notifications/toast_service.dart';
import '../widgets/print_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../sales/data/models/sale_record_model.dart';
import '../../../settings/data/models/settings_model.dart';
import '../../../settings/data/providers/settings_providers.dart';
import '../../data/providers/pos_controller.dart';
import '../../data/services/receipt_print_service.dart';
import '../widgets/thermal_receipt_view.dart';

class ReceiptPreviewScreen extends ConsumerWidget {
  final SaleRecordModel sale;

  const ReceiptPreviewScreen({super.key, required this.sale});

  ShopPrintMetadata _shopInfo(WidgetRef ref) {
    final shop = ref.read(authControllerProvider.select((s) => s.currentShop));
    final gst = ref.read(gstConfigProvider).valueOrNull;
    return ShopPrintMetadata.resolve(shop: shop, gstConfig: gst);
  }

  PrinterDeviceConfig? _defaultPrinter(WidgetRef ref) {
    final printers = ref.read(printersListProvider).valueOrNull;
    if (printers == null || printers.isEmpty) return null;
    for (final p in printers) {
      if (p.isDefault && p.role == PrinterRole.receipt) return p;
    }
    for (final p in printers) {
      if (p.isDefault) return p;
    }
    return printers.first;
  }

  Future<void> _handleShare(BuildContext context, WidgetRef ref) async {
    final tpl = await ref
        .read(receiptTemplateProvider.future)
        .catchError((_) => const ReceiptTemplateConfig());
    GstConfigSettings? gst;
    try {
      gst = await ref.read(gstConfigProvider.future);
    } catch (_) {
      gst = ref.read(gstConfigProvider).valueOrNull;
    }
    if (!context.mounted) return;
    final res = await ref.read(receiptPrintServiceProvider).shareSalePdf(
          sale: sale,
          shopInfo: _shopInfo(ref),
          template: tpl,
          gstConfig: gst,
          isInvoice: false,
        );
    if (!context.mounted) return;
    showPrintFeedback(res);
  }

  Future<void> _handlePrint(BuildContext context, WidgetRef ref) async {
    final tpl = await ref
        .read(receiptTemplateProvider.future)
        .catchError((_) => const ReceiptTemplateConfig());
    final gst = ref.read(gstConfigProvider).valueOrNull;
    final shopInfo = _shopInfo(ref);
    final service = ref.read(receiptPrintServiceProvider);
    final res = await service.printSale(
      sale: sale,
      shopInfo: shopInfo,
      template: tpl,
      gstConfig: gst,
      printer: _defaultPrinter(ref),
      isInvoice: false,
    );
    if (!context.mounted) return;
    showPrintFeedback(
      res,
      action: res.outcome == PrintOutcome.unsupportedTransport
          ? ToastAction(label: 'System PDF', onPressed: () async {
              final pdfRes = await service.printSale(
                sale: sale, shopInfo: shopInfo, template: tpl,
                gstConfig: gst, printer: null, isInvoice: false,
              );
              if (context.mounted) showPrintFeedback(pdfRes);
            })
          : null,
    );
  }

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
            tooltip: 'Share Receipt PDF',
            onPressed: () => _handleShare(context, ref),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
          child: Center(
            child: Column(
              children: [
                ThermalReceiptView(sale: sale),
                const SizedBox(height: AppSpacing.xl),

                // Action Buttons
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        text: 'Print Receipt',
                        icon: const Icon(Icons.print, size: 16, color: Colors.white),
                        variant: AppButtonVariant.primary,
                        isFullWidth: true,
                        onPressed: () => _handlePrint(context, ref),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: AppButton(
                        text: 'Next Bill',
                        icon: const Icon(Icons.add, size: 16, color: AppColors.primary),
                        variant: AppButtonVariant.outline,
                        isFullWidth: true,
                        onPressed: () {
                          if (ref.read(posControllerProvider).lastConfirmedSale !=
                              null) {
                            ref
                                .read(posControllerProvider.notifier)
                                .startNextBill();
                          }
                          Navigator.pop(context);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
