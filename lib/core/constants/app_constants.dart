/// Application constants
///
/// This file contains all the constant values used throughout the Go Fare app.
/// This helps maintain consistency and makes the code more maintainable.
library;

class AppConstants {
  // Authentication constants
  static const int loginSimulationDelaySeconds = 2;
  static const int minimumPasswordLength = 6;

  // UI constants
  static const double defaultPadding = 16.0;
  static const double cardElevation = 4.0;
  static const double borderRadius = 12.0;
  static const double largeBorderRadius = 16.0;
  static const double buttonHeight = 50.0;

  // Reload amount options
  static const List<double> reloadAmounts = [20.0, 50.0, 100.0, 200.0, 500.0];

  // Mock data constants
  static const String defaultCardId = 'card-001';
  static const String defaultVehicleId = 'vehicle-003';
  static const double initialBalance = 0.0;

  // Text constants
  static const String appName = 'Go Fare';
  static const String appTagline = 'Your smart transportation companion';
  static const String welcomeBackText = 'Welcome Back';
  static const String signInText = 'Sign in to your account';
  static const String signInButtonText = 'Sign In';
  static const String forgotPasswordText = 'Forgot Password?';
  static const String noAccountText = "Don't have an account? ";
  static const String signUpText = 'Sign Up';

  // Validation messages
  static const String emailRequiredMessage = 'Please enter your email';
  static const String emailInvalidMessage = 'Please enter a valid email';
  static const String passwordRequiredMessage = 'Please enter your password';
  static const String passwordTooShortMessage =
      'Password must be at least 6 characters';

  // Success/Error messages
  static const String loginSuccessMessage = 'Login successful!';
  static const String reloadSuccessMessage =
      'Reload successful: P {amount} added';
  static const String logoutConfirmationMessage =
      'Are you sure you want to logout?';
  static const String comingSoonMessage = 'Feature coming soon!';

  // Feature placeholders
  static const String forgotPasswordPlaceholder =
      'Forgot password feature coming soon!';
  static const String signUpPlaceholder = 'Sign up feature coming soon!';
}
