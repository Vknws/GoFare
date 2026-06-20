import 'package:go_fare/core/features/hardware/domain/repositories/rfid_repository.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';

class SupabaseRFIDRepository implements RFIDRepository {
  static const String _rfidCardsTable = 'rfid_cards';
  static const String _userCardsTable = 'user_rfid_cards';

  @override
  Future<void> linkCardToUser(String cardId, String userId) async {
    // Normalize card ID to uppercase (ESP32 sends uppercase)
    final normalizedCardId = cardId.toUpperCase();
    print(
        '🔍 DEBUG REPO: Linking card $normalizedCardId (original: $cardId) to user $userId');

    try {
      await SupabaseClientService.client.from(_userCardsTable).insert({
        'card_id': normalizedCardId,
        'user_id': userId,
        'linked_at': DateTime.now().toIso8601String(),
        'is_active': true,
      });
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('duplicate') ||
          msg.contains('unique') ||
          msg.contains('23505')) {
        throw Exception(
          'This card is already taken or in use by another account.',
        );
      }
      rethrow;
    }

    print(
        '🔍 DEBUG REPO: Successfully linked card $normalizedCardId to user $userId');
  }

  @override
  Future<void> unlinkCardFromUser({
    required String cardId,
    required String userId,
  }) async {
    final normalizedCardId = cardId.toUpperCase();
    print(
        '🔍 DEBUG REPO: Unlinking card $normalizedCardId (original: $cardId) for user $userId');

    // Hard-delete: completely remove the row from user_rfid_cards to prevent database bloat
    var response = await SupabaseClientService.client
        .from(_userCardsTable)
        .delete()
        .match({'user_id': userId, 'card_id': normalizedCardId}).select();

    List<dynamic> rows = response as List<dynamic>;

    // If no rows deleted with normalized card ID, try with original card ID (case-insensitive fallback)
    if (rows.isEmpty && cardId != normalizedCardId) {
      print('🔍 DEBUG REPO: Trying to delete with original card ID: $cardId');
      final legacyResponse = await SupabaseClientService.client
          .from(_userCardsTable)
          .delete()
          .match({'user_id': userId, 'card_id': cardId}).select();
      rows = legacyResponse as List<dynamic>;
      print(
          '🔍 DEBUG REPO: Legacy rows deleted for card $cardId: ${rows.length}');
    } else {
      print(
          '🔍 DEBUG REPO: Rows deleted for card $normalizedCardId: ${rows.length}');
    }

    if (rows.isEmpty) {
      print(
          '⚠️ DEBUG REPO: No rows found to delete for card $normalizedCardId and user $userId');
    } else {
      print(
          '✅ DEBUG REPO: Successfully deleted ${rows.length} row(s) from user_rfid_cards');
    }
  }

  @override
  Future<String?> getUserIdByCardId(String cardId) async {
    print('🔍 DEBUG REPO: Getting userId for card: $cardId');

    // Try exact match first
    var response = await SupabaseClientService.client
        .from(_userCardsTable)
        .select('user_id')
        .eq('card_id', cardId)
        .eq('is_active', true)
        .maybeSingle();

    print('🔍 DEBUG REPO: Exact match response: $response');

    // If exact match fails, try case-insensitive match
    if (response == null) {
      print('🔍 DEBUG REPO: Trying case-insensitive match...');
      response = await SupabaseClientService.client
          .from(_userCardsTable)
          .select('user_id')
          .ilike('card_id', cardId)
          .eq('is_active', true)
          .maybeSingle();
      print('🔍 DEBUG REPO: Case-insensitive response: $response');
    }

    // If still null, try uppercase match
    if (response == null) {
      print('🔍 DEBUG REPO: Trying uppercase match...');
      response = await SupabaseClientService.client
          .from(_userCardsTable)
          .select('user_id')
          .eq('card_id', cardId.toUpperCase())
          .eq('is_active', true)
          .maybeSingle();
      print('🔍 DEBUG REPO: Uppercase response: $response');
    }

    // If still null, try lowercase match
    if (response == null) {
      print('🔍 DEBUG REPO: Trying lowercase match...');
      response = await SupabaseClientService.client
          .from(_userCardsTable)
          .select('user_id')
          .eq('card_id', cardId.toLowerCase())
          .eq('is_active', true)
          .maybeSingle();
      print('🔍 DEBUG REPO: Lowercase response: $response');
    }

    final userId = response?['user_id'] as String?;
    print('🔍 DEBUG REPO: Final userId result: $userId');

    return userId;
  }

  @override
  Future<List<String>> getUserCards(String userId) async {
    final response = await SupabaseClientService.client
        .from(_userCardsTable)
        .select('card_id')
        .eq('user_id', userId)
        .eq('is_active', true);

    return (response as List).map((card) => card['card_id'] as String).toList();
  }

  @override
  Future<bool> isCardLinked(String cardId) async {
    // Try exact match first
    var response = await SupabaseClientService.client
        .from(_userCardsTable)
        .select('id')
        .eq('card_id', cardId)
        .eq('is_active', true)
        .maybeSingle();

    // If exact match fails, try case-insensitive match
    if (response == null) {
      response = await SupabaseClientService.client
          .from(_userCardsTable)
          .select('id')
          .ilike('card_id', cardId)
          .eq('is_active', true)
          .maybeSingle();
    }

    // If still null, try uppercase match
    if (response == null) {
      response = await SupabaseClientService.client
          .from(_userCardsTable)
          .select('id')
          .eq('card_id', cardId.toUpperCase())
          .eq('is_active', true)
          .maybeSingle();
    }

    // If still null, try lowercase match
    if (response == null) {
      response = await SupabaseClientService.client
          .from(_userCardsTable)
          .select('id')
          .eq('card_id', cardId.toLowerCase())
          .eq('is_active', true)
          .maybeSingle();
    }

    return response != null;
  }

  @override
  Future<bool> validateCardExists(String cardId) async {
    print('🔍 DEBUG REPO: Checking if card exists: $cardId');
    print('🔍 DEBUG REPO: Querying table: $_rfidCardsTable');

    try {
      // Try exact match first
      var response = await SupabaseClientService.client
          .from(_rfidCardsTable)
          .select('id')
          .eq('card_id', cardId)
          .maybeSingle();

      print('🔍 DEBUG REPO: Exact match response: $response');

      // If exact match fails, try case-insensitive match
      if (response == null) {
        print('🔍 DEBUG REPO: Trying case-insensitive match...');
        response = await SupabaseClientService.client
            .from(_rfidCardsTable)
            .select('id')
            .ilike('card_id', cardId)
            .maybeSingle();
        print('🔍 DEBUG REPO: Case-insensitive response: $response');
      }

      // If still null, try uppercase match
      if (response == null) {
        print('🔍 DEBUG REPO: Trying uppercase match...');
        response = await SupabaseClientService.client
            .from(_rfidCardsTable)
            .select('id')
            .eq('card_id', cardId.toUpperCase())
            .maybeSingle();
        print('🔍 DEBUG REPO: Uppercase response: $response');
      }

      // If still null, try lowercase match
      if (response == null) {
        print('🔍 DEBUG REPO: Trying lowercase match...');
        response = await SupabaseClientService.client
            .from(_rfidCardsTable)
            .select('id')
            .eq('card_id', cardId.toLowerCase())
            .maybeSingle();
        print('🔍 DEBUG REPO: Lowercase response: $response');
      }

      print('🔍 DEBUG REPO: Final response: $response');
      print('🔍 DEBUG REPO: Response is null: ${response == null}');

      final exists = response != null;
      print('🔍 DEBUG REPO: Card exists result: $exists');

      return exists;
    } catch (e) {
      print('❌ DEBUG REPO: Error checking card existence: ${e.toString()}');
      rethrow;
    }
  }

  @override
  Future<Map<String, dynamic>?> getCardDetails(String cardId) async {
    final response = await SupabaseClientService.client
        .from(_rfidCardsTable)
        .select('*')
        .eq('card_id', cardId)
        .maybeSingle();

    return response;
  }
}
