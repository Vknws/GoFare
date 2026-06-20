/// Service for handling RFID card operations
abstract class RFIDService {
  /// Scans for nearby RFID cards
  Future<List<String>> scanForCards();

  /// Reads RFID card ID
  Future<String?> readCardId();

  /// Validates RFID card format
  bool validateCardId(String cardId);

  /// Links RFID card to user account
  Future<bool> linkCardToUser(String cardId, String userId);

  /// Unlinks RFID card from user account
  Future<bool> unlinkCardFromUser({
    required String cardId,
    required String userId,
  });

  /// Gets user ID associated with RFID card
  Future<String?> getUserIdByCardId(String cardId);

  /// Gets all RFID cards linked to a user
  Future<List<String>> getUserCards(String userId);

  /// Checks if RFID card is already linked
  Future<bool> isCardLinked(String cardId);
}
