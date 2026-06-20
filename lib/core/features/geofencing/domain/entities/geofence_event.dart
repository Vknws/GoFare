import 'package:go_fare/core/features/hardware/domain/entities/gps_location.dart';

/// Represents a geofence entry or exit event
class GeofenceEvent {
  final String id;
  final String geofenceId;
  final String geofenceName;
  final GeofenceEventType eventType; // entry or exit
  final GPSLocation location;
  final DateTime timestamp;
  final String? vehicleId;
  final String? userId;
  final Map<String, dynamic>? metadata;

  const GeofenceEvent({
    required this.id,
    required this.geofenceId,
    required this.geofenceName,
    required this.eventType,
    required this.location,
    required this.timestamp,
    this.vehicleId,
    this.userId,
    this.metadata,
  });

  factory GeofenceEvent.entry({
    required String id,
    required String geofenceId,
    required String geofenceName,
    required GPSLocation location,
    String? vehicleId,
    String? userId,
    Map<String, dynamic>? metadata,
  }) {
    return GeofenceEvent(
      id: id,
      geofenceId: geofenceId,
      geofenceName: geofenceName,
      eventType: GeofenceEventType.entry,
      location: location,
      timestamp: DateTime.now(),
      vehicleId: vehicleId,
      userId: userId,
      metadata: metadata,
    );
  }

  factory GeofenceEvent.exit({
    required String id,
    required String geofenceId,
    required String geofenceName,
    required GPSLocation location,
    String? vehicleId,
    String? userId,
    Map<String, dynamic>? metadata,
  }) {
    return GeofenceEvent(
      id: id,
      geofenceId: geofenceId,
      geofenceName: geofenceName,
      eventType: GeofenceEventType.exit,
      location: location,
      timestamp: DateTime.now(),
      vehicleId: vehicleId,
      userId: userId,
      metadata: metadata,
    );
  }

  factory GeofenceEvent.fromJson(Map<String, dynamic> json) {
    return GeofenceEvent(
      id: json['id'] as String,
      geofenceId: json['geofence_id'] as String,
      geofenceName: json['geofence_name'] as String,
      eventType: GeofenceEventType.fromString(json['event_type'] as String),
      location: GPSLocation.fromJson(json['location'] as Map<String, dynamic>),
      timestamp: DateTime.parse(json['timestamp'] as String),
      vehicleId: json['vehicle_id'] as String?,
      userId: json['user_id'] as String?,
      metadata: json['metadata'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'geofence_id': geofenceId,
      'geofence_name': geofenceName,
      'event_type': eventType.value,
      'location': location.toJson(),
      'timestamp': timestamp.toIso8601String(),
      'vehicle_id': vehicleId,
      'user_id': userId,
      'metadata': metadata,
    };
  }

  @override
  String toString() {
    return 'GeofenceEvent($eventType: $geofenceName at ${location.formattedLocation})';
  }
}

enum GeofenceEventType {
  entry('entry'),
  exit('exit');

  final String value;
  const GeofenceEventType(this.value);

  static GeofenceEventType fromString(String value) {
    return GeofenceEventType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => GeofenceEventType.entry,
    );
  }
}
