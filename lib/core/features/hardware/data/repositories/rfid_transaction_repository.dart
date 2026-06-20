import 'package:go_fare/core/features/hardware/domain/entities/card_tap_event.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';

/// Repository for storing RFID tap transactions
class RFIDTransactionRepository {
  static const String _transactionsTable = 'rfid_transactions';

  /// Store a tap event transaction in the database
  Future<void> storeTapTransaction({
    required CardTapEvent tapEvent,
    String? userId,
    double? fareAmount,
    String? fareStatus,
  }) async {
    try {
      print('RFIDTransactionRepository: Storing tap transaction...');
      print('RFIDTransactionRepository: Card ID: ${tapEvent.cardId}');
      print('RFIDTransactionRepository: Tap Type: ${tapEvent.tapType}');
      print('RFIDTransactionRepository: User ID: $userId');

      // Normalize card ID to uppercase for consistency
      final normalizedCardId = tapEvent.cardId.toUpperCase();

      // Map card_type to proper enum value (database expects capitalized values)
      String? normalizedCardType;
      if (tapEvent.cardType.isNotEmpty) {
        final cardTypeLower = tapEvent.cardType.toLowerCase();
        // Map common card types to database enum values
        switch (cardTypeLower) {
          case 'regular':
            normalizedCardType = 'Regular';
            break;
          case 'student':
            normalizedCardType = 'Student';
            break;
          case 'senior':
          case 'senior citizen':
            normalizedCardType = 'Senior Citizen';
            break;
          case 'pwd':
          case 'person with disability':
            normalizedCardType = 'Person with Disability';
            break;
          default:
            // Use original if it's already in correct format
            normalizedCardType = tapEvent.cardType;
        }
      }

      final transactionData = {
        'card_id': normalizedCardId,
        'user_id': userId,
        if (normalizedCardType != null) 'card_type': normalizedCardType,
        'tap_type': tapEvent.tapType,
        'timestamp': tapEvent.timestamp.toIso8601String(),
        'latitude': tapEvent.latitude,
        'longitude': tapEvent.longitude,
        'gps_timestamp': tapEvent.gpsTimestamp?.toIso8601String(),
        'location': tapEvent.location,
        'reader_id': tapEvent.readerId,
        'vehicle_id': tapEvent.vehicleId,
        'fare_amount': fareAmount,
        'fare_status': fareStatus, // 'deducted', 'failed', 'skipped'
        'metadata': tapEvent.metadata,
      };

      // Remove null values
      transactionData.removeWhere((key, value) => value == null);

      await SupabaseClientService.client
          .from(_transactionsTable)
          .insert(transactionData);

      print('RFIDTransactionRepository: ✅ Tap transaction stored successfully');
    } catch (e) {
      print('RFIDTransactionRepository: ❌ Error storing tap transaction: $e');
      // Don't throw - we don't want to block tap processing if storage fails
      print('RFIDTransactionRepository: Transaction will continue despite storage error');
    }
  }

  /// Get tap transactions for a specific user
  Future<List<Map<String, dynamic>>> getUserTransactions({
    required String userId,
    int? limit,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      var query = SupabaseClientService.client
          .from(_transactionsTable)
          .select('*')
          .eq('user_id', userId);

      if (startDate != null) {
        query = query.gte('timestamp', startDate.toIso8601String());
      }

      if (endDate != null) {
        query = query.lte('timestamp', endDate.toIso8601String());
      }

      final response = await query
          .order('timestamp', ascending: false)
          .limit(limit ?? 1000);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      print('RFIDTransactionRepository: Error getting user transactions: $e');
      return [];
    }
  }

  /// Get tap transactions for a specific card
  Future<List<Map<String, dynamic>>> getCardTransactions({
    required String cardId,
    int? limit,
  }) async {
    try {
      final normalizedCardId = cardId.toUpperCase();
      
      var query = SupabaseClientService.client
          .from(_transactionsTable)
          .select('*')
          .eq('card_id', normalizedCardId)
          .order('timestamp', ascending: false);

      if (limit != null && limit > 0) {
        query = query.limit(limit);
      }

      final response = await query;
      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      print('RFIDTransactionRepository: Error getting card transactions: $e');
      return [];
    }
  }

  /// Get all tap transactions (for admin/operator)
  Future<List<Map<String, dynamic>>> getAllTransactions({
    int? limit,
    DateTime? startDate,
    DateTime? endDate,
    String? tapType,
  }) async {
    try {
      var query = SupabaseClientService.client
          .from(_transactionsTable)
          .select('*');

      if (startDate != null) {
        query = query.gte('timestamp', startDate.toIso8601String());
      }

      if (endDate != null) {
        query = query.lte('timestamp', endDate.toIso8601String());
      }

      if (tapType != null) {
        query = query.eq('tap_type', tapType);
      }

      final response = await query
          .order('timestamp', ascending: false)
          .limit(limit ?? 1000);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      print('RFIDTransactionRepository: Error getting all transactions: $e');
      return [];
    }
  }
}

