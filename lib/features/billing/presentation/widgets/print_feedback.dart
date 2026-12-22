import '../../../../core/notifications/toast_service.dart';
import '../../data/services/receipt_print_service.dart';

void showPrintFeedback(PrintExecutionResult result, {ToastAction? action}) {
  final type = switch (result.outcome) {
    PrintOutcome.successEscPos ||
    PrintOutcome.successSystemPrint ||
    PrintOutcome.sharedPdf => ToastType.success,
    PrintOutcome.unsupportedTransport => ToastType.warning,
    PrintOutcome.cancelled => ToastType.info,
    PrintOutcome.failed => ToastType.error,
  };
  ToastService.show(result.message, type: type, action: action);
}
