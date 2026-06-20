import 'package:go_fare/core/features/wallet/domain/entities/transaction.dart';
import 'package:go_fare/core/features/wallet/domain/repositories/transaction_repository.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';

class TransactionRepositoryDock implements TransactionRepository {
  static final TransactionRepositoryDock _instance =
      TransactionRepositoryDock._internal();
  factory TransactionRepositoryDock() => _instance;
  TransactionRepositoryDock._internal();

  // Store transactions per user ID
  final Map<String, List<Transaction>> _userTransactions = {};

  @override
  Future<List<Transaction>> getTransactions(
      {String? cardId, String? userId, int? limit, DateTime? startDate}) async {
    try {
      // If userId is provided, fetch from database
      if (userId != null) {
        var query = SupabaseClientService.client
            .from('spending_history')
            .select()
            .eq('user_id', userId);

        // Add date filter (default: last 90 days for better performance)
        final defaultStartDate =
            startDate ?? DateTime.now().subtract(const Duration(days: 90));
        query = query.gte('timestamp', defaultStartDate.toIso8601String());

        // Apply ordering and limit (default: 100 transactions for better performance)
        final response = await query
            .order('timestamp', ascending: false)
            .limit(limit ?? 100);

        final transactions = (response as List)
            .map((row) => _mapRowToTransaction(row))
            .where((t) => t != null)
            .cast<Transaction>()
            .toList();

        print(
            'Getting transactions for user $userId: ${transactions.length} transactions from database');

        // Also update in-memory cache
        _userTransactions[userId] = transactions;

        return transactions;
      }

      // Fallback to cardId if provided (for backward compatibility)
      if (cardId != null) {
        var query = SupabaseClientService.client
            .from('spending_history')
            .select()
            .eq('card_id', cardId);

        // Add date filter (default: last 90 days)
        final defaultStartDate =
            startDate ?? DateTime.now().subtract(const Duration(days: 90));
        query = query.gte('timestamp', defaultStartDate.toIso8601String());

        final response = await query
            .order('timestamp', ascending: false)
            .limit(limit ?? 100);

        final transactions = (response as List)
            .map((row) => _mapRowToTransaction(row))
            .where((t) => t != null)
            .cast<Transaction>()
            .toList();

        print(
            'Getting transactions for card $cardId: ${transactions.length} transactions from database');
        return transactions;
      }

      // Return empty list if neither userId nor cardId is provided
      print(
          'Getting transactions: No userId or cardId provided, returning empty list');
      return [];
    } catch (e) {
      print('❌ Error fetching transactions from database: $e');
      // Fallback to in-memory transactions
      if (userId != null) {
        final transactions = _userTransactions[userId] ?? [];
        print(
            'Using in-memory transactions for user $userId: ${transactions.length} transactions');
        return List.from(transactions);
      }
      return [];
    }
  }

  /// Map database row to Transaction entity
  Transaction? _mapRowToTransaction(Map<String, dynamic> row) {
    try {
      // Map transaction_type to TransactionType enum
      TransactionType type;
      final transactionType = row['transaction_type'] as String? ?? '';
      switch (transactionType) {
        case 'reload':
          type = TransactionType.reload;
          break;
        case 'tap_in':
        //case 'rate_per_km': // rate_per_km is stored for tap out transactions
        case 'rate_per_km':
          type = TransactionType.fare;
          break;
        default:
          type = TransactionType.fare;
      }

      return Transaction(
        id: row['id'] as String? ?? '',
        type: type,
        amount: (row['amount'] as num?)?.toDouble() ?? 0.0,
        timestamp: DateTime.parse(row['timestamp'] as String),
        description: row['description'] as String?,
        vehicleId: row['vehicle_id'] as String?,
        userId: row['user_id'] as String?,
        cardId: row['card_id'] as String?,
        geofenceName: row['geofence_name'] as String?,
      );
    } catch (e) {
      print('Error mapping transaction row: $e');
      return null;
    }
  }

  @override
  Future<void> addTransaction(Transaction transaction) async {
    // If transaction has userId, store it in database and in-memory
    if (transaction.userId != null) {
      final userId = transaction.userId!;

      try {
        // Map transaction type to database value
        String transactionType;
        switch (transaction.type) {
          case TransactionType.reload:
            transactionType = 'reload';
            break;
          case TransactionType.fare:
            // Check description to determine transaction type
            // First tap (tap in) = 'tap_in'
            // Second tap (tap out) = 'rate_per_km' (distance-based fare)
            // Other fare deductions = 'fare'
            final desc = transaction.description?.toLowerCase() ?? '';
            if (desc.contains('tap in') || desc.contains('tap-in')) {
              transactionType = 'tap_in';
            } else if (desc.contains('tap out') ||
                desc.contains('tap-out') ||
                desc.contains('distance fare')) {
              // Second tap of passenger = rate_per_km
              transactionType = 'rate_per_km';
            } else {
              transactionType =
                  'fare'; // For longest trip or other fare deductions
            }
            break;
        }

        // Store in database
        await SupabaseClientService.client.from('spending_history').insert({
          'user_id': userId,
          'transaction_type': transactionType,
          'amount': transaction.amount,
          'description': transaction.description,
          'vehicle_id': transaction.vehicleId,
          'card_id': transaction.cardId,
          'geofence_name': transaction.geofenceName,
          'timestamp': transaction.timestamp.toIso8601String(),
        });

        print(
            '✅ Transaction stored in database: ${transaction.id} - ${transaction.description} - ₱${transaction.amount}');
      } catch (e) {
        print('❌ Error storing transaction in database: $e');
        // Continue to store in-memory even if database fails
      }

      // Also store in-memory for quick access
      if (!_userTransactions.containsKey(userId)) {
        _userTransactions[userId] = [];
      }
      _userTransactions[userId]!.insert(0, transaction);
      print(
          'Transaction added to user $userId: ${transaction.id} - ${transaction.description} - ₱${transaction.amount}');
      print(
          'Total transactions for user $userId: ${_userTransactions[userId]!.length}');
    } else {
      // Fallback: if no userId, we can't store it properly
      print('Warning: Transaction added without userId: ${transaction.id}');
    }
  }

  /// Get all fare transactions from all passengers (for operator dashboard)
  Future<List<Transaction>> getAllFareTransactions({
    int? limit,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      // Build query with filters - include rate_per_km instead of tap_out
      var query = SupabaseClientService.client
          .from('spending_history')
          .select()
          .or('transaction_type.eq.fare,transaction_type.eq.tap_in,transaction_type.eq.rate_per_km');

      // Filter by date range if provided
      if (startDate != null) {
        query = query.gte('timestamp', startDate.toIso8601String());
      }

      if (endDate != null) {
        query = query.lte('timestamp', endDate.toIso8601String());
      }

      // Apply ordering and limit
      final response =
          await query.order('timestamp', ascending: false).limit(limit ?? 1000);

      final fareTransactions = (response as List)
          .map((row) => _mapRowToTransaction(row))
          .where((t) => t != null)
          .cast<Transaction>()
          .toList();

      print(
          'Getting all fare transactions from database: ${fareTransactions.length} fare transactions found');
      return fareTransactions;
    } catch (e) {
      print('❌ Error fetching fare transactions from database: $e');
      // Fallback to in-memory transactions
      final allTransactions =
          _userTransactions.values.expand((list) => list).toList();
      var fareTransactions =
          allTransactions.where((t) => t.type == TransactionType.fare).toList();
      fareTransactions.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      if (limit != null && limit > 0) {
        return fareTransactions.take(limit).toList();
      }
      return fareTransactions;
    }
  }

  /// Get all tap_in transactions from spending_history (for counting passengers)
  Future<List<Transaction>> getTapInTransactions({
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    try {
      // Build query for tap_in transactions only
      var query = SupabaseClientService.client
          .from('spending_history')
          .select()
          .eq('transaction_type', 'tap_in');

      // Filter by date range if provided
      if (startDate != null) {
        query = query.gte('timestamp', startDate.toIso8601String());
      }

      if (endDate != null) {
        query = query.lte('timestamp', endDate.toIso8601String());
      }

      // Apply ordering
      final response = await query.order('timestamp', ascending: false);

      final tapInTransactions = (response as List)
          .map((row) => _mapRowToTransaction(row))
          .where((t) => t != null)
          .cast<Transaction>()
          .toList();

      print(
          'Getting tap_in transactions from database: ${tapInTransactions.length} tap_in transactions found');
      return tapInTransactions;
    } catch (e) {
      print('❌ Error fetching tap_in transactions from database: $e');
      // Fallback to in-memory transactions
      final allTransactions =
          _userTransactions.values.expand((list) => list).toList();
      // Filter for tap_in transactions (they would be stored as fare type but with tap_in description)
      var tapInTransactions = allTransactions
          .where((t) =>
              t.type == TransactionType.fare &&
              (t.description?.toLowerCase().contains('tap in') ?? false))
          .toList();
      tapInTransactions.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return tapInTransactions;
    }
  }
}
