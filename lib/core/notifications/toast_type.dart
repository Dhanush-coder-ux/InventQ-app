enum ToastType {
  success,
  error,
  warning,
  info;

  Duration get defaultDuration => Duration(seconds: this == error ? 4 : 3);
}
