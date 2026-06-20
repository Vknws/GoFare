import 'dart:math';

/// Represents a geofence boundary
class Geofence {
  final String id;
  final String name;
  final GeofenceType type;
  final GeofenceShape shape;
  final String? description;
  final bool isActive;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final Map<String, dynamic>? metadata;

  const Geofence({
    required this.id,
    required this.name,
    required this.type,
    required this.shape,
    this.description,
    this.isActive = true,
    required this.createdAt,
    this.updatedAt,
    this.metadata,
  });

  /// Create a circular geofence (center point + radius)
  factory Geofence.circular({
    required String id,
    required String name,
    required GeofenceType type,
    required double centerLatitude,
    required double centerLongitude,
    required double radiusMeters,
    String? description,
    bool isActive = true,
    Map<String, dynamic>? metadata,
  }) {
    return Geofence(
      id: id,
      name: name,
      type: type,
      shape: GeofenceShape.circular(
        centerLatitude: centerLatitude,
        centerLongitude: centerLongitude,
        radiusMeters: radiusMeters,
      ),
      description: description,
      isActive: isActive,
      createdAt: DateTime.now(),
      metadata: metadata,
    );
  }

  /// Create a polygonal geofence (list of coordinates)
  factory Geofence.polygonal({
    required String id,
    required String name,
    required GeofenceType type,
    required List<GeofenceCoordinate> coordinates,
    String? description,
    bool isActive = true,
    Map<String, dynamic>? metadata,
  }) {
    return Geofence(
      id: id,
      name: name,
      type: type,
      shape: GeofenceShape.polygonal(coordinates: coordinates),
      description: description,
      isActive: isActive,
      createdAt: DateTime.now(),
      metadata: metadata,
    );
  }

  factory Geofence.fromJson(Map<String, dynamic> json) {
    return Geofence(
      id: json['id'] as String,
      name: json['name'] as String,
      type: GeofenceType.fromString(json['type'] as String),
      shape: GeofenceShape.fromJson(json['shape'] as Map<String, dynamic>),
      description: json['description'] as String?,
      isActive: json['is_active'] as bool? ?? true,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : null,
      metadata: json['metadata'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'type': type.value,
      'shape': shape.toJson(),
      'description': description,
      'is_active': isActive,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
      'metadata': metadata,
    };
  }

  Geofence copyWith({
    String? id,
    String? name,
    GeofenceType? type,
    GeofenceShape? shape,
    String? description,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
    Map<String, dynamic>? metadata,
  }) {
    return Geofence(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      shape: shape ?? this.shape,
      description: description ?? this.description,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      metadata: metadata ?? this.metadata,
    );
  }
}

/// Type of geofence (e.g., bus stop, terminal, restricted area)
enum GeofenceType {
  busStop('bus_stop'),
  terminal('terminal'),
  depot('depot'),
  restrictedArea('restricted_area'),
  fareZone('fare_zone'),
  custom('custom');

  final String value;
  const GeofenceType(this.value);

  static GeofenceType fromString(String value) {
    return GeofenceType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => GeofenceType.custom,
    );
  }
}

/// Shape of the geofence boundary
abstract class GeofenceShape {
  const GeofenceShape();

  /// Check if a point (latitude, longitude) is inside this geofence
  bool contains(double latitude, double longitude);

  factory GeofenceShape.circular({
    required double centerLatitude,
    required double centerLongitude,
    required double radiusMeters,
  }) = CircularGeofenceShape;

  factory GeofenceShape.polygonal({
    required List<GeofenceCoordinate> coordinates,
  }) = PolygonalGeofenceShape;

  factory GeofenceShape.fromJson(Map<String, dynamic> json) {
    final type = json['type'] as String;
    if (type == 'circular') {
      return CircularGeofenceShape.fromJson(json);
    } else if (type == 'polygonal') {
      return PolygonalGeofenceShape.fromJson(json);
    }
    throw ArgumentError('Unknown geofence shape type: $type');
  }

  Map<String, dynamic> toJson();
}

/// Circular geofence shape (center point + radius)
class CircularGeofenceShape extends GeofenceShape {
  final double centerLatitude;
  final double centerLongitude;
  final double radiusMeters;

  const CircularGeofenceShape({
    required this.centerLatitude,
    required this.centerLongitude,
    required this.radiusMeters,
  });

  factory CircularGeofenceShape.fromJson(Map<String, dynamic> json) {
    return CircularGeofenceShape(
      centerLatitude: (json['center_latitude'] as num).toDouble(),
      centerLongitude: (json['center_longitude'] as num).toDouble(),
      radiusMeters: (json['radius_meters'] as num).toDouble(),
    );
  }

  @override
  bool contains(double latitude, double longitude) {
    final distance = _calculateDistance(
      centerLatitude,
      centerLongitude,
      latitude,
      longitude,
    );
    return distance <= radiusMeters;
  }

  @override
  Map<String, dynamic> toJson() {
    return {
      'type': 'circular',
      'center_latitude': centerLatitude,
      'center_longitude': centerLongitude,
      'radius_meters': radiusMeters,
    };
  }

  /// Calculate distance between two points in meters using Haversine formula
  double _calculateDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double earthRadiusMeters = 6371000; // Earth's radius in meters
    final double dLat = _degreesToRadians(lat2 - lat1);
    final double dLon = _degreesToRadians(lon2 - lon1);

    final double a = (sin(dLat / 2) * sin(dLat / 2)) +
        (cos(_degreesToRadians(lat1)) *
            cos(_degreesToRadians(lat2)) *
            sin(dLon / 2) *
            sin(dLon / 2));

    final double c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadiusMeters * c;
  }

  double _degreesToRadians(double degrees) {
    return degrees * (3.141592653589793 / 180.0);
  }
}

/// Polygonal geofence shape (list of coordinates forming a polygon)
class PolygonalGeofenceShape extends GeofenceShape {
  final List<GeofenceCoordinate> coordinates;

  const PolygonalGeofenceShape({required this.coordinates});

  factory PolygonalGeofenceShape.fromJson(Map<String, dynamic> json) {
    final coordsList = json['coordinates'] as List;
    return PolygonalGeofenceShape(
      coordinates: coordsList
          .map((c) => GeofenceCoordinate.fromJson(c as Map<String, dynamic>))
          .toList(),
    );
  }

  @override
  bool contains(double latitude, double longitude) {
    // Ray casting algorithm to check if point is inside polygon
    if (coordinates.length < 3) return false;

    bool inside = false;
    for (int i = 0, j = coordinates.length - 1;
        i < coordinates.length;
        j = i++) {
      final xi = coordinates[i].longitude;
      final yi = coordinates[i].latitude;
      final xj = coordinates[j].longitude;
      final yj = coordinates[j].latitude;

      final intersect = ((yi > latitude) != (yj > latitude)) &&
          (longitude < (xj - xi) * (latitude - yi) / (yj - yi) + xi);
      if (intersect) inside = !inside;
    }
    return inside;
  }

  @override
  Map<String, dynamic> toJson() {
    return {
      'type': 'polygonal',
      'coordinates': coordinates.map((c) => c.toJson()).toList(),
    };
  }
}

/// Coordinate point for geofence boundaries
class GeofenceCoordinate {
  final double latitude;
  final double longitude;

  const GeofenceCoordinate({
    required this.latitude,
    required this.longitude,
  });

  factory GeofenceCoordinate.fromJson(Map<String, dynamic> json) {
    return GeofenceCoordinate(
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'latitude': latitude,
      'longitude': longitude,
    };
  }

  @override
  String toString() => '($latitude, $longitude)';
}

/// Whether entering this geofence (vehicle GPS inside [Geofence.shape]) should
/// trigger automatic tap-out for all pending trips on the device.
///
/// Configure in Supabase `geofences.metadata` JSON, for example:
/// `{ "auto_tap_out": true }` or `{ "end_of_route": true }`.
///
/// The id `bus_stop_boundary_naga_camsur` is treated as enabled for backward
/// compatibility with existing deployments.
extension GeofenceAutoTapOut on Geofence {
  bool get triggersAutoTapOutOnEntry {
    if (id == 'bus_stop_boundary_naga_camsur') return true;

    final m = metadata;
    if (m == null) return false;

    bool truthy(dynamic v) {
      if (v == true || v == 1) return true;
      if (v is String) {
        final s = v.toLowerCase().trim();
        return s == 'true' || s == '1' || s == 'yes';
      }
      return false;
    }

    if (truthy(m['auto_tap_out'])) return true;
    if (truthy(m['end_of_route'])) return true;
    return false;
  }
}
