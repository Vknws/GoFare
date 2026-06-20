import 'package:go_fare/core/features/hardware/domain/services/rfid_service.dart';
import 'package:go_fare/core/features/hardware/domain/repositories/rfid_repository.dart';

class SupabaseRFIDService implements RFIDService {
  final RFIDRepository _rfidRepository;

  SupabaseRFIDService(this._rfidRepository);

  @override
  Future<List<String>> scanForCards() async {
    // In a real implementation, this would interface with RFID hardware
    // For now, we'll simulate scanning
    await Future.delayed(const Duration(seconds: 2));

    // Return mock RFID card IDs for testing
    return [
      'GFID001234567890',
      'GFID987654321098',
      'GFID111122223333',
      // Real RFID cards for testing
      '17F29A66',
      'B9D98589',
      'C3FC7BE4',
    ];
  }

  @override
  Future<String?> readCardId() async {
    // In a real implementation, this would read from RFID hardware
    // For now, we'll simulate reading a card
    await Future.delayed(const Duration(seconds: 1));

    // Return a mock RFID card ID (one of your real cards)
    return '17F29A66';
  }

  @override
  bool validateCardId(String cardId) {
    // RFID card ID validation - supports both GFID format and real RFID format
    if (cardId.isEmpty) return false;

    // Check for GFID format (16 characters: GFID + 12 digits)
    if (cardId.length == 16 && cardId.startsWith('GFID')) {
      return RegExp(r'^[A-Za-z0-9]+$').hasMatch(cardId);
    }

    // Check for real RFID format (8 characters: hexadecimal)
    if (cardId.length == 8) {
      return RegExp(r'^[A-Fa-f0-9]+$').hasMatch(cardId);
    }

    return false;
  }

  @override
  Future<bool> linkCardToUser(String cardId, String userId) async {
    try {
      print('🔍 DEBUG: Attempting to link card: $cardId to user: $userId');

      // Validate card ID format
      if (!validateCardId(cardId)) {
        print('❌ DEBUG: Card ID format validation failed for: $cardId');
        throw Exception('Invalid RFID card ID format');
      }
      print('✅ DEBUG: Card ID format validation passed for: $cardId');

      // Check if card exists in system
      print('🔍 DEBUG: Checking if card exists in database...');
      final cardExists = await _rfidRepository.validateCardExists(cardId);
      print('🔍 DEBUG: Card exists check result: $cardExists');

      if (!cardExists) {
        print('❌ DEBUG: Card not found in database: $cardId');
        throw Exception('RFID card not found in system');
      }
      print('✅ DEBUG: Card found in database: $cardId');

      // Each user may link many cards; each card may belong to only one user.
      print('🔍 DEBUG: Checking existing link for this card...');
      final existingUserId = await _rfidRepository.getUserIdByCardId(cardId);
      if (existingUserId != null) {
        if (existingUserId == userId) {
          print('❌ DEBUG: Card already on this account: $cardId');
          throw Exception(
            'RFID card already linked to your account',
          );
        }
        print('❌ DEBUG: Card taken by another user: $cardId');
        throw Exception(
          'This card is already taken or in use by another account. '
          'It cannot be linked here unless it is unlinked first.',
        );
      }
      print('✅ DEBUG: Card is not linked, proceeding with linking...');

      // Link the card to user
      print('🔍 DEBUG: Linking card to user...');
      await _rfidRepository.linkCardToUser(cardId, userId);
      print('✅ DEBUG: Card successfully linked to user!');

      return true;
    } catch (e) {
      print('❌ DEBUG: Error in linkCardToUser: ${e.toString()}');
      if (e is Exception) {
        rethrow;
      }
      throw Exception('Failed to link RFID card: $e');
    }
  }

  @override
  Future<bool> unlinkCardFromUser({
    required String cardId,
    required String userId,
  }) async {
    try {
      await _rfidRepository.unlinkCardFromUser(
        cardId: cardId,
        userId: userId,
      );
      return true;
    } catch (e) {
      throw Exception('Failed to unlink RFID card: ${e.toString()}');
    }
  }

  @override
  Future<String?> getUserIdByCardId(String cardId) async {
    return await _rfidRepository.getUserIdByCardId(cardId);
  }

  @override
  Future<List<String>> getUserCards(String userId) async {
    return await _rfidRepository.getUserCards(userId);
  }

  @override
  Future<bool> isCardLinked(String cardId) async {
    return await _rfidRepository.isCardLinked(cardId);
  }
}
