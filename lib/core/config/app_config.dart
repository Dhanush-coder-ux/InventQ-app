import 'api_config.dart';

/// Centralized app display name configuration per environment.
///
/// Matches Android's `build.gradle.kts` `manifestPlaceholders["appName"]`,
/// driven by the same `--dart-define=APP_ENV=<env>` flag (and optional
/// `--dart-define=APP_NAME=<override>`).
class AppConfig {
  AppConfig._();

  static const Map<AppEnvironment, String> appNames = {
    AppEnvironment.local: 'inventQ Local',
    AppEnvironment.dev: 'inventQ Dev',
    AppEnvironment.staging: 'inventQ Test',
    AppEnvironment.production: 'inventQ',
  };

  static const String _envRaw =
      String.fromEnvironment('APP_ENV', defaultValue: 'local');
  static const String _nameOverride =
      String.fromEnvironment('APP_NAME', defaultValue: '');

  static AppEnvironment get environment => AppEnvironment.fromString(_envRaw);

  static String get appName {
    final trimmed = _nameOverride.trim();
    if (trimmed.isNotEmpty) return trimmed;
    return appNames[environment] ?? 'inventQ';
  }
}
