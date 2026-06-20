import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:go_fare/core/features/auth/domain/entities/app_user.dart';
import 'package:go_fare/core/features/auth/domain/services/auth_service.dart';
import 'package:go_fare/core/features/auth/domain/repositories/user_repository.dart';

class SupabaseAuthService implements AuthService {
  final UserRepository _userRepository;
  final SupabaseClient _client;

  SupabaseAuthService(this._userRepository, this._client);

  @override
  Future<AppUser?> signInWithEmail(String email, String password) async {
    try {
      final response = await _client.auth.signInWithPassword(
        email: email,
        password: password,
      );

      if (response.user == null) return null;

      // Profile should be automatically created by trigger, just fetch it
      final profile = await _userRepository.getCurrentUserProfile();

      // If profile doesn't exist (shouldn't happen with trigger), create it manually
      if (profile == null) {
        final newProfile = AppUser(
          id: response.user!.id,
          email: response.user!.email ?? email,
          fullName: response.user!.userMetadata?['full_name'] as String?,
          phoneNumber: response.user!.phone,
          userRole: response.user!.userMetadata?['user_role'] as String? ??
              'Passenger',
          passengerType:
              response.user!.userMetadata?['passenger_type'] as String?,
          createdAt: DateTime.now(),
        );
        return await _userRepository.upsertUserProfile(newProfile);
      }

      return profile;
    } catch (e) {
      throw Exception('Sign in failed: $e');
    }
  }

  @override
  Future<AppUser?> signUpWithEmail(String email, String password,
      {String? fullName,
      String? phoneNumber,
      String? userRole,
      String? passengerType,
      DateTime? dateOfBirth}) async {
    try {
      final response = await _client.auth.signUp(
        email: email,
        password: password,
        data: {
          'full_name': fullName ??
              email, // Always provide full_name, use email as fallback
          'user_role': userRole ?? 'Passenger', // Default to Passenger
          if (passengerType != null) 'passenger_type': passengerType,
          if (dateOfBirth != null)
            'date_of_birth': dateOfBirth.toIso8601String(),
        },
      );

      if (response.user == null) return null;

      // Profile should be automatically created by trigger
      // Wait a moment for trigger to complete, then fetch the profile
      await Future.delayed(const Duration(milliseconds: 500));

      var profile = await _userRepository.getCurrentUserProfile();

      // If profile still doesn't exist (trigger failed), create it manually
      if (profile == null) {
        final newProfile = AppUser(
          id: response.user!.id,
          email: email,
          fullName: fullName,
          phoneNumber: phoneNumber,
          userRole: userRole ?? 'Passenger',
          passengerType: passengerType,
          dateOfBirth: dateOfBirth,
          createdAt: DateTime.now(),
        );
        profile = await _userRepository.upsertUserProfile(newProfile);
      }

      return profile;
    } catch (e) {
      throw Exception('Sign up failed: $e');
    }
  }

  @override
  Future<void> signOut() async {
    await _userRepository.signOut();
  }

  @override
  Future<AppUser?> getCurrentUser() async {
    final authUser = _client.auth.currentUser;
    if (authUser == null) return null;

    return await _userRepository.getCurrentUserProfile();
  }

  @override
  Stream<AppUser?> get authStateChanges {
    return _client.auth.onAuthStateChange.map((data) {
      final user = data.session?.user;
      if (user == null) return null;
      return AppUser(
        id: user.id,
        email: user.email ?? '',
        fullName: user.userMetadata?['full_name'] as String?,
        phoneNumber: user.phone,
        userRole: user.userMetadata?['user_role'] as String? ?? 'Passenger',
        passengerType: user.userMetadata?['passenger_type'] as String?,
        createdAt: DateTime.parse(user.createdAt),
      );
    });
  }

  @override
  Future<AppUser> updateUserProfile(AppUser user) async {
    try {
      // Update user metadata in Supabase Auth
      await _client.auth.updateUser(
        UserAttributes(
          data: {
            'full_name': user.fullName,
            'phone': user.phoneNumber,
          },
        ),
      );

      // Update profile in database
      return await _userRepository.upsertUserProfile(user);
    } catch (e) {
      throw Exception('Failed to update profile: $e');
    }
  }

  @override
  Future<void> changePassword(
      String currentPassword, String newPassword) async {
    try {
      await _client.auth.updateUser(
        UserAttributes(password: newPassword),
      );
    } catch (e) {
      throw Exception('Failed to change password: $e');
    }
  }

  @override
  Future<void> deleteAccount() async {
    try {
      // Delete user profile from database first
      await _userRepository.deleteUserProfile();

      // Then delete the auth user
      await _client.auth.admin.deleteUser(_client.auth.currentUser!.id);
    } catch (e) {
      throw Exception('Failed to delete account: $e');
    }
  }

  @override
  Future<bool> hasPermission(String permission) async {
    final user = await getCurrentUser();
    if (user == null) return false;

    final userPermissions = await getUserPermissions();
    return userPermissions.contains(permission);
  }

  @override
  Future<List<String>> getUserPermissions() async {
    final user = await getCurrentUser();
    if (user == null) return [];

    final permissions = <String>[];

    // Base permissions for all users
    permissions.addAll([
      'profile.view',
      'profile.edit',
      'cards.view',
      'cards.link',
      'cards.unlink',
    ]);

    // Role-specific permissions
    switch (user.userRole) {
      case 'Admin':
        permissions.addAll([
          'admin.dashboard',
          'admin.users.manage',
          'admin.fare.manage',
          'admin.analytics.view',
          'admin.system.settings',
          'admin.verification.manage',
        ]);
        break;
      case 'Transport Operator':
        permissions.addAll([
          'operator.dashboard',
          'operator.fleet.manage',
          'operator.assignment.manage',
          'operator.transactions.view',
          'operator.hardware.manage',
          'operator.vehicles.track',
        ]);
        break;
      case 'Passenger':
        permissions.addAll([
          'passenger.dashboard',
          'passenger.wallet.manage',
          'passenger.transactions.view',
          'passenger.cards.manage',
          'passenger.travel.history',
        ]);
        break;
    }

    return permissions;
  }
}
