/// Repository for RFID card database operations
abstract class RFIDRepository {
  /// Links RFID card to user account
  Future<void> linkCardToUser(String cardId, String userId);

  /// Unlinks RFID card from user account
  Future<void> unlinkCardFromUser({
    required String cardId,
    required String userId,
  });

  /// Gets user ID associated with RFID card
  Future<String?> getUserIdByCardId(String cardId);

  /// Gets all RFID cards linked to a user
  Future<List<String>> getUserCards(String userId);

  /// Checks if RFID card is already linked
  Future<bool> isCardLinked(String cardId);

  /// Validates RFID card exists in system
  Future<bool> validateCardExists(String cardId);

  /// Gets RFID card details
  Future<Map<String, dynamic>?> getCardDetails(String cardId);
}
