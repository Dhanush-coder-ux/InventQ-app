import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../sales/data/models/sale_record_model.dart';

class InvoicePreviewScreen extends StatelessWidget {
  final SaleRecordModel sale;

  const InvoicePreviewScreen({super.key, required this.sale});

  @override
  Widget build(BuildContext context) {
    final customer = sale.customer;
    final totals = sale.calculationInfos;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text('Tax Invoice ${sale.uiId}', style: AppTypography.h3),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.share, color: AppColors.textSecondary),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Sharing Tax Invoice PDF...')),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.print, color: AppColors.textSecondary),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Printing A4 Tax Invoice...')),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // A4 Document Paper Container
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Title & Company Info
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('TAX INVOICE', style: AppTypography.monoBold.copyWith(fontSize: 18, color: AppColors.primary)),
                          const SizedBox(height: 4),
                          Text('inventQ Store Ltd', style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.bold)),
                          Text('100 Feet Road, Indiranagar', style: AppTypography.caption),
                          Text('Bengaluru, Karnataka - 560038', style: AppTypography.caption),
                          Text('GSTIN: 29ABCDE1234F1Z5', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold)),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('Invoice #: ${sale.uiId}', style: AppTypography.monoBold),
                          Text('Date: ${sale.date.day}/${sale.date.month}/${sale.date.year}', style: AppTypography.caption),
                          Text('Time: ${sale.date.hour}:${sale.date.minute.toString().padLeft(2, '0')}', style: AppTypography.caption),
                          Text('Origin: ${sale.origin}', style: AppTypography.caption),
                        ],
                      ),
                    ],
                  ),

                  const Divider(height: 24),

                  // Bill To Customer Section
                  Text('BILL TO (BUYER):', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1)),
                  const SizedBox(height: 4),
                  Text(customer?.name ?? 'Walk-in Customer', style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.bold)),
                  if (customer != null && customer.phone.isNotEmpty)
                    Text('Mobile: ${customer.phone}', style: AppTypography.caption),
                  if (customer != null && customer.email != null && customer.email!.isNotEmpty)
                    Text('Email: ${customer.email}', style: AppTypography.caption),

                  const SizedBox(height: 16),

                  // Itemized Table Header
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      children: [
                        Expanded(flex: 5, child: Text('ITEM / HSN', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                        Expanded(flex: 2, child: Text('QTY', textAlign: TextAlign.center, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                        Expanded(flex: 2, child: Text('RATE', textAlign: TextAlign.right, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                        Expanded(flex: 2, child: Text('TAX', textAlign: TextAlign.right, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                        Expanded(flex: 3, child: Text('TOTAL', textAlign: TextAlign.right, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                      ],
                    ),
                  ),

                  // Items List
                  ...sale.items.map((item) {
                    return Container(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: Color(0xFFF1F5F9))),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.name, style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold)),
                                Text('HSN: ${item.hsnCode} · ${item.barcode}', style: AppTypography.caption.copyWith(fontSize: 10)),
                                if (item.variantName != null)
                                  Text(item.variantName!, style: AppTypography.caption.copyWith(fontSize: 9, color: AppColors.primary)),
                                if (item.batchName != null)
                                  Text('B: ${item.batchName}', style: AppTypography.caption.copyWith(fontSize: 9, color: AppColors.info)),
                              ],
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              '${item.quantity.toStringAsFixed(item.quantity % 1 == 0 ? 0 : 2)} ${item.unit}',
                              textAlign: TextAlign.center,
                              style: AppTypography.caption,
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text('₹${item.unitPrice.toStringAsFixed(0)}', textAlign: TextAlign.right, style: AppTypography.caption),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text('${item.gstRate.toStringAsFixed(0)}%', textAlign: TextAlign.right, style: AppTypography.caption),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text('₹${item.finalInclusive.toStringAsFixed(2)}', textAlign: TextAlign.right, style: AppTypography.monoBold.copyWith(fontSize: 12)),
                          ),
                        ],
                      ),
                    );
                  }),

                  const SizedBox(height: 16),

                  // GST Tax Group Breakdown Table
                  Text('GST TAX BREAKDOWN (CGST + SGST):', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold, letterSpacing: 0.8)),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text('Rate', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                            Expanded(child: Text('Taxable', textAlign: TextAlign.right, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                            Expanded(child: Text('CGST', textAlign: TextAlign.right, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                            Expanded(child: Text('SGST', textAlign: TextAlign.right, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                            Expanded(child: Text('Total GST', textAlign: TextAlign.right, style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold))),
                          ],
                        ),
                        const Divider(height: 10),
                        ...totals.taxGroups.map((tg) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              children: [
                                Expanded(child: Text('${tg.rate.toStringAsFixed(0)}%', style: AppTypography.caption)),
                                Expanded(child: Text('₹${tg.taxable.toStringAsFixed(1)}', textAlign: TextAlign.right, style: AppTypography.caption)),
                                Expanded(child: Text('₹${tg.cgst.toStringAsFixed(1)}', textAlign: TextAlign.right, style: AppTypography.caption)),
                                Expanded(child: Text('₹${tg.sgst.toStringAsFixed(1)}', textAlign: TextAlign.right, style: AppTypography.caption)),
                                Expanded(child: Text('₹${tg.gstAmount.toStringAsFixed(1)}', textAlign: TextAlign.right, style: AppTypography.monoMedium.copyWith(fontSize: 10))),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Summary Totals
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      SizedBox(
                        width: 220,
                        child: Column(
                          children: [
                            _totalRow('Base Subtotal:', '₹${totals.baseSubtotal.toStringAsFixed(2)}'),
                            if (totals.totalDiscountGiven > 0)
                              _totalRow('Total Discount:', '−₹${totals.totalDiscountGiven.toStringAsFixed(2)}', isDiscount: true),
                            _totalRow('Total Taxable Value:', '₹${totals.totalTaxable.toStringAsFixed(2)}'),
                            _totalRow('Total GST Tax:', '₹${totals.totalGst.toStringAsFixed(2)}'),
                            if (totals.roundOff != 0)
                              _totalRow('Round Off:', '₹${totals.roundOff.toStringAsFixed(2)}'),
                            const Divider(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('FINAL PAYABLE', style: AppTypography.monoBold.copyWith(fontSize: 12)),
                                Text('₹${totals.payable.toStringAsFixed(2)}', style: AppTypography.monoBold.copyWith(fontSize: 16, color: AppColors.primary)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const Divider(height: 32),

                  // Footer & Terms
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Terms & Conditions:', style: AppTypography.caption.copyWith(fontWeight: FontWeight.bold)),
                          Text('1. Goods once sold can be returned within 7 days.', style: AppTypography.caption.copyWith(fontSize: 9)),
                          Text('2. Warranty claims require serial number verification.', style: AppTypography.caption.copyWith(fontSize: 9)),
                        ],
                      ),
                      Column(
                        children: [
                          const SizedBox(width: 100, child: Divider(height: 1)),
                          const SizedBox(height: 4),
                          Text('Authorized Signatory', style: AppTypography.caption.copyWith(fontSize: 9, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            // Back button
            AppButton(
              text: 'Done & Return to POS',
              variant: AppButtonVariant.primary,
              isFullWidth: true,
              onPressed: () => Navigator.pop(context),
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }

  Widget _totalRow(String label, String value, {bool isDiscount = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: AppTypography.caption),
          Text(
            value,
            style: AppTypography.monoMedium.copyWith(
              fontSize: 11,
              color: isDiscount ? AppColors.success : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
