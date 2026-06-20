import 'dart:async';
import 'package:go_fare/core/features/geofencing/domain/entities/geofence.dart';
import 'package:go_fare/core/features/geofencing/domain/entities/geofence_event.dart';
import 'package:go_fare/core/features/hardware/domain/entities/gps_location.dart';

/// Service for managing geofences and detecting entry/exit events
abstract class GeofenceService {
  /// Get all active geofences
  Future<List<Geofence>> getActiveGeofences();

  /// Get geofence by ID
  Future<Geofence?> getGeofenceById(String geofenceId);

  /// Get geofences by type
  Future<List<Geofence>> getGeofencesByType(GeofenceType type);

  /// Check if a location is inside any geofence
  Future<List<Geofence>> checkLocationInGeofences({
    required double latitude,
    required double longitude,
  });

  /// Check if a location is inside a specific geofence
  Future<bool> isLocationInGeofence({
    required String geofenceId,
    required double latitude,
    required double longitude,
  });

  /// Start monitoring geofences for a vehicle or user
  /// Returns a stream of geofence events (entry/exit)
  Stream<GeofenceEvent> monitorGeofences({
    required Stream<GPSLocation> locationStream,
    String? vehicleId,
    String? userId,
  });

  /// Stop monitoring geofences
  void stopMonitoring(String? vehicleId, String? userId);

  /// Get geofence events history
  Future<List<GeofenceEvent>> getGeofenceEvents({
    String? geofenceId,
    String? vehicleId,
    String? userId,
    DateTime? startDate,
    DateTime? endDate,
    int? limit,
  });

  /// Add a geofence event (for logging/history)
  Future<void> addGeofenceEvent(GeofenceEvent event);
}
