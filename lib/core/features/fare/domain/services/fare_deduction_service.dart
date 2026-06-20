import 'package:go_fare/core/features/hardware/domain/entities/card_tap_event.dart';

/// Result of fare deduction operation
class FareDeductionResult {
  final bool success;
  final String? error;
  final double? fareAmount;
  final String? message;

  const FareDeductionResult({
    required this.success,
    this.error,
    this.fareAmount,
    this.message,
  });

  factory FareDeductionResult.success({
    required double fareAmount,
    String? message,
  }) {
    return FareDeductionResult(
      success: true,
      fareAmount: fareAmount,
      message: message,
    );
  }

  factory FareDeductionResult.failure({
    required String error,
  }) {
    return FareDeductionResult(
      success: false,
      error: error,
    );
  }
}

/// Service for handling fare deduction based on tap events
///
/// This service processes tap in/tap out events and deducts
/// the appropriate fare from the passenger's wallet.
abstract class FareDeductionService {
  /// Process a tap event and deduct fare if necessary
  ///
  /// [tapEvent] - The card tap event (tap_in or tap_out)
  /// [userId] - The user ID associated with the card
  /// Returns the result of the fare deduction operation
  Future<FareDeductionResult> processTapEvent({
    required CardTapEvent tapEvent,
    required String userId,
  });
}
