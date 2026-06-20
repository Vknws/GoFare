import 'package:go_fare/core/features/wallet/domain/entities/transaction.dart';
import 'package:go_fare/core/features/wallet/domain/repositories/transaction_repository.dart';

class GetTransactions {
  final TransactionRepository repository;

  GetTransactions(this.repository);

  Future<List<Transaction>> call({
    String? cardId,
    String? userId,
    int? limit,
    DateTime? startDate,
  }) {
    return repository.getTransactions(
      cardId: cardId,
      userId: userId,
      limit: limit,
      startDate: startDate,
    );
  }
}
