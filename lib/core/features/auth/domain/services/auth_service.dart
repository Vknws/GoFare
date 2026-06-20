import 'package:go_fare/core/features/auth/domain/entities/app_user.dart';

abstract class AuthService {
  Future<AppUser?> signInWithEmail(String email, String password);
  Future<AppUser?> signUpWithEmail(String email, String password,
      {String? fullName,
      String? phoneNumber,
      String? userRole,
      String? passengerType,
      DateTime? dateOfBirth});
  Future<void> signOut();
  Future<AppUser?> getCurrentUser();
  Stream<AppUser?> get authStateChanges;

  // Profile management methods
  Future<AppUser> updateUserProfile(AppUser user);
  Future<void> changePassword(String currentPassword, String newPassword);
  Future<void> deleteAccount();

  // Role-based access methods
  Future<bool> hasPermission(String permission);
  Future<List<String>> getUserPermissions();
}
