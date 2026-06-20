/// Service for calculating fare based on distance
///
/// This service calculates the fare using the fare matrix
/// (base fare + distance × rate per km).
abstract class FareCalculationService {
  /// Calculate fare based on distance in kilometers
  ///
  /// [distanceKm] - Distance traveled in kilometers
  /// Returns the calculated fare amount
  Future<double> calculateFare(double distanceKm);

  /// Calculate distance between two GPS coordinates using Haversine formula
  ///
  /// [lat1, lon1] - Starting coordinates
  /// [lat2, lon2] - Ending coordinates
  /// Returns distance in kilometers
  double calculateDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  );
}
