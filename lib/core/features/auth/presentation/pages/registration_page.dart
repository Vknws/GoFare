import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_fare/core/theme/app_theme.dart';
import 'package:go_fare/core/features/auth/data/services/supabase_auth_service.dart';
import 'package:go_fare/core/features/auth/domain/services/auth_service.dart';
import 'package:go_fare/core/features/auth/data/repositories/supabase_user_repository.dart';
import 'package:go_fare/core/features/auth/data/repositories/supabase_verification_repository.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';

enum EligibilityType { regular, pwd, senior, student }

class RegistrationPage extends StatefulWidget {
  const RegistrationPage({super.key});

  @override
  State<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends State<RegistrationPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  // Auth service
  late final AuthService _authService;
  late final SupabaseVerificationRepository _verificationRepo;

  // Common fields
  final TextEditingController _fullNameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  // Date of birth
  DateTime? _selectedDateOfBirth;

  // PWD fields
  final TextEditingController _pwdIdNumberController = TextEditingController();
  final TextEditingController _pwdIssuingOfficeController =
      TextEditingController();
  String? _pwdIdFileName;
  Uint8List? _pwdIdFileBytes;

  // Senior fields
  final TextEditingController _seniorIdNumberController =
      TextEditingController();
  final TextEditingController _seniorIssuingMunicipalityController =
      TextEditingController();
  String? _seniorIdFileName;
  Uint8List? _seniorIdFileBytes;

  // Student fields
  final TextEditingController _schoolNameController = TextEditingController();
  final TextEditingController _schoolAddressController =
      TextEditingController();
  final TextEditingController _schoolIdNumberController =
      TextEditingController();
  String? _validatedStudentIdFileName;
  Uint8List? _validatedStudentIdFileBytes;
  String? _matriculationFormFileName;
  Uint8List? _matriculationFormFileBytes;

  EligibilityType _eligibility = EligibilityType.regular;
  bool _isSubmitting = false;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _authService = SupabaseAuthService(
      SupabaseUserRepository(),
      SupabaseClientService.client,
    );
    _verificationRepo = SupabaseVerificationRepository();
  }

  Future<void> _selectDateOfBirth() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDateOfBirth ??
          DateTime.now().subtract(
              const Duration(days: 365 * 18)), // Default to 18 years ago
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: AppColors.deepBlue,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Colors.black,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedDateOfBirth) {
      setState(() {
        _selectedDateOfBirth = picked;
      });
    }
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _pwdIdNumberController.dispose();
    _pwdIssuingOfficeController.dispose();
    _seniorIdNumberController.dispose();
    _seniorIssuingMunicipalityController.dispose();
    _schoolNameController.dispose();
    _schoolAddressController.dispose();
    _schoolIdNumberController.dispose();
    super.dispose();
  }

  Future<void> _pickFile({
    required ValueChanged<String> onFileNameChanged,
    required ValueChanged<Uint8List> onFileBytesChanged,
  }) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
        allowMultiple: false,
        withData: true, // This ensures bytes are loaded on all platforms
      );

      if (result != null && result.files.single.bytes != null) {
        final fileBytes = result.files.single.bytes!;
        final fileName = result.files.single.name;

        onFileNameChanged(fileName);
        onFileBytesChanged(fileBytes);

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('File selected: $fileName')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to pick file: $e'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    // Validate date of birth
    if (_selectedDateOfBirth == null) {
      _showError('Please select your date of birth.');
      return;
    }

    // Category-specific validations
    switch (_eligibility) {
      case EligibilityType.pwd:
        if (_pwdIdFileBytes == null) {
          _showError('Please upload a valid PWD ID.');
          return;
        }
      case EligibilityType.senior:
        if (_seniorIdFileBytes == null) {
          _showError('Please upload your Senior Citizen ID.');
          return;
        }
      case EligibilityType.student:
        if (_validatedStudentIdFileBytes == null) {
          _showError('Please upload a validated Student ID.');
          return;
        }
      case EligibilityType.regular:
        break;
    }

    setState(() => _isSubmitting = true);

    try {
      // Convert EligibilityType to passenger_type enum value
      String passengerType;
      switch (_eligibility) {
        case EligibilityType.regular:
          passengerType = 'Regular';
        case EligibilityType.pwd:
          passengerType = 'Person with Disability';
        case EligibilityType.senior:
          passengerType = 'Senior Citizen';
        case EligibilityType.student:
          passengerType = 'Student';
      }

      // Register user with auth service
      final user = await _authService.signUpWithEmail(
        _emailController.text.trim(),
        _passwordController.text,
        fullName: _fullNameController.text.trim(),
        phoneNumber: _phoneController.text.trim(),
        userRole: 'Passenger',
        passengerType: passengerType,
        dateOfBirth: _selectedDateOfBirth,
      );

      if (!mounted) return;

      if (user != null) {
        // Upload verification documents for non-regular passengers
        if (_eligibility != EligibilityType.regular) {
          try {
            switch (_eligibility) {
              case EligibilityType.pwd:
                await _verificationRepo.uploadDocument(
                  userId: user.id,
                  fileBytes: _pwdIdFileBytes!,
                  fileName: _pwdIdFileName!,
                  documentType: 'pwd_id',
                  passengerType: passengerType,
                );
              case EligibilityType.senior:
                await _verificationRepo.uploadDocument(
                  userId: user.id,
                  fileBytes: _seniorIdFileBytes!,
                  fileName: _seniorIdFileName!,
                  documentType: 'senior_id',
                  passengerType: passengerType,
                );
              case EligibilityType.student:
                await _verificationRepo.uploadDocument(
                  userId: user.id,
                  fileBytes: _validatedStudentIdFileBytes!,
                  fileName: _validatedStudentIdFileName!,
                  documentType: 'student_id',
                  passengerType: passengerType,
                );
                // Upload matriculation form if provided
                if (_matriculationFormFileBytes != null) {
                  await _verificationRepo.uploadDocument(
                    userId: user.id,
                    fileBytes: _matriculationFormFileBytes!,
                    fileName: _matriculationFormFileName!,
                    documentType: 'matriculation_form',
                    passengerType: passengerType,
                  );
                }
              case EligibilityType.regular:
                break;
            }
          } catch (e) {
            // Document upload failed, but user is registered
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                    'Account created, but document upload failed: ${e.toString()}'),
                backgroundColor: AppColors.warmYellow,
              ),
            );
            Navigator.pop(context);
            return;
          }
        }

        final message = _eligibility == EligibilityType.regular
            ? 'Registration complete!'
            : 'Registration complete. Your discount verification is pending approval.';

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: AppColors.freshGreen,
          ),
        );
        Navigator.pop(context);
      } else {
        _showError('Registration failed. Please try again.');
      }
    } catch (e) {
      if (!mounted) return;
      _showError('Registration failed: ${e.toString()}');
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.errorRed),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildTextField(
                  controller: _fullNameController,
                  label: 'Full Name',
                  icon: Icons.person_outline,
                  validator: (v) => (v == null || v.isEmpty)
                      ? 'Please enter your full name'
                      : null,
                ),
                const SizedBox(height: 12),
                _buildTextField(
                  controller: _phoneController,
                  label: 'Cellphone Number (0xxxxxxxxxx)',
                  icon: Icons.phone_iphone,
                  keyboardType: TextInputType.phone,
                  validator: (v) {
                    if (v == null || v.isEmpty) {
                      return 'Please enter your cellphone number';
                    }
                    final reg = RegExp(r'^0\d{10}$');
                    if (!reg.hasMatch(v)) {
                      return 'Format must be 0 followed by 10 digits';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                // Date of Birth Field
                InkWell(
                  onTap: _selectDateOfBirth,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_today,
                          color: AppColors.deepBlue,
                          size: 20,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _selectedDateOfBirth != null
                                ? '${_selectedDateOfBirth!.day}/${_selectedDateOfBirth!.month}/${_selectedDateOfBirth!.year}'
                                : 'Date of Birth',
                            style: TextStyle(
                              color: _selectedDateOfBirth != null
                                  ? Colors.black
                                  : Colors.grey.shade600,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.arrow_drop_down,
                          color: Colors.grey.shade600,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _buildTextField(
                  controller: _emailController,
                  label: 'Email',
                  icon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) {
                    if (v == null || v.isEmpty) {
                      return 'Please enter your email';
                    }
                    if (!v.contains('@')) return 'Please enter a valid email';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                _buildTextField(
                  controller: _passwordController,
                  label: 'Password',
                  icon: Icons.lock_outline,
                  obscureText: _obscurePassword,
                  suffix: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setState(() {
                      _obscurePassword = !_obscurePassword;
                    }),
                  ),
                  validator: (v) {
                    if (v == null || v.isEmpty) {
                      return 'Please enter your password';
                    }
                    if (v.length < 6) {
                      return 'Password must be at least 6 characters';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                _buildEligibilitySelector(),
                const SizedBox(height: 12),
                _buildEligibilityFields(),
                const SizedBox(height: 20),
                SizedBox(
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _isSubmitting ? null : _submit,
                    child: _isSubmitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          )
                        : const Text('Create Account'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEligibilitySelector() {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: 'Passenger Type (20% discount if eligible)',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<EligibilityType>(
          value: _eligibility,
          items: const [
            DropdownMenuItem(
              value: EligibilityType.regular,
              child: Text('Regular Passenger (No discount)'),
            ),
            DropdownMenuItem(
              value: EligibilityType.pwd,
              child: Text('Person with Disability (PWD) - 20% discount'),
            ),
            DropdownMenuItem(
              value: EligibilityType.senior,
              child: Text('Senior Citizen - 20% discount'),
            ),
            DropdownMenuItem(
              value: EligibilityType.student,
              child: Text('Student - 20% discount'),
            ),
          ],
          onChanged: (val) => setState(() => _eligibility = val!),
        ),
      ),
    );
  }

  Widget _buildEligibilityFields() {
    switch (_eligibility) {
      case EligibilityType.regular:
        return const SizedBox.shrink();
      case EligibilityType.pwd:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTextField(
              controller: _pwdIdNumberController,
              label: 'PWD ID Number',
              icon: Icons.badge_outlined,
              validator: (v) => (v == null || v.isEmpty)
                  ? 'Please enter your PWD ID number'
                  : null,
            ),
            const SizedBox(height: 12),
            _buildTextField(
              controller: _pwdIssuingOfficeController,
              label: 'Issuing Office of PWD ID',
              icon: Icons.apartment_outlined,
              validator: (v) => (v == null || v.isEmpty)
                  ? 'Please enter the issuing office'
                  : null,
            ),
            const SizedBox(height: 12),
            _buildUploadTile(
              title: 'Upload Valid PWD ID',
              fileName: _pwdIdFileName,
              onTap: () => _pickFile(
                onFileNameChanged: (name) => setState(() {
                  _pwdIdFileName = name;
                }),
                onFileBytesChanged: (bytes) => setState(() {
                  _pwdIdFileBytes = bytes;
                }),
              ),
            ),
          ],
        );
      case EligibilityType.senior:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTextField(
              controller: _seniorIdNumberController,
              label: 'Senior Citizen ID Number',
              icon: Icons.badge_outlined,
              validator: (v) => (v == null || v.isEmpty)
                  ? 'Please enter your Senior Citizen ID number'
                  : null,
            ),
            const SizedBox(height: 12),
            _buildTextField(
              controller: _seniorIssuingMunicipalityController,
              label: 'Issuing Municipality/City',
              icon: Icons.location_city_outlined,
              validator: (v) => (v == null || v.isEmpty)
                  ? 'Please enter the issuing municipality/city'
                  : null,
            ),
            const SizedBox(height: 12),
            _buildUploadTile(
              title: 'Upload Senior Citizen ID',
              fileName: _seniorIdFileName,
              onTap: () => _pickFile(
                onFileNameChanged: (name) => setState(() {
                  _seniorIdFileName = name;
                }),
                onFileBytesChanged: (bytes) => setState(() {
                  _seniorIdFileBytes = bytes;
                }),
              ),
            ),
          ],
        );
      case EligibilityType.student:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTextField(
              controller: _schoolNameController,
              label: 'School Name',
              icon: Icons.school_outlined,
              validator: (v) => (v == null || v.isEmpty)
                  ? 'Please enter your school name'
                  : null,
            ),
            const SizedBox(height: 12),
            _buildTextField(
              controller: _schoolAddressController,
              label: 'School Address',
              icon: Icons.place_outlined,
              validator: (v) => (v == null || v.isEmpty)
                  ? 'Please enter your school address'
                  : null,
            ),
            const SizedBox(height: 12),
            _buildTextField(
              controller: _schoolIdNumberController,
              label: 'School ID Number',
              icon: Icons.confirmation_number_outlined,
              validator: (v) => (v == null || v.isEmpty)
                  ? 'Please enter your school ID number'
                  : null,
            ),
            const SizedBox(height: 12),
            _buildUploadTile(
              title: 'Upload Validated Student ID (Required)',
              fileName: _validatedStudentIdFileName,
              onTap: () => _pickFile(
                onFileNameChanged: (name) => setState(() {
                  _validatedStudentIdFileName = name;
                }),
                onFileBytesChanged: (bytes) => setState(() {
                  _validatedStudentIdFileBytes = bytes;
                }),
              ),
            ),
            const SizedBox(height: 12),
            _buildUploadTile(
              title: 'Upload Matriculation Form (Optional for JHS/SHS)',
              fileName: _matriculationFormFileName,
              onTap: () => _pickFile(
                onFileNameChanged: (name) => setState(() {
                  _matriculationFormFileName = name;
                }),
                onFileBytesChanged: (bytes) => setState(() {
                  _matriculationFormFileBytes = bytes;
                }),
              ),
            ),
          ],
        );
    }
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool obscureText = false,
    Widget? suffix,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        suffixIcon: suffix,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.deepBlue, width: 2),
        ),
      ),
      validator: validator,
    );
  }

  Widget _buildUploadTile({
    required String title,
    required String? fileName,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: const Icon(Icons.upload_file, color: AppColors.deepBlue),
      title: Text(title),
      subtitle: Text(fileName ?? 'No file selected'),
      trailing: TextButton(
        onPressed: onTap,
        child: const Text('Choose File'),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }
}
