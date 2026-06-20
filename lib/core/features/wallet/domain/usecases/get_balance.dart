import 'package:go_fare/core/features/wallet/domain/entities/balance.dart';
import 'package:go_fare/core/features/wallet/domain/repositories/wallet_repository.dart';

class GetBalance {
  final WalletRepository repo;
  GetBalance(this.repo);

  Future<Balance> call(String userId) => repo.getBalance(userId: userId);
}
