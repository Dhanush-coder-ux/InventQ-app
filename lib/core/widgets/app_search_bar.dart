import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../theme/app_spacing.dart';

class AppSearchBar extends StatefulWidget {
  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final VoidCallback? onScanBarcode;
  final TextEditingController? controller;

  const AppSearchBar({
    super.key,
    this.hint = 'Search products, SKU or barcode...',
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.onScanBarcode,
    this.controller,
  });

  @override
  State<AppSearchBar> createState() => _AppSearchBarState();
}

class _AppSearchBarState extends State<AppSearchBar> {
  late TextEditingController _controller;
  bool _showClear = false;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? TextEditingController();
    _showClear = _controller.text.isNotEmpty;
    _controller.addListener(_updateClearState);
  }

  @override
  void didUpdateWidget(covariant AppSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _controller.removeListener(_updateClearState);
      if (oldWidget.controller == null) {
        _controller.dispose();
      }
      _controller = widget.controller ?? TextEditingController();
      _showClear = _controller.text.isNotEmpty;
      _controller.addListener(_updateClearState);
    }
  }

  void _updateClearState() {
    final hasText = _controller.text.isNotEmpty;
    if (hasText != _showClear && mounted) {
      setState(() => _showClear = hasText);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_updateClearState);
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.subtle,
      ),
      child: TextField(
        controller: _controller,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        style: AppTypography.bodyMedium,
        decoration: InputDecoration(
          isDense: true,
          hintText: widget.hint,
          hintStyle: AppTypography.bodyMedium.copyWith(color: AppColors.textMuted),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.textSecondary),
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_showClear)
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
                  onPressed: () {
                    _controller.clear();
                    widget.onClear?.call();
                    widget.onChanged?.call('');
                  },
                ),
              if (widget.onScanBarcode != null)
                IconButton(
                  icon: const Icon(Icons.qr_code_scanner_rounded, size: 20, color: AppColors.primary),
                  onPressed: widget.onScanBarcode,
                  tooltip: 'Scan Barcode',
                ),
            ],
          ),
        ),
      ),
    );
  }
}
