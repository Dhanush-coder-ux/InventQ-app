import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/models/order_model.dart';
import '../../data/repositories/order_repository.dart';

/// Opens delivery links and verifies the OTP through the merchant order API.
class DeliveryVerifyScreen extends ConsumerStatefulWidget {
  final String shopId;
  final String orderId;
  final String? initialCode;

  const DeliveryVerifyScreen({
    super.key,
    required this.shopId,
    required this.orderId,
    this.initialCode,
  });

  @override
  ConsumerState<DeliveryVerifyScreen> createState() =>
      _DeliveryVerifyScreenState();
}

class _DeliveryVerifyScreenState extends ConsumerState<DeliveryVerifyScreen> {
  final _controllers = List.generate(6, (_) => TextEditingController());
  final _focusNodes = List.generate(6, (_) => FocusNode());
  bool _submitting = false;
  String? _errorMessage;
  OrderModel? _verifiedOrder;

  @override
  void initState() {
    super.initState();
    _applyInitialCode();
  }

  @override
  void didUpdateWidget(covariant DeliveryVerifyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialCode != oldWidget.initialCode) {
      _applyInitialCode();
    }
  }

  void _applyInitialCode() {
    final initial = widget.initialCode?.trim() ?? '';
    if (RegExp(r'^\d{6}$').hasMatch(initial)) {
      for (var i = 0; i < 6; i++) {
        _controllers[i].text = initial[i];
      }
    }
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

  String get _otpCode => _controllers.map((c) => c.text.trim()).join();

  bool get _hasValidLink =>
      widget.shopId.trim().isNotEmpty && widget.orderId.trim().isNotEmpty;

  void _handleDigitChange(int idx, String val) {
    final digits = val.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 6) {
      for (var i = 0; i < 6; i++) {
        _controllers[i].text = digits[i];
      }
      _focusNodes[5].requestFocus();
      setState(() {});
      return;
    }

    if (digits.isNotEmpty) {
      _controllers[idx].text = digits.substring(digits.length - 1);
      if (idx < 5) {
        _focusNodes[idx + 1].requestFocus();
      } else {
        _focusNodes[idx].unfocus();
      }
    } else if (idx > 0) {
      _focusNodes[idx - 1].requestFocus();
    }
    setState(() {});
  }

  Future<void> _pasteOtp() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final digits = (data?.text ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length < 6) {
      if (mounted) {
        setState(
          () =>
              _errorMessage = 'Clipboard does not contain a 6-digit OTP code.',
        );
      }
      return;
    }
    for (var i = 0; i < 6; i++) {
      _controllers[i].text = digits[i];
    }
    setState(() => _errorMessage = null);
  }

  Future<void> _verifyDelivery() async {
    if (!ref.read(authControllerProvider).isAuthenticated) {
      setState(() {
        _errorMessage = 'Sign in to the shop to confirm delivery.';
      });
      return;
    }
    final code = _otpCode;
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(
        () => _errorMessage = 'Please enter all 6 digits of the delivery OTP.',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    try {
      final order = await ref
          .read(orderRepositoryProvider)
          .verifyDeliveryFromLink(
            shopId: widget.shopId.trim(),
            orderId: widget.orderId.trim(),
            code: code,
          );
      if (mounted) {
        setState(() => _verifiedOrder = order);
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _errorMessage = e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Verify Delivery')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: !_hasValidLink
                  ? _buildInvalidLinkCard()
                  : _verifiedOrder != null
                  ? _buildSuccessCard(_verifiedOrder!)
                  : _buildOtpCard(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInvalidLinkCard() {
    return AppCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.link_off_rounded, size: 48, color: AppColors.error),
          const SizedBox(height: 12),
          Text('Invalid Link', style: AppTypography.h3),
          const SizedBox(height: 6),
          Text(
            'This delivery verification link is missing the required shop or order reference.',
            style: AppTypography.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessCard(OrderModel order) {
    return AppCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              color: AppColors.successBg,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.verified_rounded,
              size: 44,
              color: AppColors.success,
            ),
          ),
          const SizedBox(height: 14),
          Text('Delivered!', style: AppTypography.h2),
          const SizedBox(height: 6),
          Text(
            'Order ${order.uiId.isNotEmpty ? order.uiId : widget.orderId} has been confirmed as delivered.',
            style: AppTypography.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildOtpCard() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.local_shipping_outlined,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Confirm Order Handover', style: AppTypography.h4),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Order ID: ${widget.orderId}',
            style: AppTypography.caption.copyWith(fontFamily: 'monospace'),
          ),
          const SizedBox(height: 14),
          Text(
            'Enter the 6-digit customer delivery verification code to mark this order delivered.',
            style: AppTypography.bodySmall,
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(6, (idx) {
              return SizedBox(
                width: 44,
                child: TextField(
                  controller: _controllers[idx],
                  focusNode: _focusNodes[idx],
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  style: AppTypography.h4.copyWith(fontFamily: 'monospace'),
                  decoration: const InputDecoration(
                    counterText: '',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                  onChanged: (v) => _handleDigitChange(idx, v),
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _pasteOtp,
              icon: const Icon(Icons.content_paste_rounded, size: 16),
              label: const Text('Paste 6-digit OTP'),
            ),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.errorBg,
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              ),
              child: Text(
                _errorMessage!,
                style: AppTypography.bodySmall.copyWith(color: AppColors.error),
              ),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _submitting ? null : _verifyDelivery,
            icon: _submitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check_circle_outline_rounded),
            label: Text(_submitting ? 'Verifying...' : 'Confirm Delivery'),
          ),
        ],
      ),
    );
  }
}
