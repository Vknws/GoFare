import 'package:flutter/material.dart';
import 'package:go_fare/core/features/auth/presentation/pages/login_page.dart';
import 'package:go_fare/core/features/auth/presentation/pages/admin_home_page.dart';
import 'package:go_fare/core/features/auth/presentation/pages/operator_home_page.dart';
import 'package:go_fare/core/features/home/presentation/pages/home_page.dart';
import 'package:go_fare/core/features/auth/data/services/supabase_auth_service.dart';
import 'package:go_fare/core/features/auth/data/repositories/supabase_user_repository.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';
import 'package:go_fare/core/features/hardware/data/services/rfid_service.dart';
import 'package:go_fare/core/theme/app_theme.dart';

/// Auth Checker Page
///
/// This page checks if the user has an existing valid session.
/// If a session exists, it automatically navigates to the appropriate dashboard.
/// If no session exists, it shows the login page.
class AuthCheckerPage extends StatefulWidget {
  const AuthCheckerPage({super.key});

  @override
  State<AuthCheckerPage> createState() => _AuthCheckerPageState();
}

class _AuthCheckerPageState extends State<AuthCheckerPage> {
  bool _isChecking = true;

  @override
  void initState() {
    super.initState();
    _checkAuthState();
  }

  /// Check authentication state and navigate accordingly
  Future<void> _checkAuthState() async {
    try {
      print('AuthCheckerPage: Checking for existing session...');
      
      final authService = SupabaseAuthService(
        SupabaseUserRepository(),
        SupabaseClientService.client,
      );

      // Check if user has a valid session
      final user = await authService.getCurrentUser();

      if (!mounted) return;

      if (user != null) {
        print('AuthCheckerPage: ✅ Valid session found for user: ${user.email}');
        print('AuthCheckerPage: User role: ${user.userRole}');

        // Start RFID polling globally for all users (so taps work regardless of current page)
        try {
          final rfidService = RFIDService();
          await rfidService.startRFIDPolling();
          print('AuthCheckerPage: ✅ Global RFID polling started after session restore');
        } catch (e) {
          print('AuthCheckerPage: ⚠️ Failed to start RFID polling: $e');
          // Don't block navigation if RFID polling fails
        }

        // Navigate to appropriate dashboard based on user role
        Widget destination;
        switch (user.userRole) {
          case 'Admin':
            destination = const AdminHomePage();
            print('AuthCheckerPage: Navigating to Admin Dashboard');
            break;
          case 'Transport Operator':
            destination = const OperatorHomePage();
            print('AuthCheckerPage: Navigating to Operator Dashboard');
            break;
          case 'Passenger':
          default:
            destination = const HomePage();
            print('AuthCheckerPage: Navigating to Passenger Dashboard');
            break;
        }

        // Navigate to destination
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => destination),
        );
      } else {
        print('AuthCheckerPage: ⚠️ No valid session found - showing login page');
        // No session found, show login page
        if (mounted) {
          setState(() => _isChecking = false);
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const LoginPage()),
          );
        }
      }
    } catch (e) {
      print('AuthCheckerPage: ❌ Error checking auth state: $e');
      // On error, show login page
      if (mounted) {
        setState(() => _isChecking = false);
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const LoginPage()),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.softWhite,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // App Logo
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
            const SizedBox(height: 32),
            if (_isChecking) ...[
              const CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.deepBlue),
              ),
              const SizedBox(height: 16),
              const Text(
                'Checking session...',
                style: TextStyle(
                  fontSize: 16,
                  color: AppColors.coolGray,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

