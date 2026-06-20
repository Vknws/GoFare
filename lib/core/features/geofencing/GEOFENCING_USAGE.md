# Geofencing Service Usage Guide

## Overview

The geofencing service is ready to use once you have geofence data. The structure is complete and follows the same architecture pattern as other features in the app.

## Structure

```
lib/core/features/geofencing/
├── domain/
│   ├── entities/
│   │   ├── geofence.dart          # Geofence entity with circular/polygonal shapes
│   │   └── geofence_event.dart    # Entry/exit events
│   └── services/
│       └── geofence_service.dart  # Service interface
└── data/
    └── services/
        └── geofence_service_dock.dart  # Implementation (ready for data)
```

## Features

- ✅ Circular geofences (center point + radius)
- ✅ Polygonal geofences (list of coordinates)
- ✅ Entry/exit detection
- ✅ Real-time monitoring via streams
- ✅ Event history tracking
- ✅ Multiple geofence types (bus stops, terminals, etc.)

## Usage Examples

### 1. Adding Geofences (When You Have Data)

```dart
import 'package:go_fare/core/features/geofencing/data/services/geofence_service_dock.dart';
import 'package:go_fare/core/features/geofencing/domain/entities/geofence.dart';

final geofenceService = GeofenceServiceDock();

// Add a circular geofence (bus stop)
final busStop = Geofence.circular(
  id: 'bus_stop_001',
  name: 'Main Terminal',
  type: GeofenceType.busStop,
  centerLatitude: 14.5995,  // Replace with actual coordinates
  centerLongitude: 120.9842,
  radiusMeters: 50.0,  // 50 meter radius
  description: 'Main bus terminal',
);

geofenceService.addGeofence(busStop);

// Add a polygonal geofence (terminal area)
final terminal = Geofence.polygonal(
  id: 'terminal_001',
  name: 'City Terminal',
  type: GeofenceType.terminal,
  coordinates: [
    GeofenceCoordinate(latitude: 14.5995, longitude: 120.9842),
    GeofenceCoordinate(latitude: 14.6000, longitude: 120.9842),
    GeofenceCoordinate(latitude: 14.6000, longitude: 120.9850),
    GeofenceCoordinate(latitude: 14.5995, longitude: 120.9850),
  ],
);

geofenceService.addGeofence(terminal);
```

### 2. Loading Geofences from Database (When Ready)

In `geofence_service_dock.dart`, replace the `getActiveGeofences()` method:

```dart
@override
Future<List<Geofence>> getActiveGeofences() async {
  // Load from Supabase/database
  final response = await SupabaseClientService.client
      .from('geofences')
      .select('*')
      .eq('is_active', true);
  
  return (response as List)
      .map((json) => Geofence.fromJson(json))
      .toList();
}
```

### 3. Monitoring Geofences for a Vehicle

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

### 4. Checking if Location is in a Geofence

```dart
final geofenceService = GeofenceServiceDock();

// Check if location is in any geofence
final matchingGeofences = await geofenceService.checkLocationInGeofences(
  latitude: 14.5995,
  longitude: 120.9842,
);

if (matchingGeofences.isNotEmpty) {
  print('Location is in: ${matchingGeofences.map((g) => g.name).join(", ")}');
}

// Check specific geofence
final isInTerminal = await geofenceService.isLocationInGeofence(
  geofenceId: 'terminal_001',
  latitude: 14.5995,
  longitude: 120.9842,
);
```

### 5. Getting Geofence Events History

```dart
final events = await geofenceService.getGeofenceEvents(
  vehicleId: 'vehicle_001',
  startDate: DateTime.now().subtract(Duration(days: 7)),
  limit: 100,
);

for (final event in events) {
  print('${event.timestamp}: ${event.eventType} - ${event.geofenceName}');
}
```

## Database Schema (When Ready)

Create a `geofences` table in Supabase:

```sql
CREATE TABLE geofences (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  type TEXT NOT NULL, -- 'bus_stop', 'terminal', 'depot', etc.
  shape JSONB NOT NULL, -- Store shape data (circular or polygonal)
  description TEXT,
  is_active BOOLEAN DEFAULT true,
  created_at TIMESTAMP DEFAULT NOW(),
  updated_at TIMESTAMP,
  metadata JSONB
);
```

## Integration Points

1. **Fare Deduction**: Use geofences to trigger fare zone changes
2. **Vehicle Tracking**: Monitor when vehicles enter/exit terminals
3. **Notifications**: Alert passengers when approaching stops
4. **Analytics**: Track vehicle movements and passenger patterns

## Next Steps

1. ✅ Structure is ready
2. ⏳ Add geofence data (coordinates, names, types)
3. ⏳ Integrate with database/API
4. ⏳ Connect to vehicle tracking
5. ⏳ Implement use cases (fare zones, notifications, etc.)

The framework is complete and ready to use once you have the geofence data!

