class AppConfig {
  /// Default backend URL for Android Emulator (`10.0.2.2` maps to host `localhost`).
  /// Can be overridden at build time via `--dart-define=FLAMORA_API_URL=https://api.example.com`
  /// or updated in Settings for local network testing.
  static const String defaultApiBaseUrl = String.fromEnvironment(
    'FLAMORA_API_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );

  static const int escalationDurationSeconds = 90;
}
