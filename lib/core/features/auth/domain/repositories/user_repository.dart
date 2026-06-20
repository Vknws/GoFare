import 'package:go_fare/core/features/auth/domain/entities/app_user.dart';

abstract class UserRepository {
  Future<AppUser?> getCurrentUserProfile();
  Future<AppUser> upsertUserProfile(AppUser user);
  Future<void> signOut();
  Future<void> deleteUserProfile();
}
