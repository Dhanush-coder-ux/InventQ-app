import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Abstraction around opening external browser URLs for DAuth OAuth login
/// so widget and unit tests can intercept browser launches deterministically.
abstract class IBrowserLauncher {
  Future<bool> launchExternalUrl(Uri uri);
}

class UrlLauncherBrowserLauncher implements IBrowserLauncher {
  @override
  Future<bool> launchExternalUrl(Uri uri) async {
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

final browserLauncherProvider = Provider<IBrowserLauncher>((ref) {
  return UrlLauncherBrowserLauncher();
});
