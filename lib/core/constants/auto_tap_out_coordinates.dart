import 'dart:math' as math;

/// Fixed GPS zones that trigger automatic tap-out for all pending trips
/// (in addition to Supabase geofences with `metadata.auto_tap_out`).
///
/// [radiusMeters] accounts for typical GPS drift near the point.
class AutoTapOutCoordinates {
  AutoTapOutCoordinates._();

  /// Naga area — auto tap-out when device enters this circle.
  static const double nagaLat = 13.616298;
  static const double nagaLon = 123.241392;
  static const double nagaRadiusMeters = 120.0;

  static const String nagaZoneId = 'hardcoded_auto_tap_naga_13_616_123_241';

  /// Haversine distance in meters between two WGS84 points.
  static double distanceMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadiusMeters = 6371000.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLon = _degToRad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusMeters * c;
  }

  static double _degToRad(double d) => d * (math.pi / 180.0);

  /// True when [latitude], [longitude] is within the Naga auto tap-out circle.
  static bool isInsideNagaAutoTapOutZone(double latitude, double longitude) {
    return distanceMeters(latitude, longitude, nagaLat, nagaLon) <=
        nagaRadiusMeters;
  }
}
