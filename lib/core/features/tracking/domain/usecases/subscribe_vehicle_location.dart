import 'dart:async';
import 'package:go_fare/core/features/tracking/domain/entities/vehicle_location.dart';
import 'package:go_fare/core/features/tracking/domain/repositories/tracking_repository.dart';

class SubscribeVehicleLocation {
  final TrackingRepository repository;

  SubscribeVehicleLocation(this.repository);

  Stream<VehicleLocation> call(String vehicleId) {
    return repository.subscribeVehicleLocation(vehicleId);
  }
}
