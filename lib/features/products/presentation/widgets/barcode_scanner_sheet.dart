import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';

class BarcodeScannerSheet extends StatefulWidget {
  final ValueChanged<String> onBarcodeDetected;

  const BarcodeScannerSheet({
    super.key,
    required this.onBarcodeDetected,
  });

  static Future<String?> show(BuildContext context) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BarcodeScannerSheet(
        onBarcodeDetected: (code) {
          Navigator.of(ctx).pop(code);
        },
      ),
    );
  }

  @override
  State<BarcodeScannerSheet> createState() => _BarcodeScannerSheetState();
}

class _BarcodeScannerSheetState extends State<BarcodeScannerSheet> {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    facing: CameraFacing.back,
  );
  final TextEditingController _manualInputController = TextEditingController();
  bool _isTorchOn = false;
  bool _hasDetected = false;

  @override
  void dispose() {
    _controller.dispose();
    _manualInputController.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_hasDetected) return;
    final barcodes = capture.barcodes;
    for (final barcode in barcodes) {
      final code = barcode.rawValue;
      if (code != null && code.trim().isNotEmpty) {
        _hasDetected = true;
        widget.onBarcodeDetected(code.trim());
        break;
      }
    }
  }

  void _submitManual() {
    final text = _manualInputController.text.trim();
    if (text.isNotEmpty) {
      widget.onBarcodeDetected(text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom;
    final availableHeight = media.size.height - bottomInset;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        bottom: bottomInset == 0,
        child: Container(
          height: (availableHeight * 0.78).clamp(260.0, media.size.height * 0.85),
          decoration: const BoxDecoration(
            color: AppColors.background,
            borderRadius: AppRadii.roundedSheet,
          ),
          child: Column(
            children: [
              // Header Bar
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          const Icon(Icons.qr_code_scanner, color: AppColors.primary),
                          const SizedBox(width: AppSpacing.xs),
                          Flexible(
                            child: Text(
                              'Scan Barcode / QR',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.titleMedium.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
          const Divider(height: 1),

          // Camera Viewfinder
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                MobileScanner(
                  controller: _controller,
                  onDetect: _onDetect,
                  errorBuilder: (context, error, child) {
                    return Container(
                      color: Colors.black87,
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.videocam_off_outlined,
                                color: Colors.white70, size: 48),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              'Camera Preview Unavailable',
                              style: AppTypography.titleSmall.copyWith(
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Please use the manual barcode entry below.',
                              style: AppTypography.caption.copyWith(
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),

                // Viewfinder Target Frame
                Container(
                  width: 250,
                  height: 160,
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.accent, width: 2.5),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  ),
                  child: Center(
                    child: Container(
                      height: 1,
                      color: AppColors.accent.withValues(alpha: 0.6),
                    ),
                  ),
                ),

                // Torch & Flip Controls Overlay
                Positioned(
                  top: AppSpacing.sm,
                  right: AppSpacing.sm,
                  child: Row(
                    children: [
                      IconButton(
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black54,
                          foregroundColor: Colors.white,
                        ),
                        icon: Icon(
                          _isTorchOn ? Icons.flash_on : Icons.flash_off,
                        ),
                        onPressed: () {
                          _controller.toggleTorch();
                          setState(() {
                            _isTorchOn = !_isTorchOn;
                          });
                        },
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      IconButton(
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black54,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.flip_camera_ios),
                        onPressed: () => _controller.switchCamera(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Manual Entry Fallback Form
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            color: AppColors.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Or enter barcode / SKU manually',
                  style: AppTypography.captionBold.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _manualInputController,
                        hint: 'e.g. 8901030891234',
                        keyboardType: TextInputType.text,
                        onSubmitted: (_) => _submitManual(),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    AppButton(
                      text: 'Look Up',
                      onPressed: _submitManual,
                      variant: ButtonVariant.primary,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
          ),
        ),
      ),
    );
  }
}
