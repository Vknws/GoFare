import 'package:flutter/material.dart';

/// Application color palette
///
/// This class defines all the colors used throughout the Go Fare app.
/// Colors are organized by their purpose and usage context.
class AppColors {
  // Primary brand colors
  static const deepBlue =
      Color(0xFF1E3A8A); // Main brand color for headers, buttons
  static const freshGreen =
      Color(0xFF10B981); // Success states, positive actions

  // Background colors
  static const softWhite = Color(0xFFF9FAFB); // Main background color

  // Text colors
  static const darkGray = Color(0xFF374151); // Primary text color
  static const coolGray = Color(0xFF6B7280); // Secondary text color

  // Accent colors
  static const warmYellow = Color(0xFFFACC15); // Warning states, highlights
  static const errorRed =
      Color(0xFFDC2626); // Error states, destructive actions

  // Additional colors for maps and status
  static const successGreen = Color(0xFF10B981); // Success states
  static const warningOrange = Color(0xFFF59E0B); // Warning states
}

/// Application theme configuration
///
/// This class provides the light theme for the Go Fare app.
/// It customizes the default Material Design theme with our brand colors
/// and consistent styling across all components.
class AppTheme {
  /// Returns the light theme configuration for the app
  ///
  /// This theme applies our custom colors and styling to create
  /// a consistent visual experience throughout the application.
  static ThemeData get light {
    // Start with the default light theme as a base
    final baseTheme = ThemeData.light();

    return baseTheme.copyWith(
      // Customize the color scheme with our brand colors
      colorScheme: baseTheme.colorScheme.copyWith(
        primary: AppColors.deepBlue, // Primary brand color
        secondary: AppColors.freshGreen, // Secondary accent color
      ),

      // Set the main background color
      scaffoldBackgroundColor: AppColors.softWhite,

      // Customize the app bar appearance
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.deepBlue, // Deep blue background
        foregroundColor: Colors.white, // White text and icons
        elevation: 2, // Subtle shadow
      ),

      // Customize text colors throughout the app
      textTheme: baseTheme.textTheme.apply(
        bodyColor: AppColors.darkGray, // Primary text color
        displayColor: AppColors.darkGray, // Display text color
      ),

      // Customize elevated button styling
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.freshGreen, // Green background
          foregroundColor: Colors.white, // White text
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16), // Rounded corners
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: 20, // Horizontal padding
            vertical: 14, // Vertical padding
          ),
        ),
      ),
    );
  }
}
