import 'package:mobile_app/core/notifications/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../data/providers/pos_controller.dart';
import '../widgets/pos_cart_tab.dart';
import '../widgets/pos_payment_tab.dart';
import 'receipt_preview_screen.dart';
import 'invoice_preview_screen.dart';

class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _handleCheckoutSuccess() {
    final notifier = ref.read(posControllerProvider.notifier);
    final lastSale = ref.read(posControllerProvider).lastConfirmedSale;
    if (lastSale == null) return;

    // Immediately reset Billing to a fresh empty bill on the Cart tab so
    // returning via Back, swipe-back, Done, or Next Bill always shows a new bill.
    notifier.startNextBill();
    if (_tabController.index != 0) {
      _tabController.animateTo(0);
    }

    if (lastSale.billingType == 'INVOICE') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => InvoicePreviewScreen(sale: lastSale)),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ReceiptPreviewScreen(sale: lastSale)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(posControllerProvider.select((state) => state.errorMessage), (_, error) {
      if (error != null) ToastService.error(error);
    });
    final posState = ref.watch(posControllerProvider);
    final posNotifier = ref.read(posControllerProvider.notifier);
    final itemsCount = posState.items.length;
    final payable = posState.billTotals.payable;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Billing', style: AppTypography.h3),
        centerTitle: false,
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: AppColors.textSecondary),
            tooltip: 'New Bill (Reset)',
            onPressed: () async {
              await posNotifier.cancelCurrentSessionAndReset();
              if (!context.mounted) return;
              ToastService.info('Fresh billing session initialized');
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Container(
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(10),
              ),
              child: TabBar(
                controller: _tabController,
                indicator: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4),
                  ],
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                labelColor: AppColors.primary,
                unselectedLabelColor: AppColors.textSecondary,
                labelStyle: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.bold),
                dividerColor: Colors.transparent,
                tabs: [
                  Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.shopping_cart_outlined, size: 15),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Cart Items ($itemsCount)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.credit_card, size: 15),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Payment (₹${payable.toStringAsFixed(0)})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          PosCartTab(
            onProceedToPay: () => _tabController.animateTo(1),
          ),
          PosPaymentTab(
            onBackToCart: () => _tabController.animateTo(0),
            onOrderConfirmed: _handleCheckoutSuccess,
          ),
        ],
      ),
    );
  }
}
