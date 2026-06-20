import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:go_fare/core/constants/esp32_config.dart';
import 'package:go_fare/core/features/hardware/domain/entities/rfid_card.dart';
import 'package:go_fare/core/features/hardware/domain/entities/card_tap_event.dart';
import 'package:go_fare/core/features/fare/data/services/fare_deduction_service_dock.dart';
import 'package:go_fare/core/features/fare/domain/services/fare_deduction_service.dart';
import 'package:go_fare/core/features/hardware/data/repositories/supabase_rfid_repository.dart';
import 'package:go_fare/core/features/hardware/data/repositories/rfid_transaction_repository.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';

class RFIDService {
  // Singleton instance
  static RFIDService? _instance;

  // Factory constructor to return singleton instance
  factory RFIDService() {
    _instance ??= RFIDService._internal();
    return _instance!;
  }

  // Private constructor for singleton
  RFIDService._internal();

  final StreamController<CardTapEvent> _tapEventController =
      StreamController<CardTapEvent>.broadcast();
  final Map<String, RFIDCard> _registeredCards = {};
  final Map<String, DateTime> _lastTapTime = {};
  final FareDeductionServiceDock _fareDeductionService =
      FareDeductionServiceDock();
  final SupabaseRFIDRepository _rfidRepository = SupabaseRFIDRepository();
  final RFIDTransactionRepository _transactionRepository =
      RFIDTransactionRepository();

  Timer? _pollingTimer;
  bool _isPolling = false;
  int _pollAttemptCount = 0;
  int _nullResponseCount = 0;
  bool _esp32WasConnected = false;
  int _esp32UnavailableLogCount = 0;

  /// Get stream of card tap events
  Stream<CardTapEvent> get tapEventStream => _tapEventController.stream;

  /// Start RFID polling from hardware
  Future<bool> startRFIDPolling() async {
    try {
      print('');
      print('═══════════════════════════════════════════════════════════');
      print('🚀 RFIDService: Starting RFID polling...');
      print('═══════════════════════════════════════════════════════════');

      if (_isPolling) {
        print('RFIDService: Already polling');
        return true;
      }

      _isPolling = true;

      // Reset connection tracking
      _esp32WasConnected = false;
      _esp32UnavailableLogCount = 0;

      // Test connection first
      print('RFIDService: Testing ESP32 connection...');
      final testResponse = await _getRealRFIDData();
      if (testResponse != null) {
        print('✅ RFIDService: ESP32 connection test successful!');
      } else {
        print('⚠️ RFIDService: ESP32 not found - will keep trying silently...');
      }

      // Poll every 500ms for new card reads
      _pollingTimer = Timer.periodic(
        const Duration(milliseconds: 500),
        (timer) => _pollForCardReads(),
      );

      print('RFIDService: ✅ RFID polling started (polling every 500ms)');
      print('RFIDService: Waiting for card taps...');
      print('═══════════════════════════════════════════════════════════');
      print('');
      return true;
    } catch (e) {
      print('RFIDService: ❌ Failed to start RFID polling: $e');
      _isPolling = false;
      return false;
    }
  }

  /// Stop RFID polling
  Future<void> stopRFIDPolling() async {
    print('RFIDService: Stopping RFID polling...');

    _pollingTimer?.cancel();
    _pollingTimer = null;
    _isPolling = false;

    print('RFIDService: RFID polling stopped');
  }

  /// Poll for new card reads from RC522
  Future<void> _pollForCardReads() async {
    try {
      // This would communicate with ESP32/Arduino
      // that has RC522 connected via SPI
      final response = await _sendRFIDRequest();

      if (response == null) {
        // No response - this is normal when no card is present
        // Only log occasionally to avoid spam
        _nullResponseCount++;
        if (_nullResponseCount % 100 == 0) {
          print(
              'RFIDService: Polling... (no card detected, checked $_nullResponseCount times)');
        }
        return;
      }

      if (response['card_detected'] == true) {
        print('');
        print('🎯 RFIDService: CARD DETECTED!');
        print('RFIDService: Response: $response');
        final cardData = response['card_data'];
        final cardId = cardData['card_id'] as String;
        final cardType = cardData['card_type'] as String;
        final timestamp = DateTime.parse(cardData['timestamp']);
        final tapType = cardData['tap_type'] as String? ?? 'tap_in';

        // Extract GPS information captured at tap time
        final gpsData = cardData['gps'] as Map<String, dynamic>?;
        final gpsAvailable = cardData['gps_available'] == true;
        final double? latitude =
            gpsAvailable ? (gpsData?['latitude'] as num?)?.toDouble() : null;
        final double? longitude =
            gpsAvailable ? (gpsData?['longitude'] as num?)?.toDouble() : null;
        final DateTime? gpsTimestamp = gpsAvailable
            ? DateTime.tryParse(gpsData?['timestamp'] as String? ?? '')
            : null;

        // Check for duplicate reads (within 3 seconds for tap-in/tap-out system)
        final lastTap = _lastTapTime[cardId];
        if (lastTap != null && timestamp.difference(lastTap).inSeconds < 3) {
          print(
              'RFIDService: Duplicate card read ignored (within 3s interval)');
          return; // Ignore duplicate read
        }

        _lastTapTime[cardId] = timestamp;

        // Get or create RFID card
        RFIDCard card = _registeredCards[cardId] ??
            RFIDCard(
              id: cardId,
              cardType: cardType,
              isActive: true,
              registeredAt: timestamp,
              lastUsed: timestamp,
            );

        // Get userId (passengerId) for fare deduction
        String? userId = card.passengerId;

        // If card doesn't have passengerId, try to fetch it from database
        if (userId == null || userId.isEmpty) {
          print('');
          print('═══════════════════════════════════════════════════════════');
          print(
              'RFIDService: Card $cardId has no passengerId, fetching from database...');
          print('RFIDService: Attempting to find linked user for card...');
          try {
            // Try multiple card ID formats to ensure we find the user
            final normalizedCardId = cardId.toUpperCase();
            final lowerCardId = cardId.toLowerCase();

            print(
                'RFIDService: Trying normalized (uppercase): $normalizedCardId');
            userId = await _rfidRepository.getUserIdByCardId(normalizedCardId);

            // If normalized doesn't work, try original format
            if (userId == null || userId.isEmpty) {
              print(
                  'RFIDService: Normalized lookup failed, trying original: $cardId');
              userId = await _rfidRepository.getUserIdByCardId(cardId);
            }

            // If original doesn't work, try lowercase
            if (userId == null || userId.isEmpty) {
              print(
                  'RFIDService: Original lookup failed, trying lowercase: $lowerCardId');
              userId = await _rfidRepository.getUserIdByCardId(lowerCardId);
            }

            if (userId != null && userId.isNotEmpty) {
              print(
                  'RFIDService: ✅ SUCCESS! Found userId $userId for card $cardId');
              print('RFIDService: Card will be processed for fare deduction');
              card = card.copyWith(passengerId: userId);
            } else {
              // Fallback: Try to use currently logged-in user as a temporary workaround
              final currentAuthUser =
                  SupabaseClientService.client.auth.currentUser;
              if (currentAuthUser != null) {
                print('');
                print(
                    'RFIDService: ⚠️ WARNING: Card $cardId is not linked to any user');
                print(
                    'RFIDService: Using currently logged-in user as fallback: ${currentAuthUser.id}');
                print(
                    'RFIDService: ⚠️ IMPORTANT: Please link this card to your account for proper tracking');
                userId = currentAuthUser.id;
                card = card.copyWith(passengerId: userId);
              } else {
                print(
                    'RFIDService: ⚠️ WARNING: Card $cardId is not linked to any user in database');
                print('RFIDService: Card formats tried:');
                print('RFIDService:   - Uppercase: $normalizedCardId');
                print('RFIDService:   - Original: $cardId');
                print('RFIDService:   - Lowercase: $lowerCardId');
                print(
                    'RFIDService: Please ensure the card is linked to a user account');
                print(
                    'RFIDService: Fare deduction will be skipped for this tap');
              }
            }
            print(
                '═══════════════════════════════════════════════════════════');
            print('');
          } catch (e) {
            print('');
            print(
                '═══════════════════════════════════════════════════════════');
            print('RFIDService: ❌ ERROR fetching userId for card $cardId');
            print('RFIDService: Error: $e');
            print('RFIDService: Stack trace: ${StackTrace.current}');
            print('RFIDService: Fare deduction will be skipped');
            print(
                '═══════════════════════════════════════════════════════════');
            print('');
          }
        } else {
          print('RFIDService: Card $cardId already has userId: $userId');
        }

        // Update last used time and save card
        card = card.copyWith(
          lastUsed: timestamp,
        );
        _registeredCards[cardId] = card;

        // Create tap event
        final tapEvent = CardTapEvent(
          cardId: cardId,
          cardType: cardType,
          timestamp: timestamp,
          location: cardData['location'] as String?,
          readerId: cardData['reader_id'] as String?,
          tapType: tapType,
          latitude: latitude,
          longitude: longitude,
          gpsTimestamp: gpsTimestamp,
          metadata: {
            'gps_available': gpsAvailable,
            if (gpsData != null) 'gps': gpsData,
          }..removeWhere((key, value) => value == null),
        );

        // Process fare deduction if userId is available
        double? fareAmount;
        String? fareStatus;

        if (userId != null && userId.isNotEmpty) {
          print(
              'RFIDService: ✅ UserId found: $userId - Proceeding with fare deduction');
          final fareResult = await _processFareDeduction(tapEvent, userId);
          fareAmount = fareResult?.fareAmount;
          fareStatus = fareResult?.success == true
              ? 'deducted'
              : (fareResult?.error != null ? 'failed' : null);
        } else {
          print('');
          print('═══════════════════════════════════════════════════════════');
          print('RFIDService: ⚠️ CANNOT PROCESS FARE DEDUCTION');
          print('RFIDService: Card ID: $cardId');
          print('RFIDService: Reason: Card is not linked to any user account');
          print(
              'RFIDService: Action Required: Link this card to a user account');
          print(
              'RFIDService: The tap event will still be recorded, but no fare will be deducted');
          print('═══════════════════════════════════════════════════════════');
          print('');
          fareStatus = 'skipped';
        }

        // Store tap transaction in database
        await _transactionRepository.storeTapTransaction(
          tapEvent: tapEvent,
          userId: userId,
          fareAmount: fareAmount,
          fareStatus: fareStatus,
        );

        // Emit tap event
        _tapEventController.add(tapEvent);

        if (tapType == 'tap_in') {
          print(
              'RFIDService:  Passenger BOARDING - ID: $cardId, Type: $cardType');
          print('RFIDService: Status: Passenger boarding - Tap In');
        } else {
          print(
              'RFIDService:  Passenger EXITING - ID: $cardId, Type: $cardType');
          print('RFIDService: Status: Passenger exiting - Tap Out');
        }
        print('RFIDService: Ready for fare collection processing');
      }
    } catch (e) {
      print('RFIDService: Error polling for card reads: $e');
    }
  }

  /// Send request to ESP32/Arduino for RFID data
  Future<Map<String, dynamic>?> _sendRFIDRequest() async {
    try {
      // Only get real data from ESP32 - no simulation fallback
      final realData = await _getRealRFIDData();
      if (realData != null) {
        return realData;
      }

      // ESP32 not available - only log occasionally to avoid spam
      _esp32UnavailableLogCount++;
      if (_esp32UnavailableLogCount == 1) {
        // Log once when ESP32 first becomes unavailable
        print(
            'RFIDService: ⚠️ ESP32 not available - polling will continue silently');
      } else if (_esp32UnavailableLogCount % 400 == 0) {
        // Log every 400 poll cycles (every ~200 seconds at 500ms polling)
        print(
            'RFIDService: ESP32 still not available (checked $_esp32UnavailableLogCount times)');
      }
      return null;
    } catch (e) {
      // Only log errors occasionally
      if (_esp32UnavailableLogCount % 100 == 0) {
        print('RFIDService: Error sending RFID request: $e');
      }
      return null;
    }
  }

  /// Get real RFID data from ESP32
  Future<Map<String, dynamic>?> _getRealRFIDData() async {
    try {
      // Increment attempt counter once per poll cycle (not per IP)
      _pollAttemptCount++;

      // Use configured URLs from esp32_config.dart (primary first, then alternatives)
      final List<String> possibleUrls = [
        ESP32Config.esp32BaseUrl + ESP32Config.rfidEndpoint,
        ...ESP32Config.alternativeIPs
            .map((base) => base + ESP32Config.rfidEndpoint),
      ];

      // Only log connection attempts occasionally (every 200 poll cycles = ~100 seconds)
      bool shouldLogAttempt = _pollAttemptCount % 200 == 0;

      for (String esp32Url in possibleUrls) {
        try {
          final response = await http.get(Uri.parse(esp32Url)).timeout(
              const Duration(seconds: ESP32Config.connectionTimeoutSeconds));

          if (response.statusCode == 200) {
            final data = jsonDecode(response.body);

            // Track connection status changes
            if (!_esp32WasConnected) {
              print('');
              print('✅ RFIDService: ESP32 reconnected at $esp32Url');
              _esp32UnavailableLogCount = 0; // Reset unavailable log counter
            }
            _esp32WasConnected = true;

            // Only log detailed response when card is detected
            if (data['card_detected'] == true) {
              print('✅ RFIDService: Connected to ESP32 at $esp32Url');
              print('🎯 RFIDService: CARD DETECTED!');
              print('RFIDService: Response: ${response.body}');
            }

            return data;
          }
          // Non-200 responses are silently ignored (expected when ESP32 is offline)
        } catch (e) {
          // Suppress individual URL connection failures when ESP32 is offline
        }
      }

      // Track disconnection
      if (_esp32WasConnected) {
        print('⚠️ RFIDService: ESP32 disconnected');
        _esp32WasConnected = false;
      }

      // Only log connection failures occasionally (every 200 poll cycles)
      if (shouldLogAttempt) {
        print(
            'RFIDService: ESP32 not found on any known IP (polled $_pollAttemptCount times). Check esp32_config.dart and ensure device is on same network as ESP32.');
      }
      return null;
    } catch (e) {
      // Only log unexpected errors during periodic checks
      if (_pollAttemptCount % 200 == 0) {
        print('RFIDService: Error in _getRealRFIDData: $e');
      }
      return null;
    }
  }

  /// Register a new RFID card
  Future<bool> registerCard({
    required String cardId,
    required String cardType,
    required String passengerId,
    String? passengerName,
  }) async {
    try {
      print('RFIDService: Registering card $cardId for passenger $passengerId');

      final card = RFIDCard(
        id: cardId,
        cardType: cardType,
        passengerId: passengerId,
        passengerName: passengerName,
        isActive: true,
        registeredAt: DateTime.now(),
        lastUsed: DateTime.now(),
      );

      _registeredCards[cardId] = card;

      print('RFIDService: Card registered successfully');
      return true;
    } catch (e) {
      print('RFIDService: Failed to register card: $e');
      return false;
    }
  }

  /// Get registered card by ID
  RFIDCard? getCard(String cardId) {
    return _registeredCards[cardId];
  }

  /// Get all registered cards
  List<RFIDCard> getAllCards() {
    return _registeredCards.values.toList();
  }

  /// Deactivate a card
  Future<bool> deactivateCard(String cardId) async {
    try {
      if (_registeredCards.containsKey(cardId)) {
        _registeredCards[cardId] = _registeredCards[cardId]!.copyWith(
          isActive: false,
        );
        print('RFIDService: Card $cardId deactivated');
        return true;
      }
      return false;
    } catch (e) {
      print('RFIDService: Failed to deactivate card: $e');
      return false;
    }
  }

  /// Process card tap for fare payment
  Future<CardTapResult> processCardTap({
    required String cardId,
    required String vehicleId,
    required String tapType, // 'tap_in' or 'tap_out'
  }) async {
    try {
      print(
          'RFIDService: Processing card tap - Card: $cardId, Vehicle: $vehicleId, Type: $tapType');

      final card = _registeredCards[cardId];
      if (card == null) {
        return CardTapResult(
          success: false,
          message: 'Card not registered',
          cardId: cardId,
        );
      }

      if (!card.isActive) {
        return CardTapResult(
          success: false,
          message: 'Card is deactivated',
          cardId: cardId,
        );
      }

      // Update last used time
      _registeredCards[cardId] = card.copyWith(
        lastUsed: DateTime.now(),
      );

      // Create tap event
      final tapEvent = CardTapEvent(
        cardId: cardId,
        cardType: card.cardType,
        timestamp: DateTime.now(),
        tapType: tapType,
        vehicleId: vehicleId,
        location: 'Vehicle $vehicleId',
        readerId: 'RC522_001',
      );

      // Emit tap event
      _tapEventController.add(tapEvent);

      print('RFIDService: Card tap processed successfully');
      return CardTapResult(
        success: true,
        message: 'Card tap processed',
        cardId: cardId,
        tapEvent: tapEvent,
      );
    } catch (e) {
      print('RFIDService: Failed to process card tap: $e');
      return CardTapResult(
        success: false,
        message: 'Error processing card tap: $e',
        cardId: cardId,
      );
    }
  }

  /// Process fare deduction for a tap event
  ///
  /// [tapEvent] - The card tap event (tap_in or tap_out)
  /// [userId] - The user ID associated with the card (passengerId)
  /// Returns the fare deduction result with amount and status
  Future<FareDeductionResult?> _processFareDeduction(
    CardTapEvent tapEvent,
    String userId,
  ) async {
    try {
      print('RFIDService: ============================================');
      print('RFIDService: Processing fare deduction');
      print('RFIDService: Card ID: ${tapEvent.cardId}');
      print('RFIDService: User ID: $userId');
      print('RFIDService: Tap Type: ${tapEvent.tapType}');

      if (tapEvent.isTapIn) {
        print('RFIDService: This is a TAP IN - base fare will be deducted');
      } else if (tapEvent.isTapOut) {
        print(
            'RFIDService: This is a TAP OUT - additional fare will be calculated based on distance');
      }

      // Process fare deduction
      final result = await _fareDeductionService.processTapEvent(
        tapEvent: tapEvent,
        userId: userId,
      );

      if (result.success) {
        print('RFIDService: ✅ Fare deduction successful');
        print(
            'RFIDService: Amount deducted: ₱${result.fareAmount?.toStringAsFixed(2) ?? "0.00"}');
        print('RFIDService: Message: ${result.message}');
        print('RFIDService: ============================================');
      } else {
        print('RFIDService: ❌ Fare deduction failed');
        print('RFIDService: Error: ${result.error}');
        print('RFIDService: ============================================');
      }

      return result;
    } catch (e) {
      // Don't block tap event emission if fare deduction fails
      print('RFIDService: Error processing fare deduction: $e');
      print('RFIDService: Stack trace: ${StackTrace.current}');
      return null;
    }
  }

  /// Get tap history for a card
  List<CardTapEvent> getTapHistory(String cardId) {
    // In real implementation, this would query a database
    // For now, return empty list
    return [];
  }

  /// Dispose resources
  void dispose() {
    stopRFIDPolling();
    _tapEventController.close();
  }
}

/// Result of card tap processing
class CardTapResult {
  final bool success;
  final String message;
  final String cardId;
  final CardTapEvent? tapEvent;

  const CardTapResult({
    required this.success,
    required this.message,
    required this.cardId,
    this.tapEvent,
  });
}
