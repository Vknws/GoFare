import 'package:go_fare/core/features/auth/domain/entities/app_user.dart';
import 'package:go_fare/core/features/auth/domain/entities/verification_document.dart';
import 'package:go_fare/core/features/auth/data/repositories/supabase_verification_repository.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';
import 'package:go_fare/core/constants/app_enums.dart';

/// Service for managing discounted passenger verification
class DiscountedPassengerService {
  final _verificationRepository = SupabaseVerificationRepository();
  static const String _usersTable = 'users';
  static const Duration _studentDiscountValidity = Duration(days: 365);

  /// Fetches all users with discount-eligible passenger types
  /// Returns users with passenger_type: Student, Senior Citizen, or Person with Disability
  Future<List<AppUser>> getDiscountedPassengers() async {
    try {
      print('DiscountedPassengerService: Fetching discounted passengers...');
      print(
          'DiscountedPassengerService: Looking for passenger types: ${PassengerType.student}, ${PassengerType.seniorCitizen}, ${PassengerType.pwd}');

      // Use fallback method (fetch all and filter) as it's more reliable
      // The OR query has issues with spaces in enum values like "Senior Citizen" and "Person with Disability"
      return await _getDiscountedPassengersFallback();
    } catch (e, stackTrace) {
      print(
          'DiscountedPassengerService: Error fetching discounted passengers: $e');
      print('DiscountedPassengerService: Stack trace: $stackTrace');
      throw Exception('Failed to fetch discounted passengers: $e');
    }
  }

  /// Fetch all passengers and filter for discount-eligible types in Dart
  /// This method is more reliable than OR queries with spaces in enum values
  /// Includes retry logic for transient network errors
  Future<List<AppUser>> _getDiscountedPassengersFallback() async {
    const int maxRetries = 3;
    int retryCount = 0;

    while (retryCount < maxRetries) {
      try {
        print(
            'DiscountedPassengerService: Fetching all passengers and filtering... (attempt ${retryCount + 1}/$maxRetries)');

        // Try to fetch all passengers first (without role filter to test RLS)
        // If RLS allows, we'll filter in Dart
        List<dynamic> response;
        try {
          response = await SupabaseClientService.client
              .from(_usersTable)
              .select()
              .eq('user_role', UserRole.passenger)
              .order('created_at', ascending: false);
        } catch (rlse) {
          print(
              'DiscountedPassengerService: ⚠️ RLS Error - Admin may not have permission to read users table');
          print('DiscountedPassengerService: Error details: $rlse');
          print('DiscountedPassengerService: Trying without role filter...');

          // Try without role filter
          try {
            response = await SupabaseClientService.client
                .from(_usersTable)
                .select()
                .order('created_at', ascending: false);
            print(
                'DiscountedPassengerService: ✓ Successfully fetched all users (will filter by role in Dart)');
          } catch (e2) {
            // Check if it's a network error that we should retry
            final errorStr = e2.toString().toLowerCase();
            final isNetworkError = errorStr.contains('failed to fetch') ||
                errorStr.contains('network') ||
                errorStr.contains('timeout') ||
                errorStr.contains('connection');

            if (isNetworkError && retryCount < maxRetries - 1) {
              retryCount++;
              final delay = Duration(
                  milliseconds:
                      1000 * retryCount); // Exponential backoff: 1s, 2s, 3s
              print(
                  'DiscountedPassengerService: ⚠️ Network error detected, retrying in ${delay.inSeconds}s...');
              await Future.delayed(delay);
              continue; // Retry the loop
            }

            print('DiscountedPassengerService: ❌ Still failed: $e2');
            rethrow;
          }
        }

        print(
            'DiscountedPassengerService: Raw response count: ${response.length}');

        final allUsers = response
            .map((data) {
              try {
                final user = AppUser.fromMap(data);
                return user;
              } catch (e) {
                print(
                    'DiscountedPassengerService: Error mapping user data: $e');
                print('DiscountedPassengerService: Data: $data');
                return null;
              }
            })
            .where((user) => user != null)
            .cast<AppUser>()
            .toList();

        // Filter for passengers only (in case we fetched all users)
        final allPassengers = allUsers.where((user) {
          return user.userRole.toLowerCase() ==
              UserRole.passenger.toLowerCase();
        }).toList();

        print(
            'DiscountedPassengerService: Total users fetched: ${allUsers.length}');
        print(
            'DiscountedPassengerService: Total passengers (after role filter): ${allPassengers.length}');

        print(
            'DiscountedPassengerService: Total passengers mapped: ${allPassengers.length}');

        // Debug: Show all passenger types found
        print(
            'DiscountedPassengerService: === DEBUG: All passengers and their types ===');
        for (final passenger in allPassengers) {
          print(
              'DiscountedPassengerService: - ${passenger.fullName ?? passenger.email}');
          print(
              'DiscountedPassengerService:   passenger_type: "${passenger.passengerType}" (${passenger.passengerType?.runtimeType})');
          print(
              'DiscountedPassengerService:   Looking for: "${PassengerType.student}", "${PassengerType.seniorCitizen}", "${PassengerType.pwd}"');
        }
        print('DiscountedPassengerService: === END DEBUG ===');

        // Filter for discount-eligible passenger types
        // Check for: Student, Senior Citizen, Person with Disability
        // Use case-insensitive comparison and trim whitespace to handle any formatting differences
        final discountedPassengers = allPassengers.where((passenger) {
          final passengerType = passenger.passengerType?.trim();
          final fullName = passenger.fullName ?? passenger.email;

          // Normalize the passenger type for comparison (case-insensitive)
          final normalizedType = passengerType?.toLowerCase();

          // Check against all possible variations
          final isEligible = normalizedType ==
                  PassengerType.student.toLowerCase() ||
              normalizedType == PassengerType.seniorCitizen.toLowerCase() ||
              normalizedType == PassengerType.pwd.toLowerCase() ||
              normalizedType == 'pwd' || // Also check for 'pwd' abbreviation
              normalizedType == 'person with disability' ||
              normalizedType == 'senior citizen' ||
              normalizedType == 'student';

          if (isEligible) {
            print('DiscountedPassengerService: ✓ ELIGIBLE: $fullName');
            print(
                'DiscountedPassengerService:   passenger_type: "$passengerType"');
            print(
                'DiscountedPassengerService:   discount_verification_status: ${passenger.discountVerificationStatus ?? "null"}');
          } else if (passengerType != null) {
            print('DiscountedPassengerService: ✗ Not eligible: $fullName');
            print(
                'DiscountedPassengerService:   passenger_type: "$passengerType" (does not match Student/Senior Citizen/PWD)');
          } else {
            print(
                'DiscountedPassengerService: ✗ Not eligible: $fullName (passenger_type is NULL)');
          }

          return isEligible;
        }).toList();

        print(
            'DiscountedPassengerService: ========================================');
        print(
            'DiscountedPassengerService: Found ${discountedPassengers.length} discounted passengers');
        print(
            'DiscountedPassengerService: ========================================');

        if (discountedPassengers.isNotEmpty) {
          print(
              'DiscountedPassengerService: === DISCOUNTED PASSENGERS LIST ===');
          for (final passenger in discountedPassengers) {
            print(
                'DiscountedPassengerService: Full Name: ${passenger.fullName ?? "N/A"}');
            print('DiscountedPassengerService: Email: ${passenger.email}');
            print(
                'DiscountedPassengerService: Passenger Type: ${passenger.passengerType}');
            print(
                'DiscountedPassengerService: Verification Status: ${passenger.discountVerificationStatus ?? "null"}');
            print('DiscountedPassengerService: ---');
          }

          print('DiscountedPassengerService: === BREAKDOWN ===');
          final studentCount = discountedPassengers.where((p) {
            final type = p.passengerType?.toLowerCase().trim();
            return type == PassengerType.student.toLowerCase() ||
                type == 'student';
          }).length;
          final seniorCount = discountedPassengers.where((p) {
            final type = p.passengerType?.toLowerCase().trim();
            return type == PassengerType.seniorCitizen.toLowerCase() ||
                type == 'senior citizen';
          }).length;
          final pwdCount = discountedPassengers.where((p) {
            final type = p.passengerType?.toLowerCase().trim();
            return type == PassengerType.pwd.toLowerCase() ||
                type == 'person with disability' ||
                type == 'pwd';
          }).length;
          print('DiscountedPassengerService: - Students: $studentCount');
          print('DiscountedPassengerService: - Senior Citizens: $seniorCount');
          print('DiscountedPassengerService: - PWD: $pwdCount');
        } else {
          print(
              'DiscountedPassengerService: ⚠️ NO DISCOUNTED PASSENGERS FOUND');
          print(
              'DiscountedPassengerService: Make sure users have passenger_type set to:');
          print('DiscountedPassengerService:   - "Student"');
          print('DiscountedPassengerService:   - "Senior Citizen"');
          print('DiscountedPassengerService:   - "Person with Disability"');
        }

        final passengersWithUpdatedStatus =
            await _enforceYearlyStudentRenewal(discountedPassengers);
        return passengersWithUpdatedStatus;
      } catch (e, stackTrace) {
        final errorStr = e.toString().toLowerCase();
        final isNetworkError = errorStr.contains('failed to fetch') ||
            errorStr.contains('network') ||
            errorStr.contains('timeout') ||
            errorStr.contains('connection') ||
            errorStr.contains('clientexception');

        // If it's a network error and we have retries left, retry
        if (isNetworkError && retryCount < maxRetries - 1) {
          retryCount++;
          final delay = Duration(
              milliseconds:
                  1000 * retryCount); // Exponential backoff: 1s, 2s, 3s
          print('DiscountedPassengerService: ⚠️ Network error detected: $e');
          print(
              'DiscountedPassengerService: Retrying in ${delay.inSeconds}s... (attempt ${retryCount + 1}/$maxRetries)');
          await Future.delayed(delay);
          continue; // Retry the loop
        }

        // If it's not a network error or we've exhausted retries, throw
        print('DiscountedPassengerService: Error in fallback method: $e');
        print('DiscountedPassengerService: Stack trace: $stackTrace');
        rethrow;
      }
    }

    // This should never be reached, but just in case
    throw Exception(
        'Failed to fetch discounted passengers after $maxRetries attempts');
  }

  /// Fetches verification documents for a specific user
  Future<List<VerificationDocument>> getUserDocuments(String userId) async {
    try {
      return await _verificationRepository.getUserDocuments(userId);
    } catch (e) {
      print('DiscountedPassengerService: Error fetching user documents: $e');
      throw Exception('Failed to fetch user documents: $e');
    }
  }

  /// Returns true when discount should be treated as approved right now.
  /// For students, approval is valid for 1 year from the latest approved verification.
  Future<bool> isDiscountCurrentlyValid(AppUser user) async {
    if (!user.isDiscountApproved) return false;

    final isStudent = _isStudentPassengerType(user.passengerType);
    if (!isStudent) return true; // Senior/PWD stay approved until manually changed.

    final latestApprovedAt = await _getLatestApprovedVerificationDate(user.id);
    if (latestApprovedAt == null ||
        DateTime.now().difference(latestApprovedAt) >= _studentDiscountValidity) {
      await _setUserDiscountStatusToPending(user.id);
      return false;
    }

    return true;
  }

  Future<List<AppUser>> _enforceYearlyStudentRenewal(
      List<AppUser> passengers) async {
    final updatedPassengers = <AppUser>[];

    for (final passenger in passengers) {
      final isStudent = _isStudentPassengerType(passenger.passengerType);
      final isApproved = passenger.isDiscountApproved;
      if (!isStudent || !isApproved) {
        updatedPassengers.add(passenger);
        continue;
      }

      final latestApprovedAt =
          await _getLatestApprovedVerificationDate(passenger.id);
      final isExpired = latestApprovedAt == null ||
          DateTime.now().difference(latestApprovedAt) >= _studentDiscountValidity;

      if (isExpired) {
        await _setUserDiscountStatusToPending(passenger.id);
        updatedPassengers
            .add(passenger.copyWith(discountVerificationStatus: null));
      } else {
        updatedPassengers.add(passenger);
      }
    }

    return updatedPassengers;
  }

  Future<DateTime?> _getLatestApprovedVerificationDate(String userId) async {
    try {
      final documents = await getUserDocuments(userId);
      DateTime? latestApprovedAt;

      for (final document in documents) {
        final status = (document.verificationStatus ?? '').toLowerCase();
        if (status != 'approved') continue;
        final approvedAt = document.verifiedAt ?? document.uploadedAt;
        if (latestApprovedAt == null || approvedAt.isAfter(latestApprovedAt)) {
          latestApprovedAt = approvedAt;
        }
      }

      return latestApprovedAt;
    } catch (e) {
      print(
          'DiscountedPassengerService: Error reading verification documents for yearly renewal: $e');
      return null;
    }
  }

  Future<void> _setUserDiscountStatusToPending(String userId) async {
    try {
      await SupabaseClientService.client
          .from(_usersTable)
          .update({'discount_verification_status': null}).eq('id', userId);
      print(
          'DiscountedPassengerService: Student discount expired (>1 year). Status reset to pending for user: $userId');
    } catch (e) {
      print(
          'DiscountedPassengerService: Failed to reset expired student discount for user $userId: $e');
    }
  }

  bool _isStudentPassengerType(String? passengerType) {
    return (passengerType ?? '').trim().toLowerCase() == 'student';
  }

  /// Approves a user's discount verification
  /// This directly updates the user's discount_verification_status in the users table
  /// and also approves any pending documents
  /// Note: Database enum uses capitalized values: 'Pending', 'Approved', 'Rejected'
  Future<void> approveDiscountVerification({
    required String userId,
    required String verifiedBy,
  }) async {
    try {
      print(
          'DiscountedPassengerService: Approving discount verification for user: $userId');

      // First, directly update the user's discount_verification_status in the users table
      // Database enum uses capitalized values: 'Pending', 'Approved', 'Rejected'
      await SupabaseClientService.client.from(_usersTable).update(
          {'discount_verification_status': 'Approved'}).eq('id', userId);

      print(
          'DiscountedPassengerService: Updated user discount_verification_status to approved');

      // Also approve all pending documents for this user (if any)
      try {
        final documents = await getUserDocuments(userId);
        final pendingDocuments = documents.where((doc) {
          final status = doc.verificationStatus?.toLowerCase();
          return status == 'pending' || status == null;
        }).toList();

        if (pendingDocuments.isNotEmpty) {
          print(
              'DiscountedPassengerService: Approving ${pendingDocuments.length} pending documents');
          // Approve all pending documents
          // Use lowercase for database enum
          for (final document in pendingDocuments) {
            await _verificationRepository.updateVerificationStatus(
              documentId: document.id,
              status: 'approved', // Database expects lowercase
              verifiedBy: verifiedBy,
            );
          }
        }
      } catch (docError) {
        // If document update fails, log but don't fail the whole operation
        // since we've already updated the user status
        print(
            'DiscountedPassengerService: Warning - Error updating documents: $docError');
      }

      print(
          'DiscountedPassengerService: Successfully approved discount verification for user: $userId');
    } catch (e) {
      print(
          'DiscountedPassengerService: Error approving discount verification: $e');
      throw Exception('Failed to approve discount verification: $e');
    }
  }

  /// Rejects a user's discount verification
  /// This directly updates the user's discount_verification_status in the users table
  /// and also rejects any pending documents
  /// Note: Database enum uses capitalized values: 'Pending', 'Approved', 'Rejected'
  Future<void> rejectDiscountVerification({
    required String userId,
    required String verifiedBy,
    String? rejectionReason,
  }) async {
    try {
      print(
          'DiscountedPassengerService: Rejecting discount verification for user: $userId');

      // First, directly update the user's discount_verification_status in the users table
      // Database enum uses capitalized values: 'Pending', 'Approved', 'Rejected'
      await SupabaseClientService.client.from(_usersTable).update(
          {'discount_verification_status': 'Rejected'}).eq('id', userId);

      print(
          'DiscountedPassengerService: Updated user discount_verification_status to rejected');

      // Also reject all pending documents for this user (if any)
      try {
        final documents = await getUserDocuments(userId);
        final pendingDocuments = documents.where((doc) {
          final status = doc.verificationStatus?.toLowerCase();
          return status == 'pending' || status == null;
        }).toList();

        if (pendingDocuments.isNotEmpty) {
          print(
              'DiscountedPassengerService: Rejecting ${pendingDocuments.length} pending documents');
          // Reject all pending documents
          // Database enum uses capitalized values: 'Pending', 'Approved', 'Rejected'
          for (final document in pendingDocuments) {
            await _verificationRepository.updateVerificationStatus(
              documentId: document.id,
              status: 'Rejected', // Database expects capitalized
              rejectionReason:
                  rejectionReason ?? 'Verification rejected by admin',
              verifiedBy: verifiedBy,
            );
          }
        }
      } catch (docError) {
        // If document update fails, log but don't fail the whole operation
        // since we've already updated the user status
        print(
            'DiscountedPassengerService: Warning - Error updating documents: $docError');
      }

      print(
          'DiscountedPassengerService: Successfully rejected discount verification for user: $userId');
    } catch (e) {
      print(
          'DiscountedPassengerService: Error rejecting discount verification: $e');
      throw Exception('Failed to reject discount verification: $e');
    }
  }

  /// Revokes a user's discount verification
  /// This resets the discount_verification_status to null (Pending)
  /// and resets all documents back to pending status
  Future<void> revokeDiscountVerification({
    required String userId,
    required String revokedBy,
    String? reason,
  }) async {
    try {
      print(
          'DiscountedPassengerService: Revoking discount verification for user: $userId');

      // Reset the user's discount_verification_status to null (which means Pending)
      await SupabaseClientService.client
          .from(_usersTable)
          .update({'discount_verification_status': null}).eq('id', userId);

      print(
          'DiscountedPassengerService: Reset user discount_verification_status to null (Pending)');

      // Reset all approved/rejected documents back to pending
      try {
        final documents = await getUserDocuments(userId);
        final verifiedDocuments = documents.where((doc) {
          final status = doc.verificationStatus?.toLowerCase();
          return status == 'approved' || status == 'rejected';
        }).toList();

        if (verifiedDocuments.isNotEmpty) {
          print(
              'DiscountedPassengerService: Resetting ${verifiedDocuments.length} documents to pending');
          // Reset all verified documents back to pending
          for (final document in verifiedDocuments) {
            await _verificationRepository.updateVerificationStatus(
              documentId: document.id,
              status: 'Pending', // Reset to pending
              verifiedBy: revokedBy,
              clearVerificationData:
                  true, // Clear verified_at and rejection_reason
            );
          }
        }
      } catch (docError) {
        // If document update fails, log but don't fail the whole operation
        // since we've already updated the user status
        print(
            'DiscountedPassengerService: Warning - Error resetting documents: $docError');
      }

      print(
          'DiscountedPassengerService: Successfully revoked discount verification for user: $userId');
    } catch (e) {
      print(
          'DiscountedPassengerService: Error revoking discount verification: $e');
      throw Exception('Failed to revoke discount verification: $e');
    }
  }
}
