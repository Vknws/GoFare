/// Service for managing fare matrix settings
///
/// This service stores and retrieves the fare matrix configuration
/// set by the admin (base fare and rate per kilometer).
abstract class FareMatrixService {
  /// Get the current base fare
  Future<double> getBaseFare();

  /// Get the current rate per kilometer
  Future<double> getRatePerKm();

  /// Get the current maximum trip distance in kilometers
  ///
  /// This represents the longest possible trip in the system and is used
  /// when calculating the "longest trip" fare (for missing tap-in/out, etc.).
  Future<double> getMaxTripDistanceKm();

  /// Update the fare matrix
  Future<void> updateFareMatrix({
    required double baseFare,
    required double ratePerKm,
    required double maxTripDistanceKm,
  });

  /// Get the longest trip fare (maximum fare that can be charged)
  /// This is used when passenger forgets to tap in/out
  Future<double> getLongestTripFare();
}
