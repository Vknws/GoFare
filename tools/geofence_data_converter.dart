/// Geofence Data Converter Utility
///
/// This utility helps convert coordinate data from various formats
/// into SQL INSERT statements for the geofences table.
///
/// Usage:
/// 1. Update the coordinate data below
/// 2. Run: dart tools/geofence_data_converter.dart
/// 3. Copy the generated SQL statements
/// 4. Run in Supabase SQL Editor

import 'dart:convert';

void main() {
  print('=== Geofence Data Converter ===\n');

  // ============================================================================
  // STEP 1: Add your coordinate data here
  // ============================================================================

  // Example: Circular geofences (bus stops)
  final circularGeofences = [
    {
      'id': 'bus_stop_001',
      'name': 'Main Terminal Bus Stop',
      'type': 'bus_stop',
      'center_latitude': 14.5995,
      'center_longitude': 120.9842,
      'radius_meters': 50.0,
      'description': 'Main bus terminal stop',
    },
    // Add more circular geofences here
    // {
    //   'id': 'bus_stop_002',
    //   'name': 'Another Bus Stop',
    //   'type': 'bus_stop',
    //   'center_latitude': 14.6000,
    //   'center_longitude': 120.9850,
    //   'radius_meters': 30.0,
    //   'description': 'Another stop description',
    // },
  ];

  // Example: Polygonal geofences (terminals, areas)
  final polygonalGeofences = [
    {
      'id': 'terminal_001',
      'name': 'City Terminal Area',
      'type': 'terminal',
      'coordinates': [
        {'latitude': 14.5995, 'longitude': 120.9842},
        {'latitude': 14.6000, 'longitude': 120.9842},
        {'latitude': 14.6000, 'longitude': 120.9850},
        {'latitude': 14.5995, 'longitude': 120.9850},
      ],
      'description': 'City terminal area boundary',
    },
    // Add more polygonal geofences here
  ];

  // ============================================================================
  // STEP 2: Generate SQL statements
  // ============================================================================

  print('-- Generated SQL INSERT statements for geofences\n');
  print('-- Circular Geofences\n');
  for (final geofence in circularGeofences) {
    print(generateCircularGeofenceSQL(geofence));
    print('');
  }

  print('-- Polygonal Geofences\n');
  for (final geofence in polygonalGeofences) {
    print(generatePolygonalGeofenceSQL(geofence));
    print('');
  }

  print('-- Verification Query\n');
  print('''
SELECT 
    id,
    name,
    type,
    shape->>'type' as shape_type,
    is_active,
    created_at
FROM geofences
WHERE is_active = true
ORDER BY created_at DESC;
''');
}

String generateCircularGeofenceSQL(Map<String, dynamic> geofence) {
  final id = geofence['id'] as String;
  final name = geofence['name'] as String;
  final type = geofence['type'] as String;
  final lat = geofence['center_latitude'] as double;
  final lon = geofence['center_longitude'] as double;
  final radius = geofence['radius_meters'] as double;
  final description = geofence['description'] as String?;

  // Create JSON object properly to avoid syntax errors
  final shapeJson = jsonEncode({
    'type': 'circular',
    'center_latitude': lat,
    'center_longitude': lon,
    'radius_meters': radius,
  });

  // Escape single quotes in strings for SQL
  final escapedId = id.replaceAll("'", "''");
  final escapedName = name.replaceAll("'", "''");
  final escapedDescription = description?.replaceAll("'", "''") ?? '';

  return '''
INSERT INTO geofences (id, name, type, shape, description, is_active)
VALUES (
    '$escapedId',
    '$escapedName',
    '$type',
    '$shapeJson'::jsonb,
    ${description != null ? "'$escapedDescription'" : 'NULL'},
    true
) ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    type = EXCLUDED.type,
    shape = EXCLUDED.shape,
    description = EXCLUDED.description,
    is_active = EXCLUDED.is_active,
    updated_at = NOW();''';
}

String generatePolygonalGeofenceSQL(Map<String, dynamic> geofence) {
  final id = geofence['id'] as String;
  final name = geofence['name'] as String;
  final type = geofence['type'] as String;
  final coordinates = geofence['coordinates'] as List<Map<String, double>>;
  final description = geofence['description'] as String?;

  // Convert coordinates to proper JSON format
  final coordsList = coordinates
      .map((c) => {
            'latitude': c['latitude'],
            'longitude': c['longitude'],
          })
      .toList();

  // Create JSON object properly to avoid syntax errors
  final shapeJson = jsonEncode({
    'type': 'polygonal',
    'coordinates': coordsList,
  });

  // Escape single quotes in strings for SQL
  final escapedId = id.replaceAll("'", "''");
  final escapedName = name.replaceAll("'", "''");
  final escapedDescription = description?.replaceAll("'", "''") ?? '';

  return '''
INSERT INTO geofences (id, name, type, shape, description, is_active)
VALUES (
    '$escapedId',
    '$escapedName',
    '$type',
    '$shapeJson'::jsonb,
    ${description != null ? "'$escapedDescription'" : 'NULL'},
    true
) ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    type = EXCLUDED.type,
    shape = EXCLUDED.shape,
    description = EXCLUDED.description,
    is_active = EXCLUDED.is_active,
    updated_at = NOW();''';
}

/// Helper function to convert CSV data to geofence format
///
/// CSV format should be:
/// id,name,type,center_latitude,center_longitude,radius_meters,description
/// OR for polygonal:
/// id,name,type,coordinates_json,description
List<Map<String, dynamic>> parseCSVToGeofences(String csvData) {
  // Implementation for CSV parsing
  // This is a placeholder - implement based on your CSV format
  return [];
}

/// Helper function to convert JSON data to geofence format
List<Map<String, dynamic>> parseJSONToGeofences(String jsonData) {
  // Implementation for JSON parsing
  // This is a placeholder - implement based on your JSON format
  return [];
}
