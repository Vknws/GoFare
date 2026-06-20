import 'dart:async';
import 'package:go_fare/core/features/tracking/domain/entities/vehicle_location.dart';

abstract class TrackingRepository {
  Stream<VehicleLocation> subscribeVehicleLocation(String vehicleId);
}
