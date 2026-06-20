import 'package:geolocator/geolocator.dart';
import 'package:go_fare/core/features/maps/domain/services/location_service.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';
import 'package:go_fare/core/constants/esp32_config.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

/// Supabase implementation of LocationService
class SupabaseLocationService implements LocationService {
  static const String _userLocationsTable = 'vehicle_locations';
  static const String _locationHistoryTable = 'location_history';

  // ESP32 Configuration
  static const int _esp32TimeoutSeconds = ESP32Config.connectionTimeoutSeconds;

  @override
  Future<Position?> getCurrentLocation() async {
    try {
      // Try ESP32 GPS first (NEO6MV2)
      final esp32Position = await _getESP32GPSLocation();
      if (esp32Position != null) {
        print(
            '📍 Using ESP32 GPS location: ${esp32Position.latitude}, ${esp32Position.longitude}');
        return esp32Position;
      }

      print('⚠️ ESP32 GPS unavailable, falling back to phone GPS');

      // Fallback to phone GPS
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.deniedForever) {
        throw Exception('Location permission permanently denied');
      }

      // Get current position from phone GPS
      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
    } catch (e) {
      print('Error getting current location: $e');
      return null;
    }
  }

  @override
  Future<void> startLocationTracking(String userId) async {
    try {
      final position = await getCurrentLocation();
      if (position == null) {
        throw Exception('Could not get current location');
      }

      // Update user's current location
      await updateUserLocation(userId, position.latitude, position.longitude);

      // Set tracking status
      await SupabaseClientService.client.from(_userLocationsTable).upsert({
        'user_id': userId,
        'latitude': position.latitude,
        'longitude': position.longitude,
        'is_tracking': true,
        'last_updated': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      print('Error starting location tracking: $e');
      rethrow;
    }
  }

  @override
  Future<void> stopLocationTracking(String userId) async {
    try {
      await SupabaseClientService.client.from(_userLocationsTable).update({
        'is_tracking': false,
        'last_updated': DateTime.now().toIso8601String(),
      }).eq('user_id', userId);
    } catch (e) {
      print('Error stopping location tracking: $e');
      rethrow;
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getAllUsersLocations() async {
    try {
      final response = await SupabaseClientService.client
          .from(_userLocationsTable)
          .select('''
            user_id,
            latitude,
            longitude,
            is_tracking,
            last_updated,
            users!inner(name, role)
          ''')
          .eq('is_tracking', true)
          .order('last_updated', ascending: false);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      print('Error getting all users locations: $e');
      return [];
    }
  }

  @override
  Future<void> updateUserLocation(
      String userId, double latitude, double longitude) async {
    try {
      // Update current location
      await SupabaseClientService.client.from(_userLocationsTable).upsert({
        'user_id': userId,
        'latitude': latitude,
        'longitude': longitude,
        'last_updated': DateTime.now().toIso8601String(),
      });

      // Add to location history
      await SupabaseClientService.client.from(_locationHistoryTable).insert({
        'user_id': userId,
        'latitude': latitude,
        'longitude': longitude,
        'timestamp': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      print('Error updating user location: $e');
      rethrow;
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getUserLocationHistory(
      String userId) async {
    try {
      final response = await SupabaseClientService.client
          .from(_locationHistoryTable)
          .select('*')
          .eq('user_id', userId)
          .order('timestamp', ascending: false)
          .limit(100);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      print('Error getting user location history: $e');
      return [];
    }
  }

  @override
  Future<bool> isLocationTrackingEnabled(String userId) async {
    try {
      final response = await SupabaseClientService.client
          .from(_userLocationsTable)
          .select('is_tracking')
          .eq('user_id', userId)
          .maybeSingle();

      return response?['is_tracking'] ?? false;
    } catch (e) {
      print('Error checking location tracking status: $e');
      return false;
    }
  }

  /// Get GPS location from ESP32 NEO6MV2 module
  Future<Position?> _getESP32GPSLocation() async {
    // Try multiple IP addresses
    final urlsToTry = [
      ESP32Config.gpsUrl,
      ...ESP32Config.alternativeGpsUrls,
    ];

    for (final url in urlsToTry) {
      try {
        print('🛰️ Fetching GPS data from ESP32...');
        print('   Trying URL: $url');

        final response = await http.get(
          Uri.parse(url),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
        ).timeout(Duration(seconds: _esp32TimeoutSeconds));

        if (response.statusCode == 200) {
          final data = json.decode(response.body);

          if (data['gps_available'] == true && data['gps_data'] != null) {
            final gpsData = data['gps_data'];

            print('✅ ESP32 GPS data received from: $url');
            print('   Latitude: ${gpsData['latitude']}');
            print('   Longitude: ${gpsData['longitude']}');
            print('   Speed: ${gpsData['speed']} km/h');
            print('   Satellites: ${gpsData['satellites']}');

            // Create Position object from ESP32 GPS data
            return Position(
              latitude: gpsData['latitude']?.toDouble() ?? 0.0,
              longitude: gpsData['longitude']?.toDouble() ?? 0.0,
              timestamp: DateTime.now(),
              accuracy: gpsData['accuracy']?.toDouble() ??
                  ESP32Config.defaultGPSAccuracy,
              altitude: 0.0,
              altitudeAccuracy: 0.0,
              heading: gpsData['heading']?.toDouble() ?? 0.0,
              headingAccuracy: 0.0,
              speed: gpsData['speed']?.toDouble() ?? 0.0,
              speedAccuracy: 0.0,
            );
          } else {
            print('⚠️ ESP32 GPS: No valid GPS fix available');
            print('   Message: ${data['message'] ?? 'Unknown error'}');
            // Continue to next URL
          }
        } else {
          print('❌ ESP32 GPS: HTTP error ${response.statusCode}');
          print('   Response: ${response.body}');
          // Continue to next URL
        }
      } catch (e) {
        print('❌ ESP32 GPS: Connection error - $e');
        print('   URL: $url');
        // Continue to next URL
      }
    }

    print('❌ ESP32 GPS: All connection attempts failed');
    print('   Make sure ESP32 is running and connected to WiFi');
    print('   Tried URLs: ${urlsToTry.join(', ')}');

    return null;
  }
}
