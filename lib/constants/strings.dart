class AppStrings {
  AppStrings._();

  /// Production host. `KOEL_HOST` only overrides it for development builds.
  static const String defaultHost = String.fromEnvironment(
    'KOEL_HOST',
    defaultValue: 'https://zap.ar',
  );

  static const String appName = 'Zapar';
}
