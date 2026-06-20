import 'package:go_fare/core/features/fare/domain/services/fare_deduction_service.dart';
import 'package:go_fare/core/features/fare/domain/services/fare_calculation_service.dart';
import 'package:go_fare/core/features/fare/domain/services/fare_matrix_service.dart';
import 'package:go_fare/core/features/fare/data/services/fare_calculation_service_dock.dart';
import 'package:go_fare/core/features/fare/data/services/fare_matrix_service_dock.dart';
import 'package:go_fare/core/features/wallet/domain/repositories/wallet_repository.dart';
import 'package:go_fare/core/features/wallet/domain/data/repositories/wallet_repository_dock.dart';
import 'package:go_fare/core/features/wallet/domain/repositories/transaction_repository.dart';
import 'package:go_fare/core/features/wallet/domain/data/repositories/transaction_repository_dock.dart';
import 'package:go_fare/core/features/wallet/domain/entities/transaction.dart';
import 'package:go_fare/core/features/hardware/domain/entities/card_tap_event.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';
import 'package:go_fare/core/features/auth/domain/entities/app_user.dart';
import 'package:go_fare/core/features/geofencing/data/services/geofence_service_dock.dart';
import 'package:go_fare/core/features/fare/ltfrb_fare_rounding.dart';
import 'package:go_fare/core/features/auth/data/services/discounted_passenger_service.dart';

/// Dock implementation of FareDeductionService
///
/// This service handles fare deduction logic:
/// - Tap in: Deducts fare based on fare matrix (or longest trip if no tap out)
/// - Tap out: Completes fare calculation based on distance
/// - Single tap: Deducts longest trip fare
/// - Missing tap in: Deducts longest trip fare
/// - Missing tap out: Deducts longest trip fare
/// - Applies 20% discount for users with approved discount verification status
class FareDeductionServiceDock implements FareDeductionService {
  final FareCalculationService _fareCalculationService =
      FareCalculationServiceDock();
  final FareMatrixService _fareMatrixService = FareMatrixServiceDock();
  final WalletRepository _walletRepo = WalletRepositoryDock();
  final TransactionRepository _transactionRepo = TransactionRepositoryDock();
  final GeofenceServiceDock _geofenceService = GeofenceServiceDock();
  final DiscountedPassengerService _discountedPassengerService =
      DiscountedPassengerService();

  // Discount rate for approved users (20%)
  static const double _discountRate = 0.20;

  // Track tap-in events per user (not per card) to support multiple cards per user
  // Key: userId, Value: CardTapEvent (the tap-in event)
  final Map<String, CardTapEvent> _tapInEvents = {};

  /// Get user profile to check discount verification status
  Future<AppUser?> _getUserProfile(String userId) async {
    try {
      final response = await SupabaseClientService.client
          .from('users')
          .select()
          .eq('id', userId)
          .maybeSingle();
      if (response == null) return null;
      return AppUser.fromMap(response);
    } catch (e) {
      print('FareDeductionService: Error fetching user profile: $e');
      return null;
    }
  }

  /// Check if user has approved discount (20% discount)
  Future<bool> _hasApprovedDiscount(String userId) async {
    final user = await _getUserProfile(userId);
    if (user == null) return false;
    return _discountedPassengerService.isDiscountCurrentlyValid(user);
  }

  /// Apply discount to fare amount (20% off if approved)
  double _applyDiscount(double fare, bool hasDiscount) {
    if (!hasDiscount) return fare;
    final discountedFare = fare * (1 - _discountRate);
    return discountedFare;
  }

  @override
  Future<FareDeductionResult> processTapEvent({
    required CardTapEvent tapEvent,
    required String userId,
  }) async {
    try {
      // Check if there's already a pending tap-in event for this user (user-based, not card-based)
      // This allows users with multiple cards to tap in with one card and tap out with another
      final hasPendingTapIn = _tapInEvents.containsKey(userId);

      print(
          'FareDeductionService: Processing tap event - Card: ${tapEvent.cardId}, User: $userId, ESP32 Type: ${tapEvent.tapType}');
      print(
          'FareDeductionService: Has pending tap-in for this user: $hasPendingTapIn (user-based tracking)');

      // Smart tap type detection (user-based):
      // - If there's a pending tap-in for this user → treat as tap-out (regardless of ESP32's tap_type or which card is used)
      // - If no pending tap-in → treat as tap-in (or follow ESP32's tap_type)
      // This allows users to tap in with card 1 and tap out with card 2
      if (hasPendingTapIn) {
        // There's a pending tap-in for this user, so this must be a tap-out
        print(
            'FareDeductionService: 🔄 Detected pending tap-in for user $userId → Treating as TAP OUT');
        print(
            'FareDeductionService: Note: User can tap out with a different card than they used for tap-in');
        return await _handleTapOut(tapEvent: tapEvent, userId: userId);
      }

      // No pending tap-in, so this is a tap-in
      // Handle explicit tap in from ESP32
      if (tapEvent.isTapIn) {
        return await _handleTapIn(tapEvent: tapEvent, userId: userId);
      }

      // Handle explicit tap out from ESP32 (shouldn't happen if no tap-in, but handle it)
      if (tapEvent.isTapOut) {
        // ESP32 says tap-out but no tap-in found - treat as tap-in for new passengers
        print(
            'FareDeductionService: ⚠️ ESP32 says tap-out but no tap-in found');
        print(
            'FareDeductionService: Treating as tap-in (appropriate for first tap)');
        return await _handleTapIn(tapEvent: tapEvent, userId: userId);
      }

      // Unknown or null tap type - default to tap-in for new passengers
      // This ensures new passengers get base fare deduction on first tap, not longest trip fare
      print(
          'FareDeductionService: ⚠️ Unknown or null tap type (${tapEvent.tapType}), defaulting to tap-in');
      print(
          'FareDeductionService: This will deduct base fare - appropriate for new passengers');
      return await _handleTapIn(tapEvent: tapEvent, userId: userId);
    } catch (e) {
      print('FareDeductionService: Error processing tap event: $e');
      return FareDeductionResult.failure(error: e.toString());
    }
  }

  /// Handle tap in event
  ///
  /// When passenger taps in:
  /// - Store tap in event for later fare calculation
  /// - If there's a previous tap in without tap out, deduct longest trip first
  /// - Then deduct base fare from fare matrix (set by admin) on first tap in
  Future<FareDeductionResult> _handleTapIn({
    required CardTapEvent tapEvent,
    required String userId,
  }) async {
    final cardId = tapEvent.cardId;

    print('FareDeductionService: ============================================');
    print(
        'FareDeductionService: Processing TAP IN for card: $cardId, User: $userId');
    print(
        'FareDeductionService: User-based tracking: Tap-in stored per user, not per card');

    // Check geofences at tap-in location and capture name for transaction
    String? geofenceName;
    if (tapEvent.latitude != null && tapEvent.longitude != null) {
      try {
        final matchingGeofences =
            await _geofenceService.checkLocationInGeofences(
          latitude: tapEvent.latitude!,
          longitude: tapEvent.longitude!,
        );
        if (matchingGeofences.isNotEmpty) {
          print(
              'FareDeductionService: 📍 Geofence(s) detected at tap-in location:');
          // Use the first geofence name (or combine multiple if needed)
          geofenceName = matchingGeofences.map((g) => g.name).join(', ');
          for (final geofence in matchingGeofences) {
            print(
                'FareDeductionService:    - ${geofence.name} (${geofence.type.value})');
          }
        } else {
          print(
              'FareDeductionService: 📍 No geofence detected at tap-in location');
        }
      } catch (e) {
        print('FareDeductionService: ⚠️ Error checking geofences: $e');
      }
    } else {
      print(
          'FareDeductionService: ⚠️ GPS coordinates not available for geofence check');
    }

    // Check if there's a previous tap in without tap out for this user (user-based check)
    if (_tapInEvents.containsKey(userId)) {
      print(
          'FareDeductionService: ⚠️ Previous tap in found for this user without tap out - deducting longest trip first');
      // Deduct longest trip for the incomplete previous trip
      final previousResult = await _deductLongestTrip(
        userId: userId,
        cardId: cardId,
      );
      if (!previousResult.success) {
        print(
            'FareDeductionService: ❌ Failed to deduct longest trip for previous trip');
        return previousResult;
      }
      print(
          'FareDeductionService: ✅ Longest trip fare deducted for previous incomplete trip');
    } else {
      print(
          'FareDeductionService: ✅ First tap in for this user - proceeding with base fare deduction');
    }

    // Store tap in event by userId (user-based, not card-based)
    // This allows users to tap in with card 1 and tap out with card 2
    _tapInEvents[userId] = tapEvent;
    print(
        'FareDeductionService: Tap in event stored for user $userId (card used: $cardId)');

    // Get base fare (minimum fare for tap in) from fare matrix set by admin
    print('FareDeductionService: Retrieving base fare from fare matrix...');
    final baseFare = await _fareMatrixService.getBaseFare();

    // Validate base fare
    if (baseFare <= 0) {
      print('FareDeductionService: ❌ ERROR: Base fare is invalid (₱$baseFare)');
      print('FareDeductionService: Base fare must be greater than 0');
      _tapInEvents.remove(userId); // Remove by userId (user-based)
      return FareDeductionResult.failure(
        error:
            'Invalid base fare: ₱$baseFare. Please contact admin to set a valid base fare.',
      );
    }

    // Check if user has approved discount
    final hasDiscount = await _hasApprovedDiscount(userId);
    final discountedBaseFareRaw = _applyDiscount(baseFare, hasDiscount);
    final discountedBaseFare = roundToLtfrbFare(discountedBaseFareRaw);
    final discountAmount = baseFare - discountedBaseFareRaw;

    print(
        'FareDeductionService: Base fare retrieved: ₱$baseFare (set by admin via fare matrix)');
    if (hasDiscount) {
      print(
          'FareDeductionService: ✅ Discount Applied: 20% off (₱${discountAmount.toStringAsFixed(2)} pre-LTFRB rounding)');
      print(
          'FareDeductionService: Original base fare: ₱${baseFare.toStringAsFixed(2)}');
      print(
          'FareDeductionService: Discounted base fare (raw): ₱${discountedBaseFareRaw.toStringAsFixed(2)}');
    }
    if (discountedBaseFare != discountedBaseFareRaw) {
      print(
          'FareDeductionService: LTFRB rounding (nearest ₱0.25): ₱${discountedBaseFareRaw.toStringAsFixed(2)} → ₱${discountedBaseFare.toStringAsFixed(2)}');
    }
    print('');
    print('💳 DEDUCTING BASE FARE FROM PASSENGER WALLET...');
    print(
        '   Amount: ₱${discountedBaseFare.toStringAsFixed(2)}${hasDiscount ? ' (with 20% discount, LTFRB-rounded)' : ' (LTFRB-rounded)'}');
    print('   User ID: $userId');
    print('   Card ID: $cardId');
    print('');

    // Deduct base fare on tap in (with discount if applicable)
    try {
      await _walletRepo.deduct(
        userId: userId,
        amount: discountedBaseFare,
        description: hasDiscount
            ? 'Tap In - Base Fare (20% Discount Applied)'
            : 'Tap In - Base Fare',
        cardId: cardId,
        geofenceName: geofenceName,
      );
      print('');
      print(
          'FareDeductionService: ✅ SUCCESS: Base fare ₱${discountedBaseFare.toStringAsFixed(2)} deducted on tap in${hasDiscount ? ' (20% discount applied)' : ''}');
      if (hasDiscount) {
        print(
            'FareDeductionService: Discount vs full base (pre-rounding): ₱${discountAmount.toStringAsFixed(2)}');
      }
      print('FareDeductionService: Card: $cardId, User: $userId');
      print(
          'FareDeductionService: ============================================');
      print('');

      return FareDeductionResult.success(
        fareAmount: discountedBaseFare,
        message: hasDiscount
            ? 'Base fare ₱${discountedBaseFare.toStringAsFixed(2)} deducted on tap in (20% discount applied)'
            : 'Base fare ₱${discountedBaseFare.toStringAsFixed(2)} deducted on tap in',
      );
    } catch (e) {
      // Remove tap in event if deduction failed (user-based)
      _tapInEvents.remove(userId);
      print(
          'FareDeductionService: ❌ FAILED: Could not deduct base fare ₱$baseFare');
      print('FareDeductionService: Error: $e');
      print(
          'FareDeductionService: Tap in event removed due to deduction failure');
      print(
          'FareDeductionService: ============================================');
      return FareDeductionResult.failure(error: e.toString());
    }
  }

  /// Handle tap out event
  ///
  /// When passenger taps out:
  /// - Calculate distance between tap in and tap out
  /// - Calculate fare based on distance
  /// - If already deducted base fare, adjust to full fare
  /// - If no tap in found, deduct longest trip
  Future<FareDeductionResult> _handleTapOut({
    required CardTapEvent tapEvent,
    required String userId,
  }) async {
    final cardId = tapEvent.cardId;

    print('');
    print('═══════════════════════════════════════════════════════════');
    print('FareDeductionService: Processing TAP OUT');
    print('FareDeductionService: Card ID: $cardId');
    print('FareDeductionService: User ID: $userId');
    print(
        'FareDeductionService: User-based tracking: Looking for tap-in by userId');
    print(
        'FareDeductionService: Note: User can tap out with a different card than tap-in');

    // Check geofences at tap-out location and capture name for transaction
    String? geofenceName;
    if (tapEvent.latitude != null && tapEvent.longitude != null) {
      try {
        final matchingGeofences =
            await _geofenceService.checkLocationInGeofences(
          latitude: tapEvent.latitude!,
          longitude: tapEvent.longitude!,
        );
        if (matchingGeofences.isNotEmpty) {
          print(
              'FareDeductionService: 📍 Geofence(s) detected at tap-out location:');
          // Use the first geofence name (or combine multiple if needed)
          geofenceName = matchingGeofences.map((g) => g.name).join(', ');
          for (final geofence in matchingGeofences) {
            print(
                'FareDeductionService:    - ${geofence.name} (${geofence.type.value})');
          }
        } else {
          print(
              'FareDeductionService: 📍 No geofence detected at tap-out location');
        }
      } catch (e) {
        print('FareDeductionService: ⚠️ Error checking geofences: $e');
      }
    } else {
      print(
          'FareDeductionService: ⚠️ GPS coordinates not available for geofence check');
    }

    // Check if there's a tap in event for this user (user-based lookup)
    final tapInEvent = _tapInEvents[userId];

    if (tapInEvent == null) {
      // No tap in found for this user
      // Check if this is a fresh session (no tap-in events at all)
      // If so, treat this as a tap-in instead of deducting longest trip fare
      final isFreshSession = _tapInEvents.isEmpty;

      if (isFreshSession) {
        // Fresh session - this is likely a new passenger's first tap
        // Treat it as tap-in instead of tap-out to deduct base fare
        print('');
        print(
            'FareDeductionService: ⚠️ NO TAP IN FOUND for user $userId, but this appears to be a fresh session');
        print(
            'FareDeductionService: Treating tap-out as tap-in for new passenger');
        print(
            'FareDeductionService: This will deduct base fare (appropriate for first tap)');
        print('═══════════════════════════════════════════════════════════');
        print('');
        return await _handleTapIn(tapEvent: tapEvent, userId: userId);
      } else {
        // There are other tap-in events, but not for this user
        // This is a genuine tap-out without tap-in - deduct longest trip
        print('');
        print('FareDeductionService: ⚠️ NO TAP IN FOUND for user $userId');
        print(
            'FareDeductionService: Available tap-in events (user IDs): ${_tapInEvents.keys}');
        print('FareDeductionService: This could happen if:');
        print(
            'FareDeductionService:   1. User tapped out without tapping in first');
        print('FareDeductionService:   2. Tap-in event was lost/cleared');
        print(
            'FareDeductionService:   3. App was restarted between tap-in and tap-out');
        print(
            'FareDeductionService: Deducting longest trip fare (base fare + 3km chargeable distance)');
        print('═══════════════════════════════════════════════════════════');
        print('');
        return await _deductLongestTrip(userId: userId, cardId: cardId);
      }
    }

    print('FareDeductionService: ✅ Tap-in event found for user $userId');
    print(
        'FareDeductionService: Tap-in card: ${tapInEvent.cardId}, Tap-out card: $cardId');
    print(
        'FareDeductionService: Tap-in GPS: lat=${tapInEvent.latitude}, lon=${tapInEvent.longitude}');
    print(
        'FareDeductionService: Tap-out GPS: lat=${tapEvent.latitude}, lon=${tapEvent.longitude}');

    // Calculate distance between tap in and tap out
    double? distanceKm;

    if (tapInEvent.latitude != null &&
        tapInEvent.longitude != null &&
        tapEvent.latitude != null &&
        tapEvent.longitude != null) {
      // Calculate distance using GPS coordinates
      distanceKm = _fareCalculationService.calculateDistance(
        tapInEvent.latitude!,
        tapInEvent.longitude!,
        tapEvent.latitude!,
        tapEvent.longitude!,
      );
      print('FareDeductionService: ✅ GPS coordinates available');
      print(
          'FareDeductionService: Calculated distance: ${distanceKm.toStringAsFixed(2)} km');
    } else {
      // GPS coordinates not available - use longest trip fare
      // Note: tap-in event exists, so base fare was already deducted
      print('');
      print('FareDeductionService: ⚠️ GPS COORDINATES NOT AVAILABLE');
      print(
          'FareDeductionService: Tap-in GPS: lat=${tapInEvent.latitude}, lon=${tapInEvent.longitude}');
      print(
          'FareDeductionService: Tap-out GPS: lat=${tapEvent.latitude}, lon=${tapEvent.longitude}');
      print(
          'FareDeductionService: Cannot calculate distance without GPS coordinates');
      print(
          'FareDeductionService: Base fare already deducted on tap-in, deducting only additional fare (₱7.50)');
      print('═══════════════════════════════════════════════════════════');
      print('');
      // Don't remove tap-in event yet - let _deductLongestTrip handle it
      // so it can detect that base fare was already deducted
      return await _deductLongestTrip(userId: userId, cardId: cardId);
    }

    // Get fare matrix values
    final baseFare = await _fareMatrixService.getBaseFare();
    final ratePerKm = await _fareMatrixService.getRatePerKm();
    const freeDistanceKm = 4.0; // First 4km are covered by base fare

    // Check if user has approved discount
    final hasDiscount = await _hasApprovedDiscount(userId);

    // Discounted base matching tap-in deduction (LTFRB nearest ₱0.25)
    final discountedBaseFare =
        roundToLtfrbFare(_applyDiscount(baseFare, hasDiscount));

    // Calculate chargeable distance (distance beyond the free 4km)
    final chargeableDistance =
        (distanceKm - freeDistanceKm).clamp(0.0, double.infinity);

    // Calculate additional fare: only charge for distance beyond 4km
    final additionalFareBeforeDiscount = chargeableDistance * ratePerKm;

    // Apply discount to additional fare if user has approved discount
    final additionalFareBeforeLtfrb =
        _applyDiscount(additionalFareBeforeDiscount, hasDiscount);
    final discountAmount =
        additionalFareBeforeDiscount - additionalFareBeforeLtfrb;

    // LTFRB: nearest 25 centavos (not whole-peso floor)
    final additionalFare = roundToLtfrbFare(additionalFareBeforeLtfrb);

    // Total fare = discounted base (tap-in) + LTFRB-rounded additional
    final totalFare = discountedBaseFare + additionalFare;

    print('FareDeductionService: Fare Calculation:');
    print(
        'FareDeductionService:   Total Distance: ${distanceKm.toStringAsFixed(2)} km');
    print(
        'FareDeductionService:   Free Distance (covered by base fare): ${freeDistanceKm.toStringAsFixed(2)} km');
    print(
        'FareDeductionService:   Chargeable Distance: ${chargeableDistance.toStringAsFixed(2)} km');
    if (hasDiscount) {
      print(
          'FareDeductionService:   ✅ Discount Status: APPROVED (20% discount applied)');
    }
    print(
        'FareDeductionService:   Base Fare (already deducted on tap-in): ₱${discountedBaseFare.toStringAsFixed(2)}${hasDiscount ? ' (with 20% discount, original: ₱${baseFare.toStringAsFixed(2)})' : ''}');
    print(
        'FareDeductionService:   Rate per KM: ₱${ratePerKm.toStringAsFixed(2)}');
    if (hasDiscount && chargeableDistance > 0) {
      print(
          'FareDeductionService:   Additional Fare (before discount): ₱${additionalFareBeforeDiscount.toStringAsFixed(2)}');
      print(
          'FareDeductionService:   Discount on Additional Fare: ₱${discountAmount.toStringAsFixed(2)} (20%)');
    }
    if (additionalFareBeforeLtfrb != additionalFare) {
      print(
          'FareDeductionService:   Additional Fare (before LTFRB): ₱${additionalFareBeforeLtfrb.toStringAsFixed(2)}');
      print(
          'FareDeductionService:   Additional Fare (LTFRB nearest ₱0.25): ₱${additionalFare.toStringAsFixed(2)}');
    } else {
      print(
          'FareDeductionService:   Additional Fare: ₱${additionalFare.toStringAsFixed(2)}${hasDiscount ? ' (with 20% discount)' : ''}');
    }
    print(
        'FareDeductionService:   Total Fare: ₱${totalFare.toStringAsFixed(2)}${hasDiscount ? ' (with 20% discount)' : ''}');

    if (additionalFare > 0) {
      // Deduct additional fare
      try {
        await _walletRepo.deduct(
          userId: userId,
          amount: additionalFare,
          description: hasDiscount
              ? 'Tap Out - Distance Fare (20% Discount Applied)'
              : 'Tap Out - Distance Fare',
          cardId: tapEvent.cardId,
          geofenceName: geofenceName,
        );
        print('');
        print(
            'FareDeductionService: ✅ Deducted additional fare ₱${additionalFare.toStringAsFixed(2)} on tap out${hasDiscount ? ' (20% discount applied, LTFRB-rounded)' : ' (LTFRB-rounded)'}');
        if (hasDiscount && discountAmount > 0) {
          print(
              'FareDeductionService: Discount saved on additional fare: ₱${discountAmount.toStringAsFixed(2)}');
        }
        print(
            'FareDeductionService: Total fare for trip: ₱${totalFare.toStringAsFixed(2)}${hasDiscount ? ' (with 20% discount)' : ''}');
        print(
            'FareDeductionService:   - Base fare (tap-in, covers first 4km): ₱${discountedBaseFare.toStringAsFixed(2)}${hasDiscount ? ' (discounted from ₱${baseFare.toStringAsFixed(2)})' : ''}');
        print(
            'FareDeductionService:   - Additional fare (tap-out, ${chargeableDistance.toStringAsFixed(2)} km beyond 4km): ₱${additionalFare.toStringAsFixed(2)}${hasDiscount ? ' (discounted, LTFRB-rounded)' : ' (LTFRB-rounded)'}');
        print('═══════════════════════════════════════════════════════════');
        print('');
      } catch (e) {
        // If deduction fails, we've already deducted base fare
        // Remove tap in event (user-based)
        _tapInEvents.remove(userId);
        return FareDeductionResult.failure(
          error: 'Failed to deduct additional fare: ${e.toString()}',
        );
      }
    } else {
      // Distance is 4km or less - base fare already covers it
      // Still record a tap-out transaction with amount 0 to track the tap-out event
      print('');
      print(
          'FareDeductionService: ℹ️ Distance ${distanceKm.toStringAsFixed(2)} km is within free 4km');
      print(
          'FareDeductionService: Base fare ₱${baseFare.toStringAsFixed(2)} already covers this trip');
      print('FareDeductionService: No additional fare to deduct');
      print(
          'FareDeductionService: Recording tap-out transaction (amount: ₱0.00)');

      try {
        // Record tap-out transaction with amount 0
        final tapOutTransaction = Transaction(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          type: TransactionType.fare,
          amount: 0.0,
          timestamp: DateTime.now(),
          description: hasDiscount
              ? 'Tap Out - Within Free Distance (20% Discount Applied)'
              : 'Tap Out - Within Free Distance',
          userId: userId,
          cardId: tapEvent.cardId,
          geofenceName: geofenceName,
        );

        await _transactionRepo.addTransaction(tapOutTransaction);
        print(
            'FareDeductionService: ✅ Tap-out transaction recorded: ${tapOutTransaction.description}');
      } catch (e) {
        print(
            'FareDeductionService: ⚠️ Failed to record tap-out transaction: $e');
        // Continue even if transaction recording fails
      }

      print('═══════════════════════════════════════════════════════════');
      print('');
    }

    // Remove tap in event (trip completed) - user-based
    _tapInEvents.remove(userId);

    final amountDeductedThisTap = additionalFare > 0 ? additionalFare : 0.0;

    return FareDeductionResult.success(
      fareAmount: amountDeductedThisTap,
      message:
          'Trip total ₱${totalFare.toStringAsFixed(2)} for ${distanceKm.toStringAsFixed(2)} km (base: ₱${discountedBaseFare.toStringAsFixed(2)}, additional: ₱${amountDeductedThisTap.toStringAsFixed(2)})${hasDiscount ? ' - 20% discount applied' : ''}',
    );
  }

  /// get all pending tap-in events (users who have tapped in but not tapped out)
  /// this is used for auto tap-out when vehicle reaches end of route
  Map<String, CardTapEvent> getPendingTapIns() {
    return Map<String, CardTapEvent>.from(_tapInEvents);
  }

  /// deduct longest trip fare
  ///
  /// charged amounts use [roundToLtfrbFare] (nearest ₱0.25) after any discount.
  ///
  /// this is used when:
  /// - Passenger forgets to tap out (base fare already deducted, so only deduct additional)
  /// - Passenger forgets to tap in (no base fare deducted, so deduct full amount)
  /// - Single tap detected
  /// - Missing GPS coordinates (base fare already deducted, so only deduct additional)
  Future<FareDeductionResult> _deductLongestTrip({
    required String userId,
    required String cardId,
  }) async {
    try {
      final baseFare = await _fareMatrixService.getBaseFare();
      final ratePerKm = await _fareMatrixService.getRatePerKm();
      final freeDistanceKm = FareMatrixServiceDock.getFreeDistanceKm();
      final maxTripDistanceKm = await _fareMatrixService.getMaxTripDistanceKm();

      // Check if there's a pending tap-in event for this user (base fare was already deducted)
      // User-based check: allows users to tap in with one card and tap out with another
      final hasTapIn = _tapInEvents.containsKey(userId);

      double amountToDeduct;
      String description;

      // Check if user has approved discount
      final hasDiscount = await _hasApprovedDiscount(userId);

      if (hasTapIn) {
        // Base fare was already deducted on tap-in, only deduct additional fare
        // For example, for 7km trip and 4km free: chargeable = 7km - 4km = 3km
        final chargeableDistance =
            maxTripDistanceKm - freeDistanceKm; // remaining km
        final additionalFareBeforeDiscount =
            chargeableDistance * ratePerKm; // 3km × ₱2.50 = ₱7.50
        final amountBeforeLtfrb =
            _applyDiscount(additionalFareBeforeDiscount, hasDiscount);
        amountToDeduct = roundToLtfrbFare(amountBeforeLtfrb);
        description = hasDiscount
            ? 'Longest Trip - Additional Fare (base fare already deducted, 20% discount applied, LTFRB-rounded)'
            : 'Longest Trip - Additional Fare (base fare already deducted, LTFRB-rounded)';
        print(
            'FareDeductionService: Base fare already deducted on tap-in, deducting only additional fare: ₱${amountToDeduct.toStringAsFixed(2)}${hasDiscount ? ' (with 20% discount, LTFRB from ₱${amountBeforeLtfrb.toStringAsFixed(2)})' : ' (LTFRB from ₱${amountBeforeLtfrb.toStringAsFixed(2)})'}');
      } else {
        // No tap-in found, deduct full longest trip fare
        final chargeableDistance =
            maxTripDistanceKm - freeDistanceKm; // distance beyond free
        final fullFareBeforeDiscount =
            baseFare + (chargeableDistance * ratePerKm);
        final amountBeforeLtfrb =
            _applyDiscount(fullFareBeforeDiscount, hasDiscount);
        amountToDeduct = roundToLtfrbFare(amountBeforeLtfrb);
        description = hasDiscount
            ? 'Longest Trip Fare Deduction (no tap-in found, 20% discount applied, LTFRB-rounded)'
            : 'Longest Trip Fare Deduction (no tap-in found, LTFRB-rounded)';
        print(
            'FareDeductionService: No tap-in found, deducting full longest trip fare: ₱${amountToDeduct.toStringAsFixed(2)}${hasDiscount ? ' (with 20% discount, LTFRB from ₱${amountBeforeLtfrb.toStringAsFixed(2)})' : ' (LTFRB from ₱${amountBeforeLtfrb.toStringAsFixed(2)})'}');
      }

      await _walletRepo.deduct(
        userId: userId,
        amount: amountToDeduct,
        description: description,
        cardId: cardId,
      );

      // Remove any pending tap in event (user-based)
      _tapInEvents.remove(userId);

      return FareDeductionResult.success(
        fareAmount: amountToDeduct,
        message:
            'Longest trip fare deducted: ₱${amountToDeduct.toStringAsFixed(2)}',
      );
    } catch (e) {
      return FareDeductionResult.failure(error: e.toString());
    }
  }
}
