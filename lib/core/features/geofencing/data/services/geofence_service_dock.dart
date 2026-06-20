import 'dart:async';
import 'package:go_fare/core/features/geofencing/domain/entities/geofence.dart';
import 'package:go_fare/core/features/geofencing/domain/entities/geofence_event.dart';
import 'package:go_fare/core/features/geofencing/domain/services/geofence_service.dart';
import 'package:go_fare/core/features/hardware/domain/entities/gps_location.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';

/// Dock implementation of GeofenceService
///
/// Loads geofences from Supabase database and provides real-time monitoring.
class GeofenceServiceDock implements GeofenceService {
  static final GeofenceServiceDock _instance = GeofenceServiceDock._internal();
  factory GeofenceServiceDock() => _instance;
  GeofenceServiceDock._internal();

  // Cache for geofences (loaded from database)
  List<Geofence>? _cachedGeofences;
  DateTime? _lastCacheUpdate;
  static const _cacheExpiryDuration = Duration(minutes: 5);

  // Store geofence events history
  final List<GeofenceEvent> _geofenceEvents = [];

  // Track which geofences each vehicle/user is currently inside
  final Map<String, Set<String>> _currentGeofences = {};

  // Stream controllers for monitoring
  final Map<String, StreamController<GeofenceEvent>> _monitoringStreams = {};

  /// Load geofences from database
  Future<void> _loadGeofences() async {
    // Check if cache is still valid
    if (_cachedGeofences != null &&
        _lastCacheUpdate != null &&
        DateTime.now().difference(_lastCacheUpdate!) < _cacheExpiryDuration) {
      return;
    }

    try {
      final response = await SupabaseClientService.client
          .from('geofences')
          .select('*')
          .eq('is_active', true);

      _cachedGeofences =
          (response as List).map((json) => Geofence.fromJson(json)).toList();

      _lastCacheUpdate = DateTime.now();
      print(
          'GeofenceService: ✅ Loaded ${_cachedGeofences!.length} active geofences from database');
    } catch (e) {
      print('GeofenceService: ⚠️ Error loading geofences: $e');
      // Keep existing cache if available
      if (_cachedGeofences == null) {
        _cachedGeofences = [];
      }
    }
  }

  /// Clear cache (call this after adding/updating geofences)
  void clearCache() {
    _cachedGeofences = null;
    _lastCacheUpdate = null;
    print('GeofenceService: Cache cleared');
  }

  @override
  Future<List<Geofence>> getActiveGeofences() async {
    await _loadGeofences();
    return _cachedGeofences ?? [];
  }

  @override
  Future<Geofence?> getGeofenceById(String geofenceId) async {
    await _loadGeofences();

    try {
      return _cachedGeofences!
          .firstWhere((g) => g.id == geofenceId && g.isActive);
    } catch (e) {
      // If not found in cache, try database directly
      try {
        final response = await SupabaseClientService.client
            .from('geofences')
            .select('*')
            .eq('id', geofenceId)
            .maybeSingle();

        if (response != null) {
          return Geofence.fromJson(response);
        }
      } catch (e) {
        print('GeofenceService: Error fetching geofence by ID: $e');
      }
      return null;
    }
  }

  @override
  Future<List<Geofence>> getGeofencesByType(GeofenceType type) async {
    await _loadGeofences();

    return _cachedGeofences!
        .where((g) => g.type == type && g.isActive)
        .toList();
  }

  @override
  Future<List<Geofence>> checkLocationInGeofences({
    required double latitude,
    required double longitude,
  }) async {
    await Future.delayed(const Duration(milliseconds: 50));

    final activeGeofences = await getActiveGeofences();
    final matchingGeofences = <Geofence>[];

    for (final geofence in activeGeofences) {
      if (geofence.shape.contains(latitude, longitude)) {
        matchingGeofences.add(geofence);
      }
    }

    return matchingGeofences;
  }

  @override
  Future<bool> isLocationInGeofence({
    required String geofenceId,
    required double latitude,
    required double longitude,
  }) async {
    final geofence = await getGeofenceById(geofenceId);
    if (geofence == null || !geofence.isActive) return false;

    return geofence.shape.contains(latitude, longitude);
  }

  @override
  Stream<GeofenceEvent> monitorGeofences({
    required Stream<GPSLocation> locationStream,
    String? vehicleId,
    String? userId,
  }) {
    final key = _getMonitoringKey(vehicleId: vehicleId, userId: userId);

    // Create stream controller if it doesn't exist
    if (!_monitoringStreams.containsKey(key)) {
      _monitoringStreams[key] = StreamController<GeofenceEvent>.broadcast();
      _currentGeofences[key] = <String>{};
    }

    // Listen to location stream and check geofences
    locationStream.listen((location) {
      _checkGeofencesForLocation(
        location: location,
        vehicleId: vehicleId,
        userId: userId,
      );
    });

    return _monitoringStreams[key]!.stream;
  }

  @override
  void stopMonitoring(String? vehicleId, String? userId) {
    final key = _getMonitoringKey(vehicleId: vehicleId, userId: userId);

    _monitoringStreams[key]?.close();
    _monitoringStreams.remove(key);
    _currentGeofences.remove(key);
  }

  @override
  Future<List<GeofenceEvent>> getGeofenceEvents({
    String? geofenceId,
    String? vehicleId,
    String? userId,
    DateTime? startDate,
    DateTime? endDate,
    int? limit,
  }) async {
    await Future.delayed(const Duration(milliseconds: 100));

    var events = _geofenceEvents;

    // Filter by geofence ID
    if (geofenceId != null) {
      events = events.where((e) => e.geofenceId == geofenceId).toList();
    }

    // Filter by vehicle ID
    if (vehicleId != null) {
      events = events.where((e) => e.vehicleId == vehicleId).toList();
    }

    // Filter by user ID
    if (userId != null) {
      events = events.where((e) => e.userId == userId).toList();
    }

    // Filter by date range
    if (startDate != null) {
      events = events.where((e) => e.timestamp.isAfter(startDate)).toList();
    }
    if (endDate != null) {
      events = events.where((e) => e.timestamp.isBefore(endDate)).toList();
    }

    // Sort by timestamp (newest first)
    events.sort((a, b) => b.timestamp.compareTo(a.timestamp));

    // Apply limit
    if (limit != null && limit > 0) {
      events = events.take(limit).toList();
    }

    return events;
  }

  @override
  Future<void> addGeofenceEvent(GeofenceEvent event) async {
    await Future.delayed(const Duration(milliseconds: 50));

    _geofenceEvents.add(event);

    // Keep only last 1000 events in memory
    if (_geofenceEvents.length > 1000) {
      _geofenceEvents.removeRange(0, _geofenceEvents.length - 1000);
    }
  }

  /// Check geofences for a location and emit events
  Future<void> _checkGeofencesForLocation({
    required GPSLocation location,
    String? vehicleId,
    String? userId,
  }) async {
    final key = _getMonitoringKey(vehicleId: vehicleId, userId: userId);
    final currentGeofences = _currentGeofences[key] ?? <String>{};

    // Check which geofences the location is in
    final matchingGeofences = await checkLocationInGeofences(
      latitude: location.latitude,
      longitude: location.longitude,
    );

    final matchingIds = matchingGeofences.map((g) => g.id).toSet();

    // Check for new entries (in geofence now, but wasn't before)
    for (final geofence in matchingGeofences) {
      if (!currentGeofences.contains(geofence.id)) {
        // Entry event
        final event = GeofenceEvent.entry(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          geofenceId: geofence.id,
          geofenceName: geofence.name,
          location: location,
          vehicleId: vehicleId,
          userId: userId,
        );

        await addGeofenceEvent(event);
        _monitoringStreams[key]?.add(event);
        currentGeofences.add(geofence.id);

        print('📍 GeofenceService: ENTRY - ${geofence.name}');
      }
    }

    // Check for exits (was in geofence before, but not now)
    final exitedGeofences = currentGeofences.difference(matchingIds);
    for (final geofenceId in exitedGeofences) {
      final geofence = await getGeofenceById(geofenceId);
      if (geofence != null) {
        // Exit event
        final event = GeofenceEvent.exit(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          geofenceId: geofence.id,
          geofenceName: geofence.name,
          location: location,
          vehicleId: vehicleId,
          userId: userId,
        );

        await addGeofenceEvent(event);
        _monitoringStreams[key]?.add(event);
        currentGeofences.remove(geofenceId);

        print('📍 GeofenceService: EXIT - ${geofence.name}');
      }
    }

    _currentGeofences[key] = currentGeofences;
  }

  String _getMonitoringKey({String? vehicleId, String? userId}) {
    if (vehicleId != null) return 'vehicle:$vehicleId';
    if (userId != null) return 'user:$userId';
    return 'default';
  }

  /// Add a geofence to the database
  /// Call clearCache() after adding to refresh the cache
  Future<void> addGeofenceToDatabase(Geofence geofence) async {
    try {
      await SupabaseClientService.client.from('geofences').insert({
        'id': geofence.id,
        'name': geofence.name,
        'type': geofence.type.value,
        'shape': geofence.shape.toJson(),
        'description': geofence.description,
        'is_active': geofence.isActive,
        if (geofence.metadata != null) 'metadata': geofence.metadata,
      });

      clearCache(); // Clear cache to reload from database
      print('GeofenceService: ✅ Added geofence to database: ${geofence.name}');
    } catch (e) {
      print('GeofenceService: ❌ Error adding geofence to database: $e');
      rethrow;
    }
  }

  /// Update a geofence in the database
  Future<void> updateGeofenceInDatabase(Geofence geofence) async {
    try {
      await SupabaseClientService.client.from('geofences').update({
        'name': geofence.name,
        'type': geofence.type.value,
        'shape': geofence.shape.toJson(),
        'description': geofence.description,
        'is_active': geofence.isActive,
        if (geofence.metadata != null) 'metadata': geofence.metadata,
      }).eq('id', geofence.id);

      clearCache(); // Clear cache to reload from database
      print(
          'GeofenceService: ✅ Updated geofence in database: ${geofence.name}');
    } catch (e) {
      print('GeofenceService: ❌ Error updating geofence in database: $e');
      rethrow;
    }
  }
}
