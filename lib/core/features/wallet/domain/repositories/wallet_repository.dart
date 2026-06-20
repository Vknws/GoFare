import 'package:go_fare/core/features/wallet/domain/entities/balance.dart';

abstract class WalletRepository {
  Future<Balance> getBalance({required String userId});
  Future<void> reload({required String userId, required double amount});
  Future<void> deduct({
    required String userId,
    required double amount,
    String? description,
    String? cardId,
    String? geofenceName,
  });
}
