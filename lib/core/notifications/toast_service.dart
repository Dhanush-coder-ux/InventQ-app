import 'package:flutter/foundation.dart';

import 'toast_type.dart';

export 'toast_type.dart';

class ToastAction {
  const ToastAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;
}

class ToastNotice {
  const ToastNotice({
    required this.message,
    required this.type,
    required this.duration,
    required this.dismissible,
    this.action,
  });

  final String message;
  final ToastType type;
  final Duration duration;
  final bool dismissible;
  final ToastAction? action;
}

abstract final class ToastService {
  static ValueChanged<ToastNotice>? _present;
  static VoidCallback? _clear;

  static VoidCallback attach(
    ValueChanged<ToastNotice> present,
    VoidCallback clear,
  ) {
    _present = present;
    _clear = clear;
    return () {
      if (identical(_present, present)) {
        _present = null;
        _clear = null;
      }
    };
  }

  static void clear() => _clear?.call();

  static void show(
    String message, {
    ToastType type = ToastType.info,
    Duration? duration,
    bool dismissible = true,
    ToastAction? action,
  }) {
    if (message.trim().isEmpty) return;
    _present?.call(
      ToastNotice(
        message: message,
        type: type,
        duration: duration ?? type.defaultDuration,
        dismissible: dismissible,
        action: action,
      ),
    );
  }

  static void success(
    String message, {
    Duration? duration,
    bool dismissible = true,
    ToastAction? action,
  }) => show(
    message,
    type: ToastType.success,
    duration: duration,
    dismissible: dismissible,
    action: action,
  );

  static void error(
    String message, {
    Duration? duration,
    bool dismissible = true,
    ToastAction? action,
  }) => show(
    message,
    type: ToastType.error,
    duration: duration,
    dismissible: dismissible,
    action: action,
  );

  static void warning(
    String message, {
    Duration? duration,
    bool dismissible = true,
    ToastAction? action,
  }) => show(
    message,
    type: ToastType.warning,
    duration: duration,
    dismissible: dismissible,
    action: action,
  );

  static void info(
    String message, {
    Duration? duration,
    bool dismissible = true,
    ToastAction? action,
  }) => show(
    message,
    duration: duration,
    dismissible: dismissible,
    action: action,
  );
}
