import 'package:flutter/material.dart';
import 'package:go_fare/core/features/home/presentation/pages/home_page.dart';
import 'package:go_fare/core/features/auth/presentation/pages/registration_page.dart';
import 'package:go_fare/core/features/auth/presentation/pages/admin_home_page.dart';
import 'package:go_fare/core/features/auth/presentation/pages/operator_home_page.dart';
import 'package:go_fare/core/features/auth/presentation/pages/forgot_password_page.dart';
import 'package:go_fare/core/features/auth/data/services/supabase_auth_service.dart';
import 'package:go_fare/core/features/auth/domain/services/auth_service.dart';
import 'package:go_fare/core/features/auth/data/repositories/supabase_user_repository.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';
import 'package:go_fare/core/theme/app_theme.dart';
import 'package:go_fare/core/features/hardware/data/services/rfid_service.dart';

/// Login page for the Go Fare application
///
/// This page provides user authentication functionality with:
/// - Email and password input fields with validation
/// - Loading states during authentication
/// - Navigation to the home page upon successful login
/// - Placeholder links for forgot password and sign up
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

/// Private state class for the LoginPage
///
/// Manages the form state, input controllers, and authentication flow
class _LoginPageState extends State<LoginPage> {
  // Form validation key
  final _formKey = GlobalKey<FormState>();

  // Text input controllers
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  // UI state variables
  bool _isLoading = false; // Shows loading state during authentication
  bool _obscurePassword = true; // Controls password visibility

  // Auth service
  late final AuthService _authService;

  @override
  void initState() {
    super.initState();
    _authService = SupabaseAuthService(
      SupabaseUserRepository(),
      SupabaseClientService.client,
    );
  }

  @override
  void dispose() {
    // Clean up text controllers to prevent memory leaks
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Handles the login process
  ///
  /// Validates the form inputs and simulates authentication.
  /// On success, navigates to the home page.
  Future<void> _handleLogin() async {
    // Validate form inputs before proceeding
    if (!_formKey.currentState!.validate()) return;

    // Show loading state
    setState(() => _isLoading = true);

    try {
      // Authenticate with Supabase
      final user = await _authService.signInWithEmail(
        _emailController.text.trim(),
        _passwordController.text,
      );

      // Check if widget is still mounted before updating state
      if (!mounted) return;

      if (user != null) {
        // Start RFID polling globally for all users (so taps work regardless of current page)
        try {
          final rfidService = RFIDService();
          await rfidService.startRFIDPolling();
          print('LoginPage: ✅ Global RFID polling started after login');
        } catch (e) {
          print('LoginPage: ⚠️ Failed to start RFID polling: $e');
          // Don't block login if RFID polling fails
        }

        // Route based on actual user role from database (security: prevent role switching)
        final userRole = user.userRole;
        print('LoginPage: User logged in with role: $userRole');

        Widget destination;
        switch (userRole) {
          case 'Admin':
            destination = const AdminHomePage();
            print('LoginPage: Routing to Admin Dashboard');
            break;
          case 'Transport Operator':
            destination = const OperatorHomePage();
            print('LoginPage: Routing to Operator Dashboard');
            break;
          case 'Passenger':
          default:
            // Only allow Passengers to access Passenger dashboard
            if (userRole != 'Passenger') {
              // Security: If role is not recognized or is Operator/Admin, show error
              _showErrorDialog(
                  'Access denied. Your account role ($userRole) does not have access to this application. Please contact support.');
              return;
            }
            destination = const HomePage();
            print('LoginPage: Routing to Passenger Dashboard');
            print(
                'LoginPage: Balance will be automatically refreshed on HomePage');
            break;
        }

        // Navigate to destination - HomePage will automatically refresh balance in initState
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => destination),
        );
      } else {
        _showErrorDialog('Login failed. Please check your credentials.');
      }
    } catch (e) {
      if (!mounted) return;
      _showErrorDialog('Login failed: ${e.toString()}');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// Shows error dialog
  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Login Error'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.softWhite,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 60),

                // Logo and Title
                Column(
                  children: [
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: AppColors.deepBlue,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(
                        Icons.directions_bus,
                        color: Colors.white,
                        size: 50,
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Go Fare',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: AppColors.deepBlue,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Your smart transportation companion',
                      style: TextStyle(
                        fontSize: 16,
                        color: AppColors.coolGray,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 60),

                // Login Form
                Card(
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Welcome Back',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: AppColors.deepBlue,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Sign in to your account',
                          style: TextStyle(
                            color: AppColors.coolGray,
                          ),
                        ),
                        const SizedBox(height: 32),

                        // Email Field
                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          decoration: InputDecoration(
                            labelText: 'Email',
                            prefixIcon: const Icon(Icons.email_outlined),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: AppColors.deepBlue,
                                width: 2,
                              ),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Please enter your email';
                            }
                            if (!value.contains('@')) {
                              return 'Please enter a valid email';
                            }
                            return null;
                          },
                        ),

                        const SizedBox(height: 20),

                        // Password Field
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const Icon(Icons.lock_outlined),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                              onPressed: () {
                                setState(() {
                                  _obscurePassword = !_obscurePassword;
                                });
                              },
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: AppColors.deepBlue,
                                width: 2,
                              ),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Please enter your password';
                            }
                            if (value.length < 6) {
                              return 'Password must be at least 6 characters';
                            }
                            return null;
                          },
                        ),

                        const SizedBox(height: 32),

                        // Login Button
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _handleLogin,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.deepBlue,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: _isLoading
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
                                : const Text(
                                    'Sign In',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                        ),

                        const SizedBox(height: 20),

                        // Forgot Password
                        Center(
                          child: TextButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      const ForgotPasswordPage(),
                                ),
                              );
                            },
                            child: const Text(
                              'Forgot Password?',
                              style: TextStyle(
                                color: AppColors.deepBlue,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 40),

                // Sign Up Link
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      "Don't have an account? ",
                      style: TextStyle(color: AppColors.coolGray),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const RegistrationPage(),
                          ),
                        );
                      },
                      child: const Text(
                        'Sign Up',
                        style: TextStyle(
                          color: AppColors.deepBlue,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
