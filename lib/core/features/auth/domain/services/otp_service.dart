import 'dart:math';

class OTPService {
  static const int _otpLength = 6;
  static const int _otpValidityMinutes = 5;

  /// Generates a random 6-digit OTP
  static String generateOTP() {
    final random = Random();
    final otp = 100000 + random.nextInt(900000);
    return otp.toString();
  }

  /// Validates if the OTP format is correct
  static bool isValidOTPFormat(String otp) {
    return RegExp(r'^\d{6}$').hasMatch(otp);
  }

  /// Simulates sending OTP via SMS
  /// In a real app, this would integrate with SMS service providers
  static Future<bool> sendOTP(String phoneNumber, String otp) async {
    // Simulate network delay
    await Future.delayed(const Duration(seconds: 1));

    // In a real app, you would:
    // 1. Validate phone number format
    // 2. Call SMS service API (Twilio, AWS SNS, etc.)
    // 3. Handle API responses and errors
    // 4. Log the OTP for debugging (remove in production)

    print('SMS sent to $phoneNumber: Your OTP is $otp');
    return true;
  }

  /// Simulates OTP verification
  /// In a real app, this would verify against stored OTP in database
  static Future<bool> verifyOTP(
      String phoneNumber, String enteredOTP, String generatedOTP) async {
    // Simulate network delay
    await Future.delayed(const Duration(milliseconds: 500));

    // In a real app, you would:
    // 1. Query database for the OTP associated with the phone number
    // 2. Check if OTP is still valid (not expired)
    // 3. Compare entered OTP with stored OTP
    // 4. Mark OTP as used to prevent reuse

    return enteredOTP == generatedOTP;
  }

  /// Gets OTP validity duration in minutes
  static int get otpValidityMinutes => _otpValidityMinutes;

  /// Gets OTP length
  static int get otpLength => _otpLength;
}

