import 'package:geolocator/geolocator.dart';

/// Abstract service for location-related operations
abstract class LocationService {
  /// Get current user's location
  Future<Position?> getCurrentLocation();

  /// Start tracking user's location
  Future<void> startLocationTracking(String userId);

  /// Stop tracking user's location
  Future<void> stopLocationTracking(String userId);

  /// Get all users' current locations
  Future<List<Map<String, dynamic>>> getAllUsersLocations();

  /// Update user's location
  Future<void> updateUserLocation(
      String userId, double latitude, double longitude);

  /// Get location history for a user
  Future<List<Map<String, dynamic>>> getUserLocationHistory(String userId);

  /// Check if location tracking is enabled
  Future<bool> isLocationTrackingEnabled(String userId);
}
