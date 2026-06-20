import 'package:flutter_dotenv/flutter_dotenv.dart';

/// GeoLinker Configuration
///
/// Contains settings for CircuitDigest GeoLinker integration.
///
/// Setup and map UI: [Circuit Digest GeoLinker tutorial](https://circuitdigest.com/tutorial/gps-visualizer-for-iot-based-gps-tracking-projects)
///
/// Official API:
/// POST https://www.circuitdigest.cloud/api/v1/geolinker
/// Headers: `Authorization: <api_key>`, `Content-Type: application/json`
/// Dashboard: https://www.circuitdigest.cloud/geolinker/overview (account login)
class GeoLinkerConfig {
  /// CircuitDigest GeoLinker API key — set `GEOLINKER_API_KEY` in `.env`.
  static String get apiKey => dotenv.env['GEOLINKER_API_KEY'] ?? '';

  /// Live map (in-app WebView). The old `/geolinker-web-app` path returns **404** on
  /// Circuit Digest Cloud; use `/geolinker` instead.
  static const String webAppUrl =
      'https://www.circuitdigest.cloud/geolinker';

  /// REST API host (must match official GeoLinker library)
  static const String apiBaseUrl = 'https://www.circuitdigest.cloud';

  /// POST path for location uploads (not the legacy `/geolinker` root)
  static const String apiEndpoint = '/api/v1/geolinker';

  /// Must match ESP32 `geoLinkerDeviceId` in `hardware/esp32_go_fare.ino`
  /// so the web app "My Trackers" list and POST uploads use the same id.
  static const String defaultTrackerDeviceId = 'GoFare_tracker';

  /// Circuit Digest account area (browser login) — device list, API keys, history.
  static const String overviewDashboardUrl =
      'https://www.circuitdigest.cloud/geolinker/overview';

  /// Optional **email/password** for in-app WebView auto-login on Circuit Digest pages.
  /// Do **not** put real values in source code. Pass at build/run time only, e.g.:
  /// `flutter run --dart-define=GEOLINKER_ACCOUNT_EMAIL=you@example.com --dart-define=GEOLINKER_ACCOUNT_PASSWORD=your_password`
  static const String accountEmail = String.fromEnvironment(
    'GEOLINKER_ACCOUNT_EMAIL',
    defaultValue: '',
  );
  static const String accountPassword = String.fromEnvironment(
    'GEOLINKER_ACCOUNT_PASSWORD',
    defaultValue: '',
  );

  static bool get hasAccountCredentials =>
      accountEmail.isNotEmpty && accountPassword.isNotEmpty;

  static Map<String, String> _baseWebQueryParams(String deviceId) => {
        'api_key': apiKey,
        'device_id': deviceId,
      };

  static Map<String, String> _noTrailQueryParams() => {
        'show_trail': 'false',
        'history': 'false',
        'trail': 'false',
        'show_history': 'false',
        'realtime': 'true',
        'refresh': '5',
        'auto_refresh': 'true',
      };

  /// GeoLinker web app URL with auth and optional trail-off / refresh flags.
  static String buildWebAppUrl({
    bool focusCurrentLocationOnly = false,
    String deviceId = defaultTrackerDeviceId,
  }) {
    final q = <String, String>{
      ..._baseWebQueryParams(deviceId),
      if (focusCurrentLocationOnly) ..._noTrailQueryParams(),
    };
    return Uri.parse(webAppUrl).replace(queryParameters: q).toString();
  }

  /// Web map with API key only (full trail/history per GeoLinker UI defaults).
  static String getWebAppUrlWithAuth() {
    return buildWebAppUrl(focusCurrentLocationOnly: false);
  }

  /// Web map with API key, [defaultTrackerDeviceId], and trail minimized for live dot.
  static String getWebAppUrlWithAuthNoTrail() {
    return buildWebAppUrl(focusCurrentLocationOnly: true);
  }

  /// `device_id` for POST bodies; keeps `GoFare_tracker` aligned with firmware.
  static String resolvePostDeviceId(String vehicleId) {
    final v = vehicleId.trim();
    if (v.isEmpty || v == 'tracker') return defaultTrackerDeviceId;
    if (v.startsWith('GoFare_')) return v;
    return 'GoFare_$v';
  }
}
