import 'package:flutter/material.dart';
import 'package:go_fare/core/theme/app_theme.dart';
import 'package:go_fare/core/features/auth/data/services/discounted_passenger_service.dart';
import 'package:go_fare/core/features/auth/data/services/supabase_auth_service.dart';
import 'package:go_fare/core/features/auth/data/repositories/supabase_user_repository.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';
import 'package:go_fare/core/features/auth/domain/entities/app_user.dart';
import 'package:go_fare/core/features/auth/domain/entities/verification_document.dart';
import 'package:go_fare/core/features/auth/presentation/pages/document_viewer_page.dart';

class ApproveDiscountedPassengersPage extends StatefulWidget {
  const ApproveDiscountedPassengersPage({super.key});

  @override
  State<ApproveDiscountedPassengersPage> createState() =>
      _ApproveDiscountedPassengersPageState();
}

class _ApproveDiscountedPassengersPageState
    extends State<ApproveDiscountedPassengersPage> {
  final _discountedPassengerService = DiscountedPassengerService();
  List<AppUser> _discountedPassengers = [];
  Map<String, List<VerificationDocument>> _userDocuments = {};
  bool _isLoadingPassengers = false;
  Map<String, bool> _processingUsers = {};
  Map<String, String?> _documentLoadErrors =
      {}; // Track errors loading documents per user
  String? _currentUserId;

  @override
  void initState() {
    super.initState();
    _getCurrentUserId();
    _loadDiscountedPassengers();
  }

  /// Get current user ID for verification
  Future<void> _getCurrentUserId() async {
    try {
      final authService = SupabaseAuthService(
        SupabaseUserRepository(),
        SupabaseClientService.client,
      );
      final user = await authService.getCurrentUser();
      if (user != null) {
        setState(() {
          _currentUserId = user.id;
        });
      }
    } catch (e) {
      print(
          'ApproveDiscountedPassengersPage: Error getting current user ID: $e');
    }
  }

  /// Load discounted passengers with their documents
  Future<void> _loadDiscountedPassengers() async {
    print('ApproveDiscountedPassengersPage: Loading discounted passengers...');
    setState(() => _isLoadingPassengers = true);

    try {
      print(
          'ApproveDiscountedPassengersPage: Calling getDiscountedPassengers()...');
      final passengers =
          await _discountedPassengerService.getDiscountedPassengers();
      print(
          'ApproveDiscountedPassengersPage: Received ${passengers.length} discounted passengers');

      final documentsMap = <String, List<VerificationDocument>>{};
      final documentErrors = <String, String?>{};

      // Load documents for each passenger
      for (final passenger in passengers) {
        try {
          print(
              'ApproveDiscountedPassengersPage: Loading documents for ${passenger.fullName ?? passenger.email} (${passenger.passengerType})');
          final documents =
              await _discountedPassengerService.getUserDocuments(passenger.id);
          documentsMap[passenger.id] = documents;
          documentErrors[passenger.id] = null; // Clear any previous errors
          print(
              'ApproveDiscountedPassengersPage: Found ${documents.length} documents for ${passenger.fullName ?? passenger.email}');
        } catch (e) {
          print(
              'ApproveDiscountedPassengersPage: Error loading documents for user ${passenger.id}: $e');
          documentsMap[passenger.id] = [];
          documentErrors[passenger.id] = e.toString(); // Store the error
        }
      }

      print(
          'ApproveDiscountedPassengersPage: Successfully loaded ${passengers.length} discounted passengers with documents');
      if (mounted) {
        setState(() {
          _discountedPassengers = passengers;
          _userDocuments = documentsMap;
          _documentLoadErrors = documentErrors;
          _isLoadingPassengers = false;
        });
      }
    } catch (e, stackTrace) {
      print(
          'ApproveDiscountedPassengersPage: Error loading discounted passengers: $e');
      print('ApproveDiscountedPassengersPage: Stack trace: $stackTrace');

      // Check if it's an RLS/permission error (more specific check)
      final errorString = e.toString().toLowerCase();
      final isRLSError = errorString.contains('permission denied') ||
          errorString.contains('policy violation') ||
          errorString.contains('row-level security') ||
          errorString.contains('new row violates row-level security policy') ||
          (errorString.contains('failed to fetch') &&
              (errorString.contains('403') ||
                  errorString.contains('permission')));

      // Check if it's a network error (transient, should retry)
      final isNetworkError = errorString.contains('failed to fetch') &&
          !isRLSError &&
          (errorString.contains('network') ||
              errorString.contains('timeout') ||
              errorString.contains('connection'));

      if (mounted) {
        setState(() {
          _discountedPassengers = [];
          _userDocuments = {};
          _documentLoadErrors = {};
          _isLoadingPassengers = false;
        });

        // Show appropriate error message
        if (isRLSError) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'Permission Error: Admin needs RLS policy to view users. Please run the FIX_ADMIN_RLS_COMPLETE.sql migration in Supabase.',
                style: TextStyle(fontSize: 12),
              ),
              backgroundColor: AppColors.errorRed,
              duration: const Duration(seconds: 8),
              action: SnackBarAction(
                label: 'Retry',
                textColor: Colors.white,
                onPressed: () => _loadDiscountedPassengers(),
              ),
            ),
          );
        } else if (isNetworkError) {
          // Network error - show retry option
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'Network error. Please check your connection and try again.',
                style: TextStyle(fontSize: 12),
              ),
              backgroundColor: AppColors.warmYellow,
              duration: const Duration(seconds: 5),
              action: SnackBarAction(
                label: 'Retry',
                textColor: Colors.white,
                onPressed: () => _loadDiscountedPassengers(),
              ),
            ),
          );
        } else {
          // Other error - show generic message with retry
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Error loading passengers: ${e.toString().length > 100 ? e.toString().substring(0, 100) + "..." : e.toString()}',
                style: const TextStyle(fontSize: 12),
              ),
              backgroundColor: AppColors.errorRed,
              duration: const Duration(seconds: 5),
              action: SnackBarAction(
                label: 'Retry',
                textColor: Colors.white,
                onPressed: () => _loadDiscountedPassengers(),
              ),
            ),
          );
        }
      }
    }
  }

  /// Approve discount verification for a user
  Future<void> _approveDiscount(String userId) async {
    if (_currentUserId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to verify: User ID not found'),
          backgroundColor: AppColors.errorRed,
        ),
      );
      return;
    }

    setState(() => _processingUsers[userId] = true);

    try {
      await _discountedPassengerService.approveDiscountVerification(
        userId: userId,
        verifiedBy: _currentUserId!,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Discount verification approved successfully'),
            backgroundColor: AppColors.freshGreen,
          ),
        );
        // Reload passengers to reflect changes
        await _loadDiscountedPassengers();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to approve: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _processingUsers[userId] = false);
      }
    }
  }

  /// Revoke discount verification for a user (reset to pending)
  Future<void> _revokeDiscount(String userId) async {
    if (_currentUserId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to revoke: User ID not found'),
          backgroundColor: AppColors.errorRed,
        ),
      );
      return;
    }

    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Revoke Discount Verification'),
        content: const Text(
          'This will reset the discount verification status to pending. '
          'The user will need to be verified again. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.warmYellow,
            ),
            child: const Text('Revoke'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _processingUsers[userId] = true);

    try {
      await _discountedPassengerService.revokeDiscountVerification(
        userId: userId,
        revokedBy: _currentUserId!,
        reason: 'Verification revoked by admin',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Discount verification revoked successfully'),
            backgroundColor: AppColors.warmYellow,
          ),
        );
        // Reload passengers to reflect changes
        await _loadDiscountedPassengers();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to revoke: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _processingUsers[userId] = false);
      }
    }
  }

  /// Reject discount verification for a user
  Future<void> _rejectDiscount(String userId) async {
    if (_currentUserId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to verify: User ID not found'),
          backgroundColor: AppColors.errorRed,
        ),
      );
      return;
    }

    // Show dialog to get rejection reason
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reject Discount Verification'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Please provide a reason for rejection:'),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                hintText: 'Rejection reason',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'Reject',
              style: TextStyle(color: AppColors.errorRed),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _processingUsers[userId] = true);

    try {
      await _discountedPassengerService.rejectDiscountVerification(
        userId: userId,
        verifiedBy: _currentUserId!,
        rejectionReason: reasonController.text.isNotEmpty
            ? reasonController.text
            : 'Verification rejected by admin',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Discount verification rejected'),
            backgroundColor: AppColors.errorRed,
          ),
        );
        // Reload passengers to reflect changes
        await _loadDiscountedPassengers();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to reject: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _processingUsers[userId] = false);
      }
    }
  }

  /// Open document in viewer page
  void _openDocument(VerificationDocument document) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => DocumentViewerPage(
          documentUrl: document.documentUrl,
          documentName: document.originalFileName,
          documentType: document.documentTypeLabel,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Approve Discounted Passengers'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _isLoadingPassengers ? null : _loadDiscountedPassengers,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: _isLoadingPassengers
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : _discountedPassengers.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.people_outline,
                          size: 64,
                          color: AppColors.coolGray,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'No Discounted Passengers Found',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: AppColors.darkGray,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'We are looking for passengers with the following types:',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.coolGray,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Card(
                          elevation: 2,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildTypeRow('Student'),
                                const Divider(),
                                _buildTypeRow('Senior Citizen'),
                                const Divider(),
                                _buildTypeRow('Person with Disability'),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'Check the console logs for detailed information about what was found in the database.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.coolGray,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: _loadDiscountedPassengers,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Refresh'),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Header info
                    Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Review and approve discount verification for:',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.darkGray,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                _buildPassengerTypeChip('Student'),
                                const SizedBox(width: 8),
                                _buildPassengerTypeChip('Senior Citizen'),
                                const SizedBox(width: 8),
                                _buildPassengerTypeChip('PWD'),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Total: ${_discountedPassengers.length} passengers',
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppColors.coolGray,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Passenger list
                    ..._discountedPassengers.map((passenger) =>
                        _buildPassengerCard(
                            passenger, _userDocuments[passenger.id] ?? [])),
                  ],
                ),
    );
  }

  Widget _buildPassengerTypeChip(String label) {
    return Chip(
      label: Text(label),
      backgroundColor: AppColors.deepBlue.withOpacity(0.1),
      labelStyle: const TextStyle(fontSize: 12),
    );
  }

  Widget _buildTypeRow(String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _buildPassengerCard(
      AppUser passenger, List<VerificationDocument> documents) {
    final status = passenger.discountVerificationStatus ?? 'Pending';
    final statusColor = status.toLowerCase() == 'approved'
        ? AppColors.freshGreen
        : status.toLowerCase() == 'rejected'
            ? AppColors.errorRed
            : AppColors.warmYellow;

    final isProcessing = _processingUsers[passenger.id] ?? false;
    final rejectionReason = _getPassengerRejectionReason(documents);

    return Card(
      elevation: 4,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: ExpansionTile(
        title: Text(
          passenger.fullName ?? passenger.email,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              'Type: ${passenger.passengerType ?? "N/A"}',
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Status: $status',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            if (status.toLowerCase() == 'rejected' &&
                rejectionReason != null &&
                rejectionReason.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Rejection reason: $rejectionReason',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.errorRed,
                ),
              ),
            ],
          ],
        ),
        trailing: isProcessing
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : null,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // User details
                _buildInfoRow('Email', passenger.email),
                if (passenger.phoneNumber != null)
                  _buildInfoRow('Phone', passenger.phoneNumber!),
                const Divider(height: 24),
                // Documents section
                const Text(
                  'Verification Documents:',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 8),
                if (_documentLoadErrors[passenger.id] != null)
                  // Show error message if there was an error loading documents
                  Card(
                    color: AppColors.errorRed.withOpacity(0.1),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.error_outline,
                                size: 18,
                                color: AppColors.errorRed,
                              ),
                              const SizedBox(width: 8),
                              const Text(
                                'Error loading documents',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.errorRed,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _documentLoadErrors[passenger.id] ??
                                'Unknown error',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.coolGray,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: () async {
                              // Retry loading documents for this user
                              try {
                                final docs = await _discountedPassengerService
                                    .getUserDocuments(passenger.id);
                                setState(() {
                                  _userDocuments[passenger.id] = docs;
                                  _documentLoadErrors[passenger.id] = null;
                                });
                              } catch (e) {
                                setState(() {
                                  _documentLoadErrors[passenger.id] =
                                      e.toString();
                                });
                              }
                            },
                            icon: const Icon(Icons.refresh, size: 16),
                            label: const Text('Retry'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (documents.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'No documents uploaded',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.coolGray,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  )
                else
                  ...documents.map((doc) => _buildDocumentCard(doc)),
                const SizedBox(height: 16),
                // Action buttons
                if (status.toLowerCase() == 'pending' ||
                    status.toLowerCase() == 'rejected')
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: isProcessing
                              ? null
                              : () => _approveDiscount(passenger.id),
                          icon: const Icon(Icons.check_circle, size: 20),
                          label: const Text('Approve'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.freshGreen,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: isProcessing
                              ? null
                              : () => _rejectDiscount(passenger.id),
                          icon: const Icon(Icons.cancel, size: 20),
                          label: const Text('Reject'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.errorRed,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                    ],
                  )
                else if (status.toLowerCase() == 'approved')
                  // Show revoke button for approved status
                  ElevatedButton.icon(
                    onPressed: isProcessing
                        ? null
                        : () => _revokeDiscount(passenger.id),
                    icon: const Icon(Icons.undo, size: 20),
                    label: const Text('Revoke Verification'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.warmYellow,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String? _getPassengerRejectionReason(List<VerificationDocument> documents) {
    for (final document in documents) {
      final reason = document.rejectionReason?.trim();
      if (reason != null && reason.isNotEmpty) {
        return reason;
      }
    }
    return null;
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              '$label:',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.coolGray,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDocumentCard(VerificationDocument document) {
    final docStatus = document.verificationStatus ?? 'Pending';
    final docStatusColor = docStatus.toLowerCase() == 'approved'
        ? AppColors.freshGreen
        : docStatus.toLowerCase() == 'rejected'
            ? AppColors.errorRed
            : AppColors.warmYellow;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: docStatusColor.withOpacity(0.3)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _openDocument(document),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: docStatusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(
                  Icons.description,
                  color: docStatusColor,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      document.documentTypeLabel,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      document.originalFileName,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.coolGray,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right,
                color: AppColors.coolGray,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
