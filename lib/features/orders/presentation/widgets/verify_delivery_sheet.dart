import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../data/models/order_model.dart';
import '../../data/providers/order_providers.dart';

class VerifyDeliverySheet extends ConsumerStatefulWidget {
  final OrderModel order;

  const VerifyDeliverySheet({super.key, required this.order});

  static Future<bool?> show({
    required BuildContext context,
    required OrderModel order,
  }) {
    return AppBottomSheet.show<bool>(
      context: context,
      title: 'Verify Delivery (${order.uiId})',
      child: VerifyDeliverySheet(order: order),
    );
  }

  @override
  ConsumerState<VerifyDeliverySheet> createState() =>
      _VerifyDeliverySheetState();
}

class _VerifyDeliverySheetState extends ConsumerState<VerifyDeliverySheet> {
  final List<TextEditingController> _controllers =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(6, (_) => FocusNode());

  bool _isLoading = false;
  bool _isSuccess = false;
  bool _copied = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNodes.first.requestFocus();
    });
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  String get _codeValue => _controllers.map((c) => c.text).join();

  void _onDigitChanged(int index, String value) {
    final digitsOnly = value.replaceAll(RegExp(r'\D'), '');

    // Handle multi-digit paste
    if (digitsOnly.length > 1) {
      final slice = digitsOnly.substring(0, digitsOnly.length.clamp(0, 6));
      for (var i = 0; i < 6; i++) {
        _controllers[i].text = i < slice.length ? slice[i] : '';
      }
      final focusIdx = (slice.length - 1).clamp(0, 5);
      _focusNodes[focusIdx].requestFocus();
      setState(() => _errorMsg = null);
      return;
    }

    final char = digitsOnly;
    _controllers[index].text = char;
    _controllers[index].selection =
        TextSelection.collapsed(offset: char.length);
    setState(() => _errorMsg = null);

    if (char.isNotEmpty && index < 5) {
      _focusNodes[index + 1].requestFocus();
    } else if (char.isEmpty && index > 0) {
      _focusNodes[index - 1].requestFocus();
    }
  }

  Future<void> _submit() async {
    if (_codeValue.length < 6 || _isLoading) return;
    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });

    try {
      await ref
          .read(orderActionsControllerProvider.notifier)
          .verifyDeliveryOtp(orderId: widget.order.id, code: _codeValue);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isSuccess = true;
      });
      await Future.delayed(const Duration(milliseconds: 900));
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMsg = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  String get _shareUrl =>
      'https://inventq.app/verify-delivery?order_id=${widget.order.id}&shop_id=${widget.order.shopId}';

  @override
  Widget build(BuildContext context) {
    if (_isSuccess) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.successBg,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.success.withValues(alpha: 0.3), width: 3),
              ),
              child: const Icon(
                Icons.verified_user_rounded,
                color: AppColors.success,
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            Text('Delivery Confirmed!', style: AppTypography.h2),
            const SizedBox(height: 6),
            Text(
              'Order ${widget.order.uiId} is now marked as DELIVERED.',
              style: AppTypography.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.warningBg.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(AppRadii.card),
              border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.local_shipping_outlined,
                    color: Color(0xFFB45309)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.order.customerName,
                        style: AppTypography.h4,
                      ),
                      Text(
                        'Enter the 6-digit OTP provided by the customer to confirm delivery.',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 6-digit OTP Boxes
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 6.0;
              final boxWidth = ((constraints.maxWidth - gap * 5) / 6).clamp(36.0, 48.0);
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(6, (index) {
                  return SizedBox(
                    width: boxWidth,
                    height: 54,
                    child: TextField(
                      controller: _controllers[index],
                      focusNode: _focusNodes[index],
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      maxLength: 6,
                      style: AppTypography.monoBold.copyWith(fontSize: 20),
                      decoration: InputDecoration(
                        counterText: '',
                        contentPadding: EdgeInsets.zero,
                        filled: true,
                        fillColor: _errorMsg != null
                            ? AppColors.errorBg
                            : AppColors.surfaceMuted,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadii.md),
                          borderSide: const BorderSide(color: AppColors.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadii.md),
                          borderSide: const BorderSide(
                            color: AppColors.warning,
                            width: 2,
                          ),
                        ),
                      ),
                      onChanged: (val) => _onDigitChanged(index, val),
                    ),
                  );
                }),
              );
            },
          ),

          if (_errorMsg != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.errorBg,
                borderRadius: BorderRadius.circular(AppRadii.md),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      color: AppColors.error, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMsg!,
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 16),

          // Shareable Customer Verification Link
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.surfaceMuted,
              borderRadius: BorderRadius.circular(AppRadii.md),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.share_outlined,
                    size: 16, color: AppColors.textSecondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _shareUrl,
                    style: AppTypography.monoSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _shareUrl));
                    setState(() => _copied = true);
                  },
                  icon: Icon(
                    _copied ? Icons.check_rounded : Icons.copy_rounded,
                    size: 14,
                    color: _copied ? AppColors.success : AppColors.primary,
                  ),
                  label: Text(_copied ? 'Copied' : 'Copy'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),
          AppButton(
            text: _isLoading ? 'Verifying...' : 'Confirm Delivery',
            icon: const Icon(Icons.shield_outlined, size: 18, color: Colors.white),
            isFullWidth: true,
            isLoading: _isLoading,
            onPressed: _codeValue.length == 6 && !_isLoading ? _submit : null,
          ),
        ],
      ),
    );
  }
}
