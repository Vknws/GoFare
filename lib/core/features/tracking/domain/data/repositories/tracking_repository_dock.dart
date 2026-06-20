import 'dart:async';
import 'package:go_fare/core/features/tracking/domain/entities/vehicle_location.dart';
import 'package:go_fare/core/features/tracking/domain/repositories/tracking_repository.dart';

class TrackingRepositoryDock implements TrackingRepository {
  @override
  Stream<VehicleLocation> subscribeVehicleLocation(String vehicleId) {
    // Mock implementation - emit location updates every 2 seconds
    return Stream.periodic(
      const Duration(seconds: 2),
      (count) => VehicleLocation(
        vehicleId: vehicleId,
        latitude: 14.5995 + (count * 0.001), // Mock moving location
        longitude: 120.9842 + (count * 0.001),
        timestamp: DateTime.now(),
      ),
    );
  }
}
