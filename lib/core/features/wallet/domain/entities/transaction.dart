enum TransactionType {
  fare,
  reload,
}

class Transaction {
  final String id;
  final TransactionType type;
  final double amount;
  final DateTime timestamp;
  final String? description;
  final String? vehicleId; // For fare transactions
  final String? userId; // User ID for wallet transactions
  final String? cardId; // RFID card ID for tap transactions
  final String? geofenceName; // Geofence name where tap in/out occurred

  const Transaction({
    required this.id,
    required this.type,
    required this.amount,
    required this.timestamp,
    this.description,
    this.vehicleId,
    this.userId,
    this.cardId,
    this.geofenceName,
  });
}
