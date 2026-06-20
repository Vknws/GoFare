import 'package:go_fare/core/features/auth/domain/entities/app_user.dart';
import 'package:go_fare/core/features/auth/domain/repositories/user_repository.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';

class SupabaseUserRepository implements UserRepository {
  static const String _table = 'users';

  @override
  Future<AppUser?> getCurrentUserProfile() async {
    final authUser = SupabaseClientService.client.auth.currentUser;
    if (authUser == null) return null;
    final response = await SupabaseClientService.client
        .from(_table)
        .select()
        .eq('id', authUser.id)
        .maybeSingle();
    if (response == null) return null;
    return AppUser.fromMap(response);
  }

  @override
  Future<AppUser> upsertUserProfile(AppUser user) async {
    final data = user.toMap();
    final response = await SupabaseClientService.client
        .from(_table)
        .upsert(data)
        .select()
        .single();
    return AppUser.fromMap(response);
  }

  @override
  Future<void> signOut() async {
    await SupabaseClientService.client.auth.signOut();
  }

  @override
  Future<void> deleteUserProfile() async {
    final authUser = SupabaseClientService.client.auth.currentUser;
    if (authUser == null) return;

    await SupabaseClientService.client
        .from(_table)
        .delete()
        .eq('id', authUser.id);
  }
}
