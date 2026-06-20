import 'dart:convert';
import 'dart:async';
import 'dart:math' as math;
import 'package:http/http.dart' as http;
import 'package:go_fare/core/constants/esp32_config.dart';
import 'package:go_fare/core/features/hardware/domain/entities/gps_location.dart';
import 'package:go_fare/core/features/hardware/domain/entities/vehicle_tracking.dart';
import 'package:go_fare/core/constants/geolinker_config.dart';
import 'package:go_fare/core/constants/auto_tap_out_coordinates.dart';
import 'package:go_fare/core/features/geofencing/data/services/geofence_service_dock.dart';
import 'package:go_fare/core/features/geofencing/domain/entities/geofence.dart';
import 'package:go_fare/core/features/fare/data/services/fare_deduction_service_dock.dart';
import 'package:go_fare/core/features/hardware/domain/entities/card_tap_event.dart';

class GPSTrackingService {
  static const String _baseUrl = GeoLinkerConfig.apiBaseUrl;
  static const String _geoLinkerEndpoint = GeoLinkerConfig.apiEndpoint;

  final Map<String, StreamController<GPSLocation>> _locationStreams = {};
  final Map<String, Timer> _trackingTimers = {};

  // Movement detection to reduce API usage
  // Only send updates when device moves at least this distance (in meters)
  static const double _minMovementDistance = 10.0; // 10 meters
  // Minimum speed threshold (km/h) - if speed is above this, always send update
  static const double _minSpeedThreshold = 5.0; // 5 km/h

  // Store last sent location for each vehicle to detect movement
  final Map<String, GPSLocation?> _lastSentLocations = {};

  // Geofence monitoring
  final GeofenceServiceDock _geofenceService = GeofenceServiceDock();
  final FareDeductionServiceDock _fareDeductionService =
      FareDeductionServiceDock();

  /// Geofence IDs for which we already ran auto tap-out while still inside the
  /// zone. Cleared when GPS shows the device left that zone (prevents duplicate
  /// processing on every poll; allows a new run after leaving and re-entering).
  final Set<String> _autoTapOutProcessedGeofenceIds = {};

  /// Initialize GPS tracking for a vehicle
  Future<bool> initializeVehicleTracking({
    required String vehicleId,
    required String vehicleNumber,
    required String driverName,
  }) async {
    try {
      print(
          'GPSTrackingService: 🚀 Initializing tracking for vehicle $vehicleId');
      print('GPSTrackingService:   Vehicle Number: $vehicleNumber');
      print('GPSTrackingService:   Driver Name: $driverName');

      // Stop existing tracking for this vehicle if any
      if (_trackingTimers.containsKey(vehicleId)) {
        print(
            'GPSTrackingService: ⚠️ Stopping existing tracking for $vehicleId');
        _trackingTimers[vehicleId]?.cancel();
        _trackingTimers.remove(vehicleId);
      }

      // Create location stream for this vehicle
      if (!_locationStreams.containsKey(vehicleId)) {
        _locationStreams[vehicleId] = StreamController<GPSLocation>.broadcast();
      }

      // Start periodic location updates (every 60 seconds to reduce API usage)
      // Updates will only be sent if device has moved significantly
      _trackingTimers[vehicleId] = Timer.periodic(
        const Duration(seconds: 60), // Increased from 30 to 60 seconds
        (timer) {
          print(
              'GPSTrackingService: 🔄 Timer tick - checking location for $vehicleId');
          _updateVehicleLocation(vehicleId);
        },
      );

      // Send initial location immediately
      print('GPSTrackingService: 📍 Sending initial location...');
      await _updateVehicleLocation(vehicleId);

      print(
          'GPSTrackingService: ✅ Tracking initialized for vehicle $vehicleId');
      print(
          'GPSTrackingService:   Updates will be sent every 60 seconds (reduced API usage)');
      print(
          'GPSTrackingService:   Movement detection: Only sends when device moves ${_minMovementDistance}m or speed > ${_minSpeedThreshold}km/h');
      print('GPSTrackingService:   Device ID in GeoLinker: GoFare_$vehicleId');
      return true;
    } catch (e, stackTrace) {
      print('GPSTrackingService: ❌ Failed to initialize tracking: $e');
      print('GPSTrackingService:   Stack Trace: $stackTrace');
      return false;
    }
  }

  /// Stop GPS tracking for a vehicle
  Future<void> stopVehicleTracking(String vehicleId) async {
    print('GPSTrackingService: Stopping tracking for vehicle $vehicleId');

    _trackingTimers[vehicleId]?.cancel();
    _trackingTimers.remove(vehicleId);

    await _locationStreams[vehicleId]?.close();
    _locationStreams.remove(vehicleId);

    // Clear last sent location
    _lastSentLocations.remove(vehicleId);

    print('GPSTrackingService: Tracking stopped for vehicle $vehicleId');
  }

  /// Get location stream for a vehicle
  Stream<GPSLocation>? getLocationStream(String vehicleId) {
    return _locationStreams[vehicleId]?.stream;
  }

  /// Calculate distance between two coordinates using Haversine formula
  double _calculateDistance(
      double lat1, double lon1, double lat2, double lon2) {
    const double earthRadius = 6371000; // Earth radius in meters
    final dLat = _degreesToRadians(lat2 - lat1);
    final dLon = _degreesToRadians(lon2 - lon1);

    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degreesToRadians(lat1)) *
            math.cos(_degreesToRadians(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.asin(math.sqrt(a));

    return earthRadius * c;
  }

  double _degreesToRadians(double degrees) {
    return degrees * (math.pi / 180.0);
  }

  /// Update vehicle location (only real GPS data from ESP32)
  /// Only sends to GeoLinker if device has moved significantly to reduce API usage
  Future<void> _updateVehicleLocation(String vehicleId) async {
    try {
      print(
          'GPSTrackingService: 🔍 Fetching GPS data from ESP32 for $vehicleId...');

      // Only get real GPS data from ESP32 - no simulation fallback
      final realLocation = await _getRealGPSData(vehicleId: vehicleId);
      if (realLocation != null) {
        // Double-check coordinates are valid before sending to GeoLinker
        if (realLocation.latitude != 0.0 &&
            realLocation.longitude != 0.0 &&
            realLocation.latitude >= -90.0 &&
            realLocation.latitude <= 90.0 &&
            realLocation.longitude >= -180.0 &&
            realLocation.longitude <= 180.0) {
          // Check if we should send this update (movement detection to reduce API usage)
          final lastLocation = _lastSentLocations[vehicleId];
          bool shouldSend = false;

          if (lastLocation == null) {
            // First location - always send
            shouldSend = true;
            print(
                'GPSTrackingService: 📍 First location - sending to GeoLinker');
          } else {
            // Calculate distance moved
            final distance = _calculateDistance(
              lastLocation.latitude,
              lastLocation.longitude,
              realLocation.latitude,
              realLocation.longitude,
            );

            // Check speed
            final speed = realLocation.speed;

            // Send if: moved at least MIN_MOVEMENT_DISTANCE meters OR speed is above threshold
            if (distance >= _minMovementDistance ||
                speed >= _minSpeedThreshold) {
              shouldSend = true;
              print(
                  'GPSTrackingService: 📍 Movement detected - Distance: ${distance.toStringAsFixed(1)}m, Speed: ${speed.toStringAsFixed(1)}km/h - Sending to GeoLinker');
            } else {
              // Device is stationary - skip update to reduce API usage
              print(
                  'GPSTrackingService: ⏸️ Device stationary - Distance: ${distance.toStringAsFixed(1)}m, Speed: ${speed.toStringAsFixed(1)}km/h - Skipping update (reducing API usage)');
            }
          }

          // Always check geofences (even when stationary) to detect end of route
          await _checkGeofencesAndAutoTapOut(realLocation);

          if (shouldSend) {
            // Send to CircuitDigest GeoLinker
            final sent =
                await _sendLocationToGeoLinker(vehicleId, realLocation);

            if (sent) {
              // Store last sent location
              _lastSentLocations[vehicleId] = realLocation;

              // Emit to stream only after successful GeoLinker send
              _locationStreams[vehicleId]?.add(realLocation);

              print(
                  'GPSTrackingService: ✅ Successfully updated location in GeoLinker for $vehicleId: ${realLocation.latitude}, ${realLocation.longitude}');
            } else {
              print(
                  'GPSTrackingService: ⚠️ Failed to send location to GeoLinker for vehicle $vehicleId - will retry on next check');
            }
          }
        } else {
          print(
              'GPSTrackingService: ⚠️ Invalid coordinates detected (${realLocation.latitude}, ${realLocation.longitude}) - not sending to GeoLinker');
        }
        return;
      }

      // ESP32 not available - no GPS data
      print(
          'GPSTrackingService: ⚠️ ESP32 not available or no valid GPS data - will retry in 10 seconds');
    } catch (e, stackTrace) {
      print(
          'GPSTrackingService: ❌ Failed to update location for vehicle $vehicleId: $e');
      print('GPSTrackingService:   Stack Trace: $stackTrace');
    }
  }

  /// Get real GPS data from ESP32
  Future<GPSLocation?> _getRealGPSData({String? vehicleId}) async {
    try {
      // Use configured ESP32 GPS URLs: primary first, then alternatives.
      final List<String> possibleUrls = [
        ESP32Config.gpsUrl,
        ...ESP32Config.alternativeGpsUrls,
      ];

      int timeoutCount = 0;
      for (String esp32Url in possibleUrls) {
        try {
          print('GPSTrackingService: 🔍 Trying to connect to $esp32Url');

          final response = await http
              .get(
                Uri.parse(esp32Url),
              )
              .timeout(const Duration(
                  seconds: ESP32Config.connectionTimeoutSeconds));

          if (response.statusCode == 200) {
            final data = jsonDecode(response.body);
            print(
                'GPSTrackingService: Successfully connected to ESP32 at $esp32Url');
            print('GPSTrackingService: Received GPS data: $data');

            if (data['gps_available'] == true && data['gps_data'] != null) {
              final gpsData = data['gps_data'];
              final lat = gpsData['latitude']?.toDouble();
              final lng = gpsData['longitude']?.toDouble();

              // Validate coordinates - must not be null, 0.0, or invalid
              if (lat != null &&
                  lng != null &&
                  lat != 0.0 &&
                  lng != 0.0 &&
                  lat >= -90.0 &&
                  lat <= 90.0 &&
                  lng >= -180.0 &&
                  lng <= 180.0) {
                print(
                    'GPSTrackingService: Valid GPS coordinates received - lat: $lat, lng: $lng');
                return GPSLocation(
                  latitude: lat,
                  longitude: lng,
                  timestamp: DateTime.now(),
                  accuracy: gpsData['accuracy']?.toDouble() ?? 10.0,
                  speed: gpsData['speed']?.toDouble() ?? 0.0,
                  heading: gpsData['heading']?.toDouble() ?? 0.0,
                  deviceId: vehicleId ?? 'unknown',
                  metadata: {
                    'source': 'esp32_neo6mv2',
                    'satellites': gpsData['satellites']?.toString() ?? '0',
                  },
                );
              } else {
                print(
                    'GPSTrackingService: Invalid GPS coordinates - lat: $lat, lng: $lng');
                print(
                    'GPSTrackingService: Skipping invalid GPS data (likely 0.0,0.0 or null)');
                // Return null so GeoLinker doesn't receive invalid data
              }
            } else {
              print('GPSTrackingService: GPS not available or no GPS data');
              if (data['message'] != null) {
                print('GPSTrackingService: Message: ${data['message']}');
              }
              if (data['satellites'] != null) {
                print('GPSTrackingService: Satellites: ${data['satellites']}');
              }
            }
          } else {
            print(
                'GPSTrackingService: ESP32 at $esp32Url responded with status: ${response.statusCode}');
          }
        } catch (e) {
          // Handle timeout errors gracefully - they're expected if ESP32 is not available
          if (e is TimeoutException) {
            timeoutCount++;
            // Only log timeout once at the end if all attempts failed
            continue;
          } else {
            print('GPSTrackingService: ⚠️ Failed to connect to $esp32Url: $e');
          }
        }
      }

      // Only log a summary message if all attempts failed
      if (timeoutCount > 0) {
        print(
            'GPSTrackingService: ⚠️ ESP32 GPS not available - tried ${possibleUrls.length} configured URL(s) (all timed out)');
        print(
            'GPSTrackingService: 💡 Make sure ESP32 is powered on, connected to WiFi, and running the server');
      } else {
        print(
            'GPSTrackingService: Could not connect to ESP32 on any known IP address');
      }
      return null;
    } catch (e) {
      print('GPSTrackingService: Error in _getRealGPSData: $e');
      return null;
    }
  }

  /// GeoLinker expects `YYYY-MM-DD HH:MM:SS` and array fields per official API.
  static String _geoLinkerTimestamp(DateTime dt) {
    final t = dt.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  /// Send location data to CircuitDigest GeoLinker
  Future<bool> _sendLocationToGeoLinker(
      String vehicleId, GPSLocation location) async {
    try {
      final url = Uri.parse('$_baseUrl$_geoLinkerEndpoint');

      final deviceId = GeoLinkerConfig.resolvePostDeviceId(vehicleId);

      // Body format matches Circuit-Digest GeoLinker library / README
      // https://github.com/Circuit-Digest/GeoLinker
      final payload = {
        'device_id': deviceId,
        'timestamp': [_geoLinkerTimestamp(location.timestamp)],
        'lat': [location.latitude],
        'long': [location.longitude],
        'payload': [
          {
            'accuracy': location.accuracy,
            'speed': location.speed,
            'heading': location.heading,
            'source': 'go_fare_app',
            'mode': 'realtime',
            'vehicle_id': vehicleId,
            'hardware': 'neo6mv2',
          }
        ],
      };

      print('GPSTrackingService: 📤 Sending to GeoLinker...');
      print('GPSTrackingService:   Device ID: $deviceId');
      print(
          'GPSTrackingService:   Location: ${location.latitude}, ${location.longitude}');
      print(
          'GPSTrackingService:   Timestamp: ${_geoLinkerTimestamp(location.timestamp)}');

      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': GeoLinkerConfig.apiKey,
        },
        body: jsonEncode(payload),
      );

      print('GPSTrackingService:   Response Status: ${response.statusCode}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        final responseBody = response.body;
        print('GPSTrackingService: ✅ Location sent to GeoLinker successfully');
        if (responseBody.isNotEmpty) {
          print('GPSTrackingService:   Response: $responseBody');
        }
        return true;
      } else if (response.statusCode == 429) {
        // Rate limiting - too many requests
        print(
            'GPSTrackingService: ⚠️ Rate limit exceeded (HTTP 429) - Too many requests');
        print(
            'GPSTrackingService:   GeoLinker API is rate limiting. Update interval may be too frequent.');
        print(
            'GPSTrackingService:   This location update will be skipped. Next update will be sent after the interval.');

        // Try to parse error message
        try {
          final errorData = jsonDecode(response.body);
          if (errorData['message'] != null) {
            print(
                'GPSTrackingService:   Error Message: ${errorData['message']}');
          }
          // Check if there's a retry-after header or message
          if (errorData['retry_after'] != null) {
            print(
                'GPSTrackingService:   Retry after: ${errorData['retry_after']} seconds');
          }
        } catch (_) {
          // Ignore parse errors
        }

        return false;
      } else {
        print(
            'GPSTrackingService: ❌ Failed to send location to GeoLinker: ${response.statusCode}');
        print('GPSTrackingService:   Response Body: ${response.body}');

        // Try to parse error message
        try {
          final errorData = jsonDecode(response.body);
          if (errorData['message'] != null) {
            print(
                'GPSTrackingService:   Error Message: ${errorData['message']}');
          }
        } catch (_) {
          // Ignore parse errors
        }

        return false;
      }
    } catch (e, stackTrace) {
      print('GPSTrackingService: ❌ Error sending location to GeoLinker: $e');
      print('GPSTrackingService:   Stack Trace: $stackTrace');
      return false;
    }
  }

  /// Get vehicle tracking history from GeoLinker
  Future<List<GPSLocation>> getVehicleTrackingHistory({
    required String vehicleId,
    required DateTime startTime,
    required DateTime endTime,
  }) async {
    try {
      final url = Uri.parse('$_baseUrl$_geoLinkerEndpoint/history');

      final queryParams = {
        'device_id': vehicleId,
        'start_time': startTime.toIso8601String(),
        'end_time': endTime.toIso8601String(),
      };

      final response = await http.get(
        url.replace(queryParameters: queryParams),
        headers: {
          'Authorization': GeoLinkerConfig.apiKey,
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final locations = <GPSLocation>[];

        for (final locationData in data['locations'] ?? []) {
          locations.add(GPSLocation.fromJson(locationData));
        }

        print(
            'GPSTrackingService: Retrieved ${locations.length} location records for vehicle $vehicleId');
        return locations;
      } else {
        print(
            'GPSTrackingService: Failed to get tracking history: ${response.statusCode}');
        return [];
      }
    } catch (e) {
      print('GPSTrackingService: Error getting tracking history: $e');
      return [];
    }
  }

  /// Get real-time vehicle locations for map display
  Future<List<VehicleTracking>> getActiveVehicleLocations() async {
    try {
      final url = Uri.parse('$_baseUrl$_geoLinkerEndpoint/active');

      final response = await http.get(
        url,
        headers: {
          'Authorization': GeoLinkerConfig.apiKey,
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final vehicles = <VehicleTracking>[];

        for (final vehicleData in data['vehicles'] ?? []) {
          vehicles.add(VehicleTracking.fromJson(vehicleData));
        }

        print(
            'GPSTrackingService: Retrieved ${vehicles.length} active vehicles');
        return vehicles;
      } else {
        print(
            'GPSTrackingService: Failed to get active vehicles: ${response.statusCode}');
        return [];
      }
    } catch (e) {
      print('GPSTrackingService: Error getting active vehicles: $e');
      return [];
    }
  }

  /// When vehicle GPS is inside any geofence marked for auto tap-out
  /// ([Geofence.triggersAutoTapOutOnEntry]), complete tap-out for every pending
  /// trip (same behavior as before, but configurable per geofence in Supabase).
  ///
  /// Also checks [AutoTapOutCoordinates] (fixed center + radius) so a point
  /// like 13.616298, 123.241392 works without a matching DB row.
  Future<void> _checkGeofencesAndAutoTapOut(GPSLocation location) async {
    try {
      final matching = await _geofenceService.checkLocationInGeofences(
        latitude: location.latitude,
        longitude: location.longitude,
      );

      final autoTapZones =
          matching.where((g) => g.triggersAutoTapOutOnEntry).toList();

      if (AutoTapOutCoordinates.isInsideNagaAutoTapOutZone(
        location.latitude,
        location.longitude,
      )) {
        final already = autoTapZones.any(
          (g) => g.id == AutoTapOutCoordinates.nagaZoneId,
        );
        if (!already) {
          autoTapZones.add(_hardcodedNagaAutoTapGeofence());
        }
      }

      final insideAutoIds = autoTapZones.map((g) => g.id).toSet();

      _autoTapOutProcessedGeofenceIds
          .removeWhere((id) => !insideAutoIds.contains(id));

      for (final zone in autoTapZones) {
        if (_autoTapOutProcessedGeofenceIds.contains(zone.id)) continue;

        print('');
        print('═══════════════════════════════════════════════════════════');
        print('🚌 GPSTrackingService: AUTO TAP-OUT ZONE ENTERED');
        print('GPSTrackingService: Geofence: ${zone.id} (${zone.name})');
        print(
            'GPSTrackingService: Location: ${location.latitude}, ${location.longitude}');
        print(
            'GPSTrackingService: Automatically tapping out all pending trips...');
        print('═══════════════════════════════════════════════════════════');
        print('');

        await _autoTapOutAllPendingPassengers(location, zone);

        _autoTapOutProcessedGeofenceIds.add(zone.id);

        print('GPSTrackingService: ✅ Auto tap-out process completed');
        print('═══════════════════════════════════════════════════════════');
        print('');
      }
    } catch (e) {
      print('GPSTrackingService: ⚠️ Error checking geofences: $e');
    }
  }

  /// Built-in circle at [AutoTapOutCoordinates.nagaLat]/[nagaLon] for auto tap-out.
  Geofence _hardcodedNagaAutoTapGeofence() {
    return Geofence.circular(
      id: AutoTapOutCoordinates.nagaZoneId,
      name: 'Auto tap-out (13.616298, 123.241392)',
      type: GeofenceType.custom,
      centerLatitude: AutoTapOutCoordinates.nagaLat,
      centerLongitude: AutoTapOutCoordinates.nagaLon,
      radiusMeters: AutoTapOutCoordinates.nagaRadiusMeters,
      metadata: const {
        'auto_tap_out': true,
        'hardcoded_coordinates': true,
      },
    );
  }

  /// Automatically tap out all passengers with pending tap-ins
  Future<void> _autoTapOutAllPendingPassengers(
    GPSLocation location,
    Geofence triggeringGeofence,
  ) async {
    try {
      final pendingTapIns = _fareDeductionService.getPendingTapIns();

      if (pendingTapIns.isEmpty) {
        print(
            'GPSTrackingService: No pending tap-ins found - all passengers already tapped out');
        return;
      }

      print(
          'GPSTrackingService: Found ${pendingTapIns.length} passenger(s) with pending tap-ins');

      // Process tap-out for each pending passenger
      for (final entry in pendingTapIns.entries) {
        final userId = entry.key;
        final tapInEvent = entry.value;

        print('');
        print('GPSTrackingService: Processing auto tap-out for user: $userId');
        print('GPSTrackingService: Original tap-in card: ${tapInEvent.cardId}');
        print(
            'GPSTrackingService: Tap-in location: ${tapInEvent.latitude}, ${tapInEvent.longitude}');

        // Create a tap-out event at the end of route location
        final tapOutEvent = CardTapEvent(
          cardId:
              tapInEvent.cardId, // Use the same card that was used for tap-in
          cardType: tapInEvent.cardType,
          timestamp: DateTime.now(),
          location: 'Auto tap-out · ${triggeringGeofence.name}',
          readerId: tapInEvent.readerId ?? 'AUTO_TAP_OUT',
          tapType: 'tap_out',
          latitude: location.latitude,
          longitude: location.longitude,
          gpsTimestamp: location.timestamp,
          metadata: {
            'auto_tap_out': true,
            'reason': 'geofence_auto_tap_out',
            'geofence_id': triggeringGeofence.id,
            'geofence_name': triggeringGeofence.name,
            'original_tap_in_timestamp': tapInEvent.timestamp.toIso8601String(),
          },
        );

        // Process the tap-out through fare deduction service
        final result = await _fareDeductionService.processTapEvent(
          tapEvent: tapOutEvent,
          userId: userId,
        );

        if (result.success) {
          print(
              'GPSTrackingService: ✅ Auto tap-out successful for user $userId');
          print(
              'GPSTrackingService: Fare deducted: ₱${result.fareAmount?.toStringAsFixed(2) ?? "0.00"}');
        } else {
          print('GPSTrackingService: ❌ Auto tap-out failed for user $userId');
          print('GPSTrackingService: Error: ${result.error}');
        }
      }

      print('');
      print(
          'GPSTrackingService: ✅ Completed auto tap-out for all ${pendingTapIns.length} passenger(s)');
    } catch (e, stackTrace) {
      print('GPSTrackingService: ❌ Error in auto tap-out process: $e');
      print('GPSTrackingService: Stack trace: $stackTrace');
    }
  }

  /// Dispose all resources
  void dispose() {
    for (final timer in _trackingTimers.values) {
      timer.cancel();
    }
    _trackingTimers.clear();

    for (final stream in _locationStreams.values) {
      stream.close();
    }
    _locationStreams.clear();
  }
}
