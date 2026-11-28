/// Build-time configuration.
///
/// The app talks to our own API, not to a hosted backend-as-a-service. The
/// base URL arrives via `--dart-define` so the same source tree can point at a
/// laptop, a staging box or production without a code change:
///
/// ```
/// flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8090
/// flutter build apk --dart-define=API_BASE_URL=https://api.example.com
/// ```
///
/// `10.0.2.2` is how the Android emulator reaches the host machine's
/// localhost; on a physical device use the machine's LAN address.
abstract final class CvConfig {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8090',
  );

  /// Public base URL used to build shareable deep links.
  static const shareBaseUrl = String.fromEnvironment(
    'SHARE_BASE_URL',
    defaultValue: 'https://arifbaira1255-gif.github.io/chainvibe',
  );

  /// True when an API base URL was supplied at build time.
  ///
  /// When false the app runs in demo mode — a fully interactive local
  /// experience backed by seeded in-memory data. This exists so the app is
  /// demonstrable before a server is reachable, and so the web build is never
  /// a blank screen. It is *not* a substitute for the real backend: nothing
  /// persists and there is no auth.
  static bool get hasApi => apiBaseUrl.trim().isNotEmpty;

  static String shareUrlForSpark(String sparkId) =>
      '$shareBaseUrl/#/spark/$sparkId';
}
