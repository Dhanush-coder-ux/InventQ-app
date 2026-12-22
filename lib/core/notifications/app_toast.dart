import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'toast_service.dart';

class ToastNavigationObserver extends NavigatorObserver {
  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    if (topRoute is PageRoute && previousTopRoute is PageRoute) {
      ToastService.clear();
    }
  }
}

class AppToastHost extends StatefulWidget {
  const AppToastHost({super.key, required this.child, this.navigation});

  final Widget child;
  final Listenable? navigation;

  @override
  State<AppToastHost> createState() => _AppToastHostState();
}

class _AppToastHostState extends State<AppToastHost> {
  final _visible = ValueNotifier<List<ToastNotice>>([]);
  final _waiting = Queue<ToastNotice>();
  late final OverlayEntry _entry;
  late final VoidCallback _detach;

  @override
  void initState() {
    super.initState();
    _entry = OverlayEntry(builder: _buildStack);
    _detach = ToastService.attach(_present, _clear);
    widget.navigation?.addListener(_clear);
  }

  @override
  void didUpdateWidget(AppToastHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.navigation != widget.navigation) {
      oldWidget.navigation?.removeListener(_clear);
      widget.navigation?.addListener(_clear);
    }
  }

  void _present(ToastNotice notice) {
    // Submit handlers often toast and navigate in the same callback.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _waiting.addLast(notice);
      _fill();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _fill() {
    final next = [..._visible.value];
    while (next.length < 3 && _waiting.isNotEmpty) {
      next.add(_waiting.removeFirst());
    }
    _visible.value = next;
  }

  void _remove(ToastNotice notice) {
    _visible.value = _visible.value.where((item) => item != notice).toList();
    if (_waiting.isNotEmpty) _fill();
  }

  void _clear() {
    final previous = _visible.value.toSet();
    _waiting.clear();
    if (previous.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _visible.value = _visible.value
          .where((notice) => !previous.contains(notice))
          .toList();
      if (_waiting.isNotEmpty) _fill();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Widget _buildStack(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: _visible,
      builder: (context, notices, _) {
        if (notices.isEmpty) return const SizedBox.shrink();
        final media = MediaQuery.of(context);
        final desktop = media.size.width >= 600;
        return SafeArea(
          child: Align(
            alignment: desktop ? Alignment.topRight : Alignment.topCenter,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                desktop ? 24 : 16,
                12,
                desktop ? 24 : 16,
                0,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 400,
                  maxHeight: media.size.height * .55,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final notice in notices)
                        Padding(
                          key: ObjectKey(notice),
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _ToastCard(
                            notice: notice,
                            onDismissed: () => _remove(notice),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      Positioned.fill(child: Overlay(initialEntries: [_entry])),
    ],
  );

  @override
  void dispose() {
    widget.navigation?.removeListener(_clear);
    _detach();
    _entry.remove();
    _entry.dispose();
    _visible.dispose();
    super.dispose();
  }
}

class _ToastCard extends StatefulWidget {
  const _ToastCard({required this.notice, required this.onDismissed});

  final ToastNotice notice;
  final VoidCallback onDismissed;

  @override
  State<_ToastCard> createState() => _ToastCardState();
}

class _ToastCardState extends State<_ToastCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation;
  Timer? _timer;
  bool _started = false;
  bool _closing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    _animation = AnimationController(
      vsync: this,
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 220),
      reverseDuration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 160),
    )..forward();
    _timer = Timer(widget.notice.duration, _dismiss);
  }

  Future<void> _dismiss() async {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    try {
      await _animation.reverse().orCancel;
      if (mounted) widget.onDismissed();
    } on TickerCanceled {
      // Navigation may dispose an exiting toast.
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notice = widget.notice;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final (icon, accent, tint) = switch (notice.type) {
      ToastType.success => (
        Icons.check_circle_outline,
        AppColors.success,
        AppColors.successBg,
      ),
      ToastType.error => (
        Icons.error_outline,
        AppColors.error,
        AppColors.errorBg,
      ),
      ToastType.warning => (
        Icons.warning_amber_rounded,
        AppColors.warning,
        AppColors.warningBg,
      ),
      ToastType.info => (Icons.info_outline, AppColors.info, AppColors.infoBg),
    };
    final action = notice.action;
    final slide = _animation
        .drive(CurveTween(curve: Curves.easeOutCubic))
        .drive(Tween(begin: const Offset(0, -.2), end: Offset.zero));
    return FadeTransition(
      opacity: _animation,
      child: SlideTransition(
        position: slide,
        child: Semantics(
          liveRegion: true,
          child: Material(
            elevation: 4,
            color: dark
                ? Color.alphaBlend(
                    accent.withValues(alpha: .16),
                    theme.colorScheme.surface,
                  )
                : tint,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.md),
              side: BorderSide(color: accent.withValues(alpha: .45)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
              child: Row(
                children: [
                  Icon(icon, color: accent, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Text(
                        notice.message,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: dark
                              ? theme.colorScheme.onSurface
                              : AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  if (action != null)
                    TextButton(
                      onPressed: () {
                        unawaited(_dismiss());
                        action.onPressed();
                      },
                      child: Text(action.label),
                    ),
                  if (notice.dismissible)
                    IconButton(
                      tooltip: 'Dismiss notification',
                      onPressed: _dismiss,
                      icon: const Icon(Icons.close, size: 18),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
