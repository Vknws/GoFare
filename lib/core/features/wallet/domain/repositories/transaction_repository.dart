import 'package:go_fare/core/features/wallet/domain/entities/transaction.dart';

abstract class TransactionRepository {
  Future<List<Transaction>> getTransactions({
    String? cardId,
    String? userId,
    int? limit,
    DateTime? startDate,
  });
  Future<void> addTransaction(Transaction transaction);
}
