import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as path;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:go_fare/core/features/auth/domain/entities/app_user.dart';
import 'package:go_fare/core/features/auth/data/services/supabase_auth_service.dart';
import 'package:go_fare/core/features/auth/data/services/discounted_passenger_service.dart';
import 'package:go_fare/core/features/auth/domain/services/auth_service.dart';
import 'package:go_fare/core/features/auth/data/repositories/supabase_user_repository.dart';
import 'package:go_fare/core/features/hardware/presentation/pages/rfid_card_management_page.dart';
import 'package:go_fare/core/features/wallet/presentation/pages/spending_history_page.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';
import 'package:go_fare/core/theme/app_theme.dart';

/// User profile management page
class UserProfilePage extends StatefulWidget {
  const UserProfilePage({super.key});

  @override
  State<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  static const int _maxProfileImageSizeBytes = 5 * 1024 * 1024; // 5 MB
  static const int _maxRawProfileImageSizeBytes = 20 * 1024 * 1024; // 20 MB
  static const Set<String> _allowedProfileImageExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
  };

  late final AuthService _authService;
  final _discountedPassengerService = DiscountedPassengerService();
  AppUser? _currentUser;
  String? _discountRejectionReason;
  String? _profileImageUrl;
  bool _isLoading = true;
  bool _isEditing = false;
  bool _isUpdating = false;
  bool _isUploadingProfileImage = false;

  // Form controllers
  final _fullNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _authService = SupabaseAuthService(
      SupabaseUserRepository(),
      SupabaseClientService.client,
    );
    _loadUserProfile();
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _loadUserProfile() async {
    setState(() => _isLoading = true);
    try {
      final user = await _authService.getCurrentUser();
      if (user != null) {
        final rejectionReason = await _getLatestRejectionReason(user.id);
        final authUser = SupabaseClientService.client.auth.currentUser;
        final avatarUrl = authUser?.userMetadata?['avatar_url'] as String?;
        setState(() {
          _currentUser = user;
          _discountRejectionReason = rejectionReason;
          _profileImageUrl = (avatarUrl ?? '').trim().isEmpty ? null : avatarUrl;
          _fullNameController.text = user.fullName ?? '';
          _phoneController.text = user.phoneNumber ?? '';
          _emailController.text = user.email;
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
        if (mounted) {
          _showError('Failed to load user profile');
        }
      }
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        _showError('Error loading profile: ${e.toString()}');
      }
    }
  }

  Future<String?> _getLatestRejectionReason(String userId) async {
    try {
      final documents = await _discountedPassengerService.getUserDocuments(userId);
      for (final document in documents) {
        final reason = document.rejectionReason?.trim();
        final isRejected = (document.verificationStatus ?? '').toLowerCase() == 'rejected';
        if (isRejected && reason != null && reason.isNotEmpty) {
          return reason;
        }
      }
    } catch (_) {
      // Keep profile loading resilient even if document lookup fails.
    }
    return null;
  }

  Future<void> _updateProfile() async {
    if (_currentUser == null) return;

    setState(() => _isUpdating = true);
    try {
      final updatedUser = _currentUser!.copyWith(
        fullName: _fullNameController.text.trim().isEmpty
            ? null
            : _fullNameController.text.trim(),
        phoneNumber: _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
      );

      await _authService.updateUserProfile(updatedUser);

      setState(() {
        _currentUser = updatedUser;
        _isEditing = false;
        _isUpdating = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile updated successfully'),
            backgroundColor: AppColors.freshGreen,
          ),
        );
      }
    } catch (e) {
      setState(() => _isUpdating = false);
      if (mounted) {
        _showError('Failed to update profile: ${e.toString()}');
      }
    }
  }

  Future<void> _changePassword() async {
    final currentPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();
    final confirmPasswordController = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: currentPasswordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Current Password',
                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: newPasswordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'New Password',
                prefixIcon: Icon(Icons.lock),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: confirmPasswordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Confirm New Password',
                prefixIcon: Icon(Icons.lock),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (newPasswordController.text !=
                  confirmPasswordController.text) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Passwords do not match'),
                    backgroundColor: AppColors.errorRed,
                  ),
                );
                return;
              }
              Navigator.of(context).pop(true);
            },
            child: const Text('Change Password'),
          ),
        ],
      ),
    );

    if (result == true) {
      try {
        await _authService.changePassword(
          currentPasswordController.text,
          newPasswordController.text,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Password changed successfully'),
              backgroundColor: AppColors.freshGreen,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          _showError('Failed to change password: ${e.toString()}');
        }
      }
    }

    currentPasswordController.dispose();
    newPasswordController.dispose();
    confirmPasswordController.dispose();
  }

  Future<void> _pickAndUploadProfileImage() async {
    if (_currentUser == null || _isUploadingProfileImage) return;

    setState(() => _isUploadingProfileImage = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );

      if (picked == null || picked.files.isEmpty || picked.files.first.bytes == null) {
        setState(() => _isUploadingProfileImage = false);
        return;
      }

      final file = picked.files.first;
      final extension = path.extension(file.name).toLowerCase();
      final safeExtension = extension.isEmpty ? '.jpg' : extension;
      if (!_allowedProfileImageExtensions.contains(safeExtension)) {
        if (!mounted) return;
        setState(() => _isUploadingProfileImage = false);
        _showError('Only JPG and PNG images are allowed.');
        return;
      }

      final fileBytes = file.bytes!;
      if (fileBytes.length > _maxRawProfileImageSizeBytes) {
        if (!mounted) return;
        setState(() => _isUploadingProfileImage = false);
        _showError('Image is too large. Please select an image below 20 MB.');
        return;
      }

      final compressedBytes = await _compressProfileImage(
        fileBytes: fileBytes,
        extension: safeExtension,
      );
      if (compressedBytes == null) {
        if (!mounted) return;
        setState(() => _isUploadingProfileImage = false);
        _showError('Unable to process image. Please try another photo.');
        return;
      }

      if (compressedBytes.length > _maxProfileImageSizeBytes) {
        if (!mounted) return;
        setState(() => _isUploadingProfileImage = false);
        _showError(
          'Image must be 5 MB or smaller after compression. Please choose a smaller image.',
        );
        return;
      }

      final filePath =
          '${_currentUser!.id}/profile/avatar_${DateTime.now().millisecondsSinceEpoch}$safeExtension';

      await SupabaseClientService.client.storage
          .from('verification-documents')
          .uploadBinary(
            filePath,
            compressedBytes,
            fileOptions: const FileOptions(upsert: true),
          );

      final publicUrl = SupabaseClientService.client.storage
          .from('verification-documents')
          .getPublicUrl(filePath);

      await SupabaseClientService.client.auth.updateUser(
        UserAttributes(
          data: {'avatar_url': publicUrl},
        ),
      );

      if (!mounted) return;
      setState(() {
        _profileImageUrl = publicUrl;
        _isUploadingProfileImage = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile picture updated successfully'),
          backgroundColor: AppColors.freshGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploadingProfileImage = false);
      _showError('Failed to upload profile picture: ${e.toString()}');
    }
  }

  Future<Uint8List?> _compressProfileImage({
    required Uint8List fileBytes,
    required String extension,
  }) async {
    final format = extension == '.png'
        ? CompressFormat.png
        : CompressFormat.jpeg;

    // Attempt progressively stronger compression until the target size is met.
    const qualitySteps = [85, 75, 65, 55, 45];
    const dimensionSteps = [1440, 1280, 1080, 900, 720];
    Uint8List? bestAttempt;

    for (final maxDimension in dimensionSteps) {
      for (final quality in qualitySteps) {
        final compressed = await FlutterImageCompress.compressWithList(
          fileBytes,
          format: format,
          quality: quality,
          minWidth: maxDimension,
          minHeight: maxDimension,
          keepExif: false,
        );

        if (compressed.isNotEmpty) {
          bestAttempt = Uint8List.fromList(compressed);
          if (bestAttempt.length <= _maxProfileImageSizeBytes) {
            return bestAttempt;
          }
        }
      }
    }

    return bestAttempt;
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.errorRed,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_currentUser == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: const Center(
          child: Text('Failed to load user profile'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          if (!_isEditing)
            IconButton(
              onPressed: () => setState(() => _isEditing = true),
              icon: const Icon(Icons.edit),
              tooltip: 'Edit Profile',
            )
          else ...[
            IconButton(
              onPressed:
                  _isUpdating ? null : () => setState(() => _isEditing = false),
              icon: const Icon(Icons.close),
              tooltip: 'Cancel',
            ),
            IconButton(
              onPressed: _isUpdating ? null : _updateProfile,
              icon: _isUpdating
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              tooltip: 'Save Changes',
            ),
          ],
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Profile Header
            _buildProfileHeader(),
            const SizedBox(height: 24),

            // Profile Information
            _buildProfileSection(),
            const SizedBox(height: 24),

            // Account Settings
            _buildAccountSection(),
            const SizedBox(height: 24),

            // Verification Status (for passengers with discounts)
            if (_currentUser!.hasDiscount) _buildVerificationSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileHeader() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            GestureDetector(
              onTap: _pickAndUploadProfileImage,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircleAvatar(
                    radius: 50,
                    backgroundColor: AppColors.deepBlue.withOpacity(0.1),
                    backgroundImage: (_profileImageUrl != null &&
                            _profileImageUrl!.isNotEmpty)
                        ? NetworkImage(_profileImageUrl!)
                        : null,
                    child: (_profileImageUrl == null || _profileImageUrl!.isEmpty)
                        ? Icon(
                            Icons.person,
                            size: 50,
                            color: AppColors.deepBlue,
                          )
                        : null,
                  ),
                  if (_isUploadingProfileImage)
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.35),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: SizedBox(
                          width: 26,
                          height: 26,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(
                        color: AppColors.deepBlue,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.camera_alt,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tap photo to update',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.coolGray,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _currentUser!.fullName ?? 'No name provided',
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppColors.darkGray,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _currentUser!.email,
              style: const TextStyle(
                fontSize: 16,
                color: AppColors.coolGray,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: _getRoleColor().withOpacity(0.1),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _getRoleColor().withOpacity(0.3)),
              ),
              child: Text(
                _currentUser!.userRole,
                style: TextStyle(
                  color: _getRoleColor(),
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileSection() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Personal Information',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.deepBlue,
              ),
            ),
            const SizedBox(height: 20),
            _buildInfoField(
              label: 'Full Name',
              value: _currentUser!.fullName ?? 'Not provided',
              controller: _fullNameController,
              icon: Icons.person_outline,
              enabled: _isEditing,
            ),
            const SizedBox(height: 16),
            _buildInfoField(
              label: 'Email Address',
              value: _currentUser!.email,
              controller: _emailController,
              icon: Icons.email_outlined,
              enabled: false, // Email cannot be changed
            ),
            const SizedBox(height: 16),
            _buildInfoField(
              label: 'Phone Number',
              value: _currentUser!.phoneNumber ?? 'Not provided',
              controller: _phoneController,
              icon: Icons.phone_outlined,
              enabled: _isEditing,
            ),
            if (_currentUser!.dateOfBirth != null) ...[
              const SizedBox(height: 16),
              _buildInfoField(
                label: 'Date of Birth',
                value: _formatDate(_currentUser!.dateOfBirth!),
                icon: Icons.cake_outlined,
                enabled: false,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAccountSection() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Account Settings',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.deepBlue,
              ),
            ),
            const SizedBox(height: 20),
            ListTile(
              leading:
                  const Icon(Icons.lock_outline, color: AppColors.deepBlue),
              title: const Text('Change Password'),
              subtitle: const Text('Update your account password'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: _changePassword,
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.credit_card, color: AppColors.deepBlue),
              title: const Text('Manage Cards'),
              subtitle: const Text('Link and manage your Go Fare cards'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () {
                if (_currentUser != null) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => RFIDCardManagementPage(
                        userId: _currentUser!.id,
                      ),
                    ),
                  );
                }
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.history, color: AppColors.deepBlue),
              title: const Text('Transaction History'),
              subtitle: const Text('View your payment and travel history'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const SpendingHistoryPage(),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVerificationSection() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Discount Verification',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.deepBlue,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _getVerificationColor().withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border:
                    Border.all(color: _getVerificationColor().withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Icon(
                    _getVerificationIcon(),
                    color: _getVerificationColor(),
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_currentUser!.passengerType} Discount',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: _getVerificationColor(),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _getVerificationMessage(),
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.coolGray,
                          ),
                        ),
                        if (_currentUser!.discountVerificationStatus == 'Rejected' &&
                            _discountRejectionReason != null &&
                            _discountRejectionReason!.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Reason: $_discountRejectionReason',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.errorRed,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoField({
    required String label,
    required String value,
    required IconData icon,
    TextEditingController? controller,
    bool enabled = false,
  }) {
    return Row(
      children: [
        Icon(icon, color: AppColors.deepBlue, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: enabled && controller != null
              ? TextFormField(
                  controller: controller,
                  decoration: InputDecoration(
                    labelText: label,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide:
                          const BorderSide(color: AppColors.deepBlue, width: 2),
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.coolGray,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 16,
                        color: AppColors.darkGray,
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Color _getRoleColor() {
    switch (_currentUser!.userRole) {
      case 'Admin':
        return AppColors.errorRed;
      case 'Transport Operator':
        return AppColors.warmYellow;
      case 'Passenger':
      default:
        return AppColors.deepBlue;
    }
  }

  Color _getVerificationColor() {
    switch (_currentUser!.discountVerificationStatus) {
      case 'Approved':
        return AppColors.freshGreen;
      case 'Pending':
        return AppColors.warmYellow;
      case 'Rejected':
        return AppColors.errorRed;
      default:
        return AppColors.coolGray;
    }
  }

  IconData _getVerificationIcon() {
    switch (_currentUser!.discountVerificationStatus) {
      case 'Approved':
        return Icons.check_circle;
      case 'Pending':
        return Icons.pending;
      case 'Rejected':
        return Icons.cancel;
      default:
        return Icons.help;
    }
  }

  String _getVerificationMessage() {
    switch (_currentUser!.discountVerificationStatus) {
      case 'Approved':
        return 'Your discount is approved and active';
      case 'Pending':
        return 'Your discount verification is under review';
      case 'Rejected':
        return 'Your discount verification was rejected. Please contact support.';
      default:
        return 'Verification status unknown';
    }
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }
}
