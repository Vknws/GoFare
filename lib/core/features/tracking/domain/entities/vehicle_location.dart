class VehicleLocation {
  final String vehicleId;
  final double latitude;
  final double longitude;
  final DateTime timestamp;

  const VehicleLocation({
    required this.vehicleId,
    required this.latitude,
    required this.longitude,
    required this.timestamp,
  });
}
