import 'package:flutter/services.dart' show appFlavor;

/// Run environment of the app (LR7): development or production.
enum AppEnv {
  dev('Development'),
  prod('Production');

  const AppEnv(this.label);

  /// Human-readable name, shown in the Profile screen.
  final String label;

  /// `dev` / `development` → [dev]; anything else → [prod].
  static AppEnv parse(String? value) => switch (value?.trim().toLowerCase()) {
    'dev' || 'development' => AppEnv.dev,
    _ => AppEnv.prod,
  };
}

/// Settings that differ between environments.
///
/// Comes from the build, never from editing the code:
/// * `--dart-define-from-file=env/dev.json` or `env/prod.json`
///   (Windows and Android): APP_ENV, APP_NAME, ENABLE_LOGGING,
///   ENABLE_ANALYTICS, SHOW_DIAGNOSTICS;
/// * `--flavor dev` / `--flavor prod` (Android): when no env file was passed,
///   the environment is taken from the flavor.
///
/// Without either the app runs as production.
class AppConfig {
  const AppConfig({
    required this.env,
    required this.appName,
    required this.enableLogging,
    required this.enableAnalytics,
    required this.showDiagnostics,
  });

  /// Defaults for a build without any configuration.
  static const prod = AppConfig(
    env: AppEnv.prod,
    appName: 'Tunets',
    enableLogging: false,
    enableAnalytics: true,
    showDiagnostics: false,
  );

  static const dev = AppConfig(
    env: AppEnv.dev,
    appName: 'Tunets Dev',
    enableLogging: true,
    enableAnalytics: false,
    showDiagnostics: true,
  );

  /// The configuration this build was made with.
  static AppConfig fromEnvironment() => resolve(
    appEnv: const String.fromEnvironment('APP_ENV'),
    flavor: appFlavor,
    appName: const String.fromEnvironment('APP_NAME'),
    enableLogging: const String.fromEnvironment('ENABLE_LOGGING'),
    enableAnalytics: const String.fromEnvironment('ENABLE_ANALYTICS'),
    showDiagnostics: const String.fromEnvironment('SHOW_DIAGNOSTICS'),
  );

  /// Builds a configuration from raw build values (empty = not given):
  /// APP_ENV wins over the flavor; missing values come from that
  /// environment's defaults ([dev] / [prod]).
  static AppConfig resolve({
    String appEnv = '',
    String? flavor,
    String appName = '',
    String enableLogging = '',
    String enableAnalytics = '',
    String showDiagnostics = '',
  }) {
    final env = AppEnv.parse(appEnv.isNotEmpty ? appEnv : flavor);
    final defaults = env == AppEnv.dev ? dev : prod;
    return AppConfig(
      env: env,
      appName: appName.isNotEmpty ? appName : defaults.appName,
      enableLogging: _parseBool(enableLogging) ?? defaults.enableLogging,
      enableAnalytics: _parseBool(enableAnalytics) ?? defaults.enableAnalytics,
      showDiagnostics: _parseBool(showDiagnostics) ?? defaults.showDiagnostics,
    );
  }

  final AppEnv env;

  /// Window title and task switcher name ("Tunets Dev" in development).
  final String appName;

  /// Print BLoC events and state changes to the console.
  final bool enableLogging;

  /// Send analytics events (off in development, so test runs don't mix
  /// with real usage).
  final bool enableAnalytics;

  /// Profile → Diagnostics: buttons that send a test error or crash the
  /// app, to check crash reporting. Not for real users.
  final bool showDiagnostics;

  bool get isDev => env == AppEnv.dev;

  static bool? _parseBool(String value) => switch (value.trim().toLowerCase()) {
    'true' || '1' || 'yes' => true,
    'false' || '0' || 'no' => false,
    _ => null,
  };

  @override
  String toString() =>
      'AppConfig(${env.name}, "$appName", logging: $enableLogging, '
      'analytics: $enableAnalytics, diagnostics: $showDiagnostics)';
}
