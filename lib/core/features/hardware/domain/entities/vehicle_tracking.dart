import 'gps_location.dart';

class VehicleTracking {
  final String vehicleId;
  final String vehicleNumber;
  final String driverName;
  final String? paoName;
  final GPSLocation currentLocation;
  final DateTime lastUpdate;
  final bool isActive;
  final String status; // 'online', 'offline', 'maintenance'
  final double? batteryLevel; // for electric vehicles
  final Map<String, dynamic>? metadata;

  const VehicleTracking({
    required this.vehicleId,
    required this.vehicleNumber,
    required this.driverName,
    this.paoName,
    required this.currentLocation,
    required this.lastUpdate,
    required this.isActive,
    required this.status,
    this.batteryLevel,
    this.metadata,
  });

  factory VehicleTracking.fromJson(Map<String, dynamic> json) {
    return VehicleTracking(
      vehicleId: json['vehicle_id'] as String,
      vehicleNumber: json['vehicle_number'] as String,
      driverName: json['driver_name'] as String,
      paoName: json['pao_name'] as String?,
      currentLocation: GPSLocation.fromJson(json['current_location']),
      lastUpdate: DateTime.parse(json['last_update']),
      isActive: json['is_active'] as bool,
      status: json['status'] as String,
      batteryLevel: (json['battery_level'] as num?)?.toDouble(),
      metadata: json['metadata'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'vehicle_id': vehicleId,
      'vehicle_number': vehicleNumber,
      'driver_name': driverName,
      'pao_name': paoName,
      'current_location': currentLocation.toJson(),
      'last_update': lastUpdate.toIso8601String(),
      'is_active': isActive,
      'status': status,
      'battery_level': batteryLevel,
      'metadata': metadata,
    };
  }

  /// Create a copy with updated location
  VehicleTracking copyWithLocation(GPSLocation newLocation) {
    return VehicleTracking(
      vehicleId: vehicleId,
      vehicleNumber: vehicleNumber,
      driverName: driverName,
      paoName: paoName,
      currentLocation: newLocation,
      lastUpdate: DateTime.now(),
      isActive: isActive,
      status: status,
      batteryLevel: batteryLevel,
      metadata: metadata,
    );
  }

  /// Create a copy with updated status
  VehicleTracking copyWithStatus(String newStatus, {bool? isActive}) {
    return VehicleTracking(
      vehicleId: vehicleId,
      vehicleNumber: vehicleNumber,
      driverName: driverName,
      paoName: paoName,
      currentLocation: currentLocation,
      lastUpdate: lastUpdate,
      isActive: isActive ?? this.isActive,
      status: newStatus,
      batteryLevel: batteryLevel,
      metadata: metadata,
    );
  }

  /// Get time since last update
  Duration get timeSinceLastUpdate => DateTime.now().difference(lastUpdate);

  /// Check if vehicle is online (updated within last 5 minutes)
  bool get isOnline => timeSinceLastUpdate.inMinutes < 5;

  /// Get formatted last update time
  String get formattedLastUpdate {
    final duration = timeSinceLastUpdate;
    if (duration.inMinutes < 1) {
      return 'Just now';
    } else if (duration.inMinutes < 60) {
      return '${duration.inMinutes}m ago';
    } else if (duration.inHours < 24) {
      return '${duration.inHours}h ago';
    } else {
      return '${duration.inDays}d ago';
    }
  }

  /// Get status color for UI
  String get statusColor {
    switch (status.toLowerCase()) {
      case 'online':
        return 'green';
      case 'offline':
        return 'red';
      case 'maintenance':
        return 'orange';
      default:
        return 'gray';
    }
  }

  /// Get status icon for UI
  String get statusIcon {
    switch (status.toLowerCase()) {
      case 'online':
        return '🟢';
      case 'offline':
        return '🔴';
      case 'maintenance':
        return '🟠';
      default:
        return '⚪';
    }
  }

  @override
  String toString() {
    return 'VehicleTracking(vehicle: $vehicleNumber, driver: $driverName, location: ${currentLocation.formattedLocation}, status: $status)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VehicleTracking &&
        other.vehicleId == vehicleId &&
        other.lastUpdate == lastUpdate;
  }

  @override
  int get hashCode {
    return vehicleId.hashCode ^ lastUpdate.hashCode;
  }
}
