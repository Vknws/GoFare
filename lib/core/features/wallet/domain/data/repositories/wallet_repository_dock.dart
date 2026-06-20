import 'package:flutter/foundation.dart';
import 'package:go_fare/core/features/wallet/domain/entities/balance.dart';
import 'package:go_fare/core/features/wallet/domain/entities/transaction.dart';
import 'package:go_fare/core/features/wallet/domain/repositories/wallet_repository.dart';
import 'package:go_fare/core/features/wallet/domain/repositories/transaction_repository.dart';
import 'package:go_fare/core/features/wallet/domain/data/repositories/transaction_repository_dock.dart';
import 'package:go_fare/core/constants/app_constants.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';

class WalletRepositoryDock implements WalletRepository {
  static final WalletRepositoryDock _instance =
      WalletRepositoryDock._internal();
  factory WalletRepositoryDock() => _instance;
  WalletRepositoryDock._internal();

  // Store balance per user ID
  final Map<String, double> _userBalances = {};
  final Map<String, ValueNotifier<double>> _balanceNotifiers = {};
  final TransactionRepository _transactionRepo = TransactionRepositoryDock();

  ValueNotifier<double> balanceNotifierFor(String userId) {
    if (!_balanceNotifiers.containsKey(userId)) {
      final initialBalance =
          _userBalances[userId] ?? AppConstants.initialBalance;
      _balanceNotifiers[userId] = ValueNotifier<double>(initialBalance);
    }
    return _balanceNotifiers[userId]!;
  }

  void _updateBalanceNotifier(String userId, double value) {
    final notifier = balanceNotifierFor(userId);
    if (notifier.value != value) {
      notifier.value = value;
    }
  }

  @override
  Future<Balance> getBalance({required String userId}) async {
    try {
      // Try to get balance from database first
      final response = await SupabaseClientService.client
          .from('users')
          .select('balance')
          .eq('id', userId)
          .maybeSingle();

      double balance;
      if (response != null && response['balance'] != null) {
        // Get balance from database
        balance = (response['balance'] as num).toDouble();
        print(
            '💰 Balance loaded from database for user $userId: ₱${balance.toStringAsFixed(2)}');
      } else {
        // Fallback to in-memory or initial balance
        balance = _userBalances[userId] ?? AppConstants.initialBalance;
        print(
            '💰 Balance not found in database, using in-memory/initial: ₱${balance.toStringAsFixed(2)}');
      }

      // Update in-memory cache
      _userBalances[userId] = balance;
      _updateBalanceNotifier(userId, balance);
      return Balance(amount: balance);
    } catch (e) {
      print('❌ Error loading balance from database: $e');
      // Fallback to in-memory balance
      final balance = _userBalances[userId] ?? AppConstants.initialBalance;
      _updateBalanceNotifier(userId, balance);
      return Balance(amount: balance);
    }
  }

  @override
  Future<void> reload({required String userId, required double amount}) async {
    try {
      // Get current balance from database
      final currentBalanceResponse = await SupabaseClientService.client
          .from('users')
          .select('balance')
          .eq('id', userId)
          .maybeSingle();

      double currentBalance;
      if (currentBalanceResponse != null &&
          currentBalanceResponse['balance'] != null) {
        currentBalance = (currentBalanceResponse['balance'] as num).toDouble();
      } else {
        // Fallback to in-memory or initial balance
        currentBalance = _userBalances[userId] ?? AppConstants.initialBalance;
      }

      final previousBalance = currentBalance;
      final newBalance = currentBalance + amount;

      // Update balance in database
      await SupabaseClientService.client.from('users').update({
        'balance': newBalance,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', userId);

      // Update in-memory cache
      _userBalances[userId] = newBalance;
      _updateBalanceNotifier(userId, newBalance);

      print(
          'Wallet Reload for user $userId: Previous balance: $previousBalance, Added: $amount, New balance: $newBalance');
      print('✅ Balance updated in database');

      // Add reload transaction to history
      final transaction = Transaction(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        type: TransactionType.reload,
        amount: amount,
        timestamp: DateTime.now(),
        description: 'Wallet Reload via PayMongo',
        userId: userId, // Associate transaction with user
      );

      await _transactionRepo.addTransaction(transaction);
      print(
          'Transaction added: ${transaction.id} - ${transaction.description} - ₱${transaction.amount}');
    } catch (e) {
      print('❌ Error reloading wallet: $e');
      rethrow;
    }
  }

  @override
  Future<void> deduct({
    required String userId,
    required double amount,
    String? description,
    String? cardId,
    String? geofenceName,
  }) async {
    print('');
    print('═══════════════════════════════════════════════════════════');
    print('💰 WALLET DEDUCTION');
    print('═══════════════════════════════════════════════════════════');
    print('User ID: $userId');

    try {
      // Get current balance from database
      final currentBalanceResponse = await SupabaseClientService.client
          .from('users')
          .select('balance')
          .eq('id', userId)
          .maybeSingle();

      double currentBalance;
      if (currentBalanceResponse != null &&
          currentBalanceResponse['balance'] != null) {
        currentBalance = (currentBalanceResponse['balance'] as num).toDouble();
      } else {
        // Fallback to in-memory or initial balance
        currentBalance = _userBalances[userId] ?? AppConstants.initialBalance;
      }

      final previousBalance = currentBalance;

      print('Previous Balance: ₱${previousBalance.toStringAsFixed(2)}');
      print('Amount to Deduct: ₱${amount.toStringAsFixed(2)}');

      // Check if user has sufficient balance
      if (currentBalance < amount) {
        print('❌ INSUFFICIENT BALANCE!');
        print('Current: ₱$currentBalance, Required: ₱$amount');
        print('═══════════════════════════════════════════════════════════');
        print('');
        throw Exception(
            'Insufficient balance. Current: ₱$currentBalance, Required: ₱$amount');
      }

      final newBalance = currentBalance - amount;

      // Update balance in database
      await SupabaseClientService.client.from('users').update({
        'balance': newBalance,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', userId);

      // Update in-memory cache
      _userBalances[userId] = newBalance;
      _updateBalanceNotifier(userId, newBalance);

      print('✅ DEDUCTION SUCCESSFUL');
      print('Deducted Amount: ₱${amount.toStringAsFixed(2)}');
      print('New Balance: ₱${newBalance.toStringAsFixed(2)}');
      print('✅ Balance updated in database');
      print('═══════════════════════════════════════════════════════════');
      print('');

      // Add fare transaction to history
      final transaction = Transaction(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        type: TransactionType.fare,
        amount: amount,
        timestamp: DateTime.now(),
        description: description ?? 'Fare Payment',
        userId: userId, // Associate transaction with user
        cardId: cardId, // RFID card ID for tap transactions
        geofenceName: geofenceName, // Geofence name where transaction occurred
      );

      await _transactionRepo.addTransaction(transaction);
      print(
          '📝 Transaction recorded: ${transaction.description} - ₱${transaction.amount.toStringAsFixed(2)}');
    } catch (e) {
      print('❌ Error deducting from wallet: $e');
      rethrow;
    }
  }

  // Debug method to get current balance for a specific user
  double getCurrentBalanceForUser(String userId) {
    return _userBalances[userId] ?? AppConstants.initialBalance;
  }
}
