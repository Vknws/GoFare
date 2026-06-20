import 'package:flutter/foundation.dart';
import 'package:go_fare/core/features/fare/domain/services/fare_matrix_service.dart';
import 'package:go_fare/core/features/fare/ltfrb_fare_rounding.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';

/// Dock implementation of FareMatrixService
///
/// This stores fare matrix settings in Supabase database.
/// Each fare matrix update creates a new record with an implementation date.
class FareMatrixServiceDock implements FareMatrixService {
  static final FareMatrixServiceDock _instance =
      FareMatrixServiceDock._internal();
  factory FareMatrixServiceDock() => _instance;
  FareMatrixServiceDock._internal();

  // Cache for current fare matrix values
  double _baseFare = 12.00;
  double _ratePerKm = 2.50;
  double _maxTripDistanceKm = 7.0;
  bool _isInitialized = false;

  // Notifier to notify listeners when fare matrix is updated
  final ValueNotifier<Map<String, double>> _fareMatrixNotifier =
      ValueNotifier<Map<String, double>>({
    'baseFare': 12.00,
    'ratePerKm': 2.50,
    'maxTripDistanceKm': 7.0,
  });

  /// Get a notifier that updates when fare matrix changes
  ValueNotifier<Map<String, double>> get fareMatrixNotifier =>
      _fareMatrixNotifier;

  // Maximum distance for longest trip (in kilometers)
  // This represents the longest possible trip in the system and is now
  // configurable by the Admin via the fare_matrix table.

  // Free distance covered by base fare (first 4km are free)
  static const double _freeDistanceKm = 4.0;

  /// Initialize and load the active fare matrix from database
  Future<void> _initialize() async {
    if (_isInitialized) return;

    try {
      final response = await SupabaseClientService.client
          .from('fare_matrix')
          .select()
          .eq('is_active', true)
          .maybeSingle();

      if (response != null) {
        _baseFare = (response['base_fare'] as num).toDouble();
        _ratePerKm = (response['rate_per_km'] as num).toDouble();
        _maxTripDistanceKm =
            (response['max_trip_distance_km'] as num?)?.toDouble() ?? 7.0;
        _fareMatrixNotifier.value = {
          'baseFare': _baseFare,
          'ratePerKm': _ratePerKm,
          'maxTripDistanceKm': _maxTripDistanceKm,
        };
        print('FareMatrixService: ✅ Loaded active fare matrix from database');
        print(
            'FareMatrixService: Base Fare: ₱$_baseFare, Rate per KM: ₱$_ratePerKm');
      } else {
        print(
            'FareMatrixService: ⚠️ No active fare matrix found, using defaults');
      }
    } catch (e) {
      print('FareMatrixService: ⚠️ Error loading fare matrix: $e');
      print('FareMatrixService: Using default values');
    }

    _isInitialized = true;
  }

  @override
  Future<double> getBaseFare() async {
    await _initialize();

    // Ensure base fare is always valid (greater than 0)
    if (_baseFare <= 0) {
      print(
          'FareMatrixService: ⚠️ WARNING: Base fare is invalid (₱$_baseFare), using default ₱12.00');
      _baseFare = 12.00; // Fallback to default
    }

    return _baseFare;
  }

  @override
  Future<double> getRatePerKm() async {
    await _initialize();
    return _ratePerKm;
  }

  @override
  Future<double> getMaxTripDistanceKm() async {
    await _initialize();
    return _maxTripDistanceKm;
  }

  @override
  Future<void> updateFareMatrix({
    required double baseFare,
    required double ratePerKm,
    required double maxTripDistanceKm,
    String? description,
  }) async {
    // Validate fare matrix values
    if (baseFare <= 0) {
      throw Exception('Base fare must be greater than 0. Provided: ₱$baseFare');
    }
    if (ratePerKm < 0) {
      throw Exception(
          'Rate per kilometer cannot be negative. Provided: ₱$ratePerKm');
    }
    if (maxTripDistanceKm <= 0) {
      throw Exception(
          'Maximum trip distance must be greater than 0. Provided: ${maxTripDistanceKm}km');
    }

    await _initialize();

    try {
      // Get current user ID for created_by field
      final currentUser = SupabaseClientService.client.auth.currentUser;
      final userId = currentUser?.id;

      // Mark all existing active fare matrices as inactive
      await SupabaseClientService.client
          .from('fare_matrix')
          .update({'is_active': false}).eq('is_active', true);

      // Create new fare matrix record with implementation_date = NOW()
      final newFareMatrix = {
        'base_fare': baseFare,
        'rate_per_km': ratePerKm,
        'max_trip_distance_km': maxTripDistanceKm,
        'implementation_date': DateTime.now().toIso8601String(),
        'is_active': true,
        if (userId != null) 'created_by': userId,
        if (description != null) 'description': description,
      };

      await SupabaseClientService.client
          .from('fare_matrix')
          .insert(newFareMatrix);

      // Update cache
      _baseFare = baseFare;
      _ratePerKm = ratePerKm;
      _maxTripDistanceKm = maxTripDistanceKm;

      // Notify listeners that fare matrix has been updated
      _fareMatrixNotifier.value = {
        'baseFare': _baseFare,
        'ratePerKm': _ratePerKm,
        'maxTripDistanceKm': _maxTripDistanceKm,
      };

      print(
          'FareMatrixService: ✅ Updated fare matrix successfully in database');
      print(
          'FareMatrixService: Base Fare: ₱$_baseFare (will be deducted on first tap in)');
      print('FareMatrixService: Rate per KM: ₱$_ratePerKm');
      print('FareMatrixService: Max Trip Distance: $_maxTripDistanceKm km');
      print(
          'FareMatrixService: Implementation Date: ${DateTime.now().toIso8601String()}');
      print(
          'FareMatrixService: 📢 Notified all listeners of fare matrix update');
    } catch (e) {
      print('FareMatrixService: ❌ Error updating fare matrix: $e');
      throw Exception('Failed to update fare matrix: $e');
    }
  }

  @override
  Future<double> getLongestTripFare() async {
    final baseFare = await getBaseFare();
    final ratePerKm = await getRatePerKm();
    // Calculate fare for longest trip: base fare covers first 4km, charge only for distance beyond 4km
    // For example, for 7km trip: base fare + (7 - 4) * rate = base fare + 3km * rate
    final chargeableDistance = _maxTripDistanceKm - _freeDistanceKm;
    final rawFare = baseFare + (chargeableDistance * ratePerKm);
    return roundToLtfrbFare(rawFare);
  }

  /// Get the free distance covered by base fare
  static double getFreeDistanceKm() => _freeDistanceKm;

  /// Get fare matrix history ordered by most recent implementation date.
  ///
  /// This is primarily used by Admin to audit fare changes.
  Future<List<Map<String, dynamic>>> getFareMatrixHistory({
    int limit = 20,
  }) async {
    try {
      final response = await SupabaseClientService.client
          .from('fare_matrix')
          .select('''
            id,
            base_fare,
            rate_per_km,
            max_trip_distance_km,
            implementation_date,
            is_active,
            description,
            created_by
          ''')
          .order('implementation_date', ascending: false)
          .limit(limit);

      return (response as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
    } catch (e) {
      print('FareMatrixService: ❌ Error loading fare matrix history: $e');
      throw Exception('Failed to load fare matrix history: $e');
    }
  }
}
