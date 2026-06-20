# Geofencing Implementation Guide

## Overview
This guide will help you implement geofencing in the Go Fare application using your coordinate data. The geofencing system is now fully integrated with Supabase database.

## Prerequisites
- ✅ Geofences table created in Supabase (run `CREATE_GEOFENCES_TABLE.sql`)
- ✅ Coordinate data ready to use
- ✅ Admin access to insert geofences

## Step 1: Prepare Your Coordinate Data

### Format Your Coordinates

You can use two types of geofences:

#### **Circular Geofences** (for point-based locations)
- **Use case**: Bus stops, specific locations with a radius
- **Required data**: 
  - Center latitude
  - Center longitude
  - Radius in meters

**Example:**
```
Location: Main Terminal
Latitude: 14.5995
Longitude: 120.9842
Radius: 50 meters
```

#### **Polygonal Geofences** (for area-based locations)
- **Use case**: Terminal areas, depots, fare zones
- **Required data**: 
  - Array of coordinate points forming a polygon
  - Minimum 3 points (triangle)
  - Points should form a closed polygon

**Example:**
```
Location: City Terminal Area
Points:
  - Point 1: (14.5995, 120.9842)
  - Point 2: (14.6000, 120.9842)
  - Point 3: (14.6000, 120.9850)
  - Point 4: (14.5995, 120.9850)  // Closes the polygon
```

## Step 2: Insert Geofences into Database

### Option A: Using SQL Script (Recommended)

1. Open `INSERT_GEOFENCES_FROM_COORDINATES.sql`
2. Replace the example data with your coordinates
3. Run the script in Supabase SQL Editor

**Example for Circular Geofence:**
```sql
INSERT INTO geofences (id, name, type, shape, description, is_active)
VALUES (
    'bus_stop_001',
    'Main Terminal Bus Stop',
    'bus_stop',
    '{
        "type": "circular",
        "center_latitude": 14.5995,
        "center_longitude": 120.9842,
        "radius_meters": 50.0
    }'::jsonb,
    'Main bus terminal stop',
    true
);
```

**Example for Polygonal Geofence:**
```sql
INSERT INTO geofences (id, name, type, shape, description, is_active)
VALUES (
    'terminal_001',
    'City Terminal Area',
    'terminal',
    '{
        "type": "polygonal",
        "coordinates": [
            {"latitude": 14.5995, "longitude": 120.9842},
            {"latitude": 14.6000, "longitude": 120.9842},
            {"latitude": 14.6000, "longitude": 120.9850},
            {"latitude": 14.5995, "longitude": 120.9850}
        ]
    }'::jsonb,
    'City terminal area boundary',
    true
);
```

### Option B: Using Flutter Code

You can also insert geofences programmatically:

```dart
import 'package:go_fare/core/features/geofencing/data/services/geofence_service_dock.dart';
import 'package:go_fare/core/features/geofencing/domain/entities/geofence.dart';

final geofenceService = GeofenceServiceDock();

// Add circular geofence
final busStop = Geofence.circular(
  id: 'bus_stop_001',
  name: 'Main Terminal Bus Stop',
  type: GeofenceType.busStop,
  centerLatitude: 14.5995,
  centerLongitude: 120.9842,
  radiusMeters: 50.0,
  description: 'Main bus terminal stop',
);

await geofenceService.addGeofenceToDatabase(busStop);

// Add polygonal geofence
final terminal = Geofence.polygonal(
  id: 'terminal_001',
  name: 'City Terminal Area',
  type: GeofenceType.terminal,
  coordinates: [
    GeofenceCoordinate(latitude: 14.5995, longitude: 120.9842),
    GeofenceCoordinate(latitude: 14.6000, longitude: 120.9842),
    GeofenceCoordinate(latitude: 14.6000, longitude: 120.9850),
    GeofenceCoordinate(latitude: 14.5995, longitude: 120.9850),
  ],
  description: 'City terminal area boundary',
);

await geofenceService.addGeofenceToDatabase(terminal);
```

## Step 3: Verify Geofences

After inserting, verify your geofences:

```sql
-- View all active geofences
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
```

## Step 4: Use Geofencing in Your Application

### Check if Location is in a Geofence

```dart
import 'package:go_fare/core/features/geofencing/data/services/geofence_service_dock.dart';

final geofenceService = GeofenceServiceDock();

// Check if a location is inside any geofence
final matchingGeofences = await geofenceService.checkLocationInGeofences(
  latitude: 14.5995,
  longitude: 120.9842,
);

if (matchingGeofences.isNotEmpty) {
  for (final geofence in matchingGeofences) {
    print('📍 Location is in: ${geofence.name} (${geofence.type.value})');
  }
}
```

### Monitor Geofences for Vehicle Tracking

```dart
import 'package:go_fare/core/features/geofencing/data/services/geofence_service_dock.dart';
import 'package:go_fare/core/features/hardware/data/services/gps_tracking_service.dart';

final geofenceService = GeofenceServiceDock();
final gpsService = GPSTrackingService();

// Get location stream from GPS service
final locationStream = gpsService.getLocationStream('vehicle_001');

// Monitor geofences
geofenceService.monitorGeofences(
  locationStream: locationStream!,
  vehicleId: 'vehicle_001',
).listen((event) {
  if (event.eventType == GeofenceEventType.entry) {
    print('🚌 Vehicle entered: ${event.geofenceName}');
    // Handle entry (e.g., trigger fare zone, notify passengers)
  } else {
    print('🚌 Vehicle exited: ${event.geofenceName}');
    // Handle exit
  }
});
```

### Get Geofences by Type

```dart
// Get all bus stops
final busStops = await geofenceService.getGeofencesByType(GeofenceType.busStop);

// Get all terminals
final terminals = await geofenceService.getGeofencesByType(GeofenceType.terminal);
```

## Step 5: Coordinate Data Format Conversion

If your coordinates are in a different format, here are conversion helpers:

### CSV to SQL
If you have coordinates in CSV format:
```
name,type,lat,lon,radius
Main Terminal,bus_stop,14.5995,120.9842,50
City Terminal,terminal,14.6000,120.9850,100
```

Convert to SQL:
```sql
-- For each row, create an INSERT statement
INSERT INTO geofences (id, name, type, shape, is_active)
VALUES (
    'bus_stop_main_terminal',  -- Generate unique ID
    'Main Terminal',
    'bus_stop',
    '{
        "type": "circular",
        "center_latitude": 14.5995,
        "center_longitude": 120.9842,
        "radius_meters": 50.0
    }'::jsonb,
    true
);
```

### JSON to SQL
If you have coordinates in JSON format:
```json
{
  "geofences": [
    {
      "id": "bus_stop_001",
      "name": "Main Terminal",
      "type": "bus_stop",
      "shape": {
        "type": "circular",
        "center_latitude": 14.5995,
        "center_longitude": 120.9842,
        "radius_meters": 50.0
      }
    }
  ]
}
```

You can use a script to convert this to SQL INSERT statements.

## Geofence Types

Available geofence types:
- `bus_stop` - Bus stop locations
- `terminal` - Terminal areas
- `depot` - Vehicle depots
- `restricted_area` - Restricted zones
- `fare_zone` - Fare calculation zones
- `custom` - Custom geofences

## Best Practices

1. **Unique IDs**: Use descriptive, unique IDs (e.g., `bus_stop_main_terminal_001`)
2. **Naming**: Use clear, descriptive names
3. **Radius**: For circular geofences, choose appropriate radius (typically 20-100 meters)
4. **Polygon Points**: For polygonal geofences, ensure points form a closed polygon
5. **Testing**: Test geofences with known coordinates before deploying
6. **Cache**: The service caches geofences for 5 minutes. Call `clearCache()` after updates.

## Troubleshooting

### Geofences not loading
- Check if `is_active = true` in database
- Verify RLS policies allow access
- Check console for error messages

### Location not detected in geofence
- Verify coordinates are correct (latitude: -90 to 90, longitude: -180 to 180)
- Check if geofence is active
- For circular: verify radius is appropriate
- For polygonal: ensure polygon is closed and points are in correct order

### Performance issues
- Limit number of active geofences
- Use appropriate radius for circular geofences
- Keep polygon point count reasonable (3-20 points)

## Example Use Cases

### 1. Bus Stop Detection
```dart
// When vehicle enters a bus stop geofence
final busStops = await geofenceService.getGeofencesByType(GeofenceType.busStop);
// Notify passengers that bus is at a stop
```

### 2. Fare Zone Calculation
```dart
// Check if location is in a fare zone
final fareZones = await geofenceService.getGeofencesByType(GeofenceType.fareZone);
// Apply different fare rates based on zone
```

### 3. Terminal Arrival Notification
```dart
// Monitor for terminal entry
geofenceService.monitorGeofences(...).listen((event) {
  if (event.geofenceName.contains('Terminal')) {
    // Notify passengers of terminal arrival
  }
});
```

## Next Steps

1. ✅ Insert your coordinate data using the SQL script
2. ✅ Verify geofences are loaded correctly
3. ✅ Integrate geofencing with GPS tracking
4. ✅ Implement business logic based on geofence events
5. ✅ Test with real vehicle locations

## Support

If you need help with:
- Converting coordinate formats
- Bulk inserting geofences
- Integrating with GPS tracking
- Custom geofence logic

Refer to the code examples above or check the service implementation in:
- `lib/core/features/geofencing/data/services/geofence_service_dock.dart`
- `lib/core/features/geofencing/domain/entities/geofence.dart`

