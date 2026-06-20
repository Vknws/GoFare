import 'package:flutter_dotenv/flutter_dotenv.dart';

/// ESP32 Hardware Configuration
///
/// This file contains configuration settings for ESP32 hardware integration
/// including GPS (NEO6MV2) and RFID (RC522) modules.
class ESP32Config {
  // ESP32 Network Configuration — password must match hardware/esp32_go_fare.ino
  static const String esp32HotspotSSID = 'ESP32Hotspot';
  static String get esp32HotspotPassword =>
      dotenv.env['ESP32_HOTSPOT_PASSWORD'] ?? '';

  // ESP32 IP Address — same as static IP on the ESP32 (`kGoFareStationIP` in esp32_go_fare.ino)
  static const String esp32BaseUrl = 'http://10.64.255.66:8080';

  // Alternative IP addresses to try if the default doesn't work
  static const List<String> alternativeIPs = [
    'http://10.84.41.66:8080',
    'http://192.168.1.12:8080',
    'http://192.168.1.21:8080',
    'http://192.168.1.24:8080',
    'http://192.168.1.8:8080',
    'http://192.168.167.66:8080',
    'http://192.168.4.1:8080', // Default ESP32 hotspot
    'http://192.168.1.100:8080',
    'http://192.168.0.100:8080',
    'http://10.0.0.100:8080',
  ];

  // API Endpoints
  static const String gpsEndpoint = '/gps';
  static const String rfidEndpoint = '/rfid';

  // Timeout settings
  static const int connectionTimeoutSeconds = 5;
  static const int readTimeoutSeconds = 10;

  // GPS Settings
  static const double defaultGPSAccuracy = 5.0; // meters
  static const int minSatellitesForValidFix = 3;

  // RFID Settings
  static const int cardReadIntervalMs = 3000; // 3 seconds
  static const String defaultReaderId = 'RC522_001';
  static const String defaultLocation = 'Bus Front Door';

  /// Get the full GPS endpoint URL
  static String get gpsUrl => '$esp32BaseUrl$gpsEndpoint';

  /// Get the full RFID endpoint URL
  static String get rfidUrl => '$esp32BaseUrl$rfidEndpoint';

  /// Get alternative GPS URLs to try
  static List<String> get alternativeGpsUrls =>
      alternativeIPs.map((ip) => '$ip$gpsEndpoint').toList();

  /// Get alternative RFID URLs to try
  static List<String> get alternativeRfidUrls =>
      alternativeIPs.map((ip) => '$ip$rfidEndpoint').toList();
}
