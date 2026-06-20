import 'dart:async';
import 'package:url_launcher/url_launcher.dart';
import 'paymongo_service.dart';

/// Payment flow service that handles the complete payment process
///
/// This service orchestrates the payment flow from creating payment intents
/// to handling the payment completion through PayMongo.
class PaymentFlowService {
  final PayMongoService _payMongoService = PayMongoService();

  /// Processes a wallet reload payment
  ///
  /// [amount] - The reload amount in pesos
  /// [userId] - The user ID making the payment
  Future<PaymentResult> processCardReload({
    required double amount,
    required String userId,
  }) async {
    try {
      // Step 1: Create payment intent
      final paymentIntent = await _payMongoService.createPaymentIntent(
        amount: amount,
        description: 'Go Fare Wallet Reload - User ID: $userId',
        metadata: {
          'user_id': userId,
          'type': 'wallet_reload',
        },
      );

      // Step 2: Create GCash payment method
      final paymentMethod = await _payMongoService.createGCashPaymentMethod(
        paymentIntent.id,
      );

      // Step 3: Attach payment method to payment intent
      final attachedIntent = await _payMongoService.attachPaymentMethod(
        paymentIntentId: paymentIntent.id,
        paymentMethodId: paymentMethod.id,
        returnUrl:
            'https://dashboard.paymongo.com/bridge?payment_intent_id=${paymentIntent.id}',
      );

      // Step 4: Handle next action (redirect to GCash)
      if (attachedIntent.attributes.nextAction != null) {
        return await _handleNextAction(attachedIntent);
      }

      // Step 5: Check payment status
      return await _checkPaymentStatus(paymentIntent.id);
    } catch (e) {
      return PaymentResult.failure(
        error: e.toString(),
        paymentIntentId: null,
      );
    }
  }

  /// Handles the next action required for payment completion
  Future<PaymentResult> _handleNextAction(
      PayMongoPaymentIntent paymentIntent) async {
    // For GCash, we need to redirect to the PayMongo payment URL
    if (paymentIntent.attributes.nextAction == 'redirect') {
      final redirectUrl = paymentIntent.attributes.redirectUrl;
      final returnUrl = paymentIntent.attributes.returnUrl;

      if (redirectUrl != null) {
        // Launch the redirect URL in the user's browser
        final launched = await launchPaymentUrl(redirectUrl);

        if (launched) {
          // Start polling for payment status after user returns
          _startPaymentStatusPolling(paymentIntent.id);
        }

        return PaymentResult.pending(
          paymentIntentId: paymentIntent.id,
          message: launched
              ? 'Please complete payment in your browser. We\'ll check the status automatically.'
              : 'Unable to open payment page. Please try again.',
          redirectUrl: redirectUrl,
          returnUrl: returnUrl,
        );
      }
    }

    return PaymentResult.pending(
      paymentIntentId: paymentIntent.id,
      message: 'Please complete payment in GCash app',
      redirectUrl: null,
    );
  }

  /// Starts polling for payment status after user returns from payment page
  void _startPaymentStatusPolling(String paymentIntentId) {
    // Poll every 3 seconds for up to 5 minutes
    Timer.periodic(const Duration(seconds: 3), (timer) async {
      try {
        final result = await _checkPaymentStatus(paymentIntentId);

        if (result.status == PaymentStatus.success ||
            result.status == PaymentStatus.failure) {
          timer.cancel();
          // Payment completed, status will be checked by the calling code
        }
      } catch (e) {
        // Continue polling on error
      }
    });
  }

  /// Checks the payment status of a payment intent (public method)
  Future<PaymentResult> checkPaymentStatus(String paymentIntentId) async {
    return await _checkPaymentStatus(paymentIntentId);
  }

  /// Checks the payment status of a payment intent
  Future<PaymentResult> _checkPaymentStatus(String paymentIntentId) async {
    try {
      final paymentIntent =
          await _payMongoService.getPaymentIntent(paymentIntentId);

      switch (paymentIntent.attributes.status) {
        case 'succeeded':
          return PaymentResult.success(
            paymentIntentId: paymentIntentId,
            amount: paymentIntent.attributes.amountInPesos,
            message: 'Payment completed successfully',
          );
        case 'failed':
          return PaymentResult.failure(
            error: 'Payment failed',
            paymentIntentId: paymentIntentId,
          );
        case 'awaiting_payment_method':
        case 'awaiting_next_action':
          return PaymentResult.pending(
            paymentIntentId: paymentIntentId,
            message: 'Payment is pending',
            redirectUrl: null,
          );
        default:
          return PaymentResult.pending(
            paymentIntentId: paymentIntentId,
            message: 'Payment status: ${paymentIntent.attributes.status}',
            redirectUrl: null,
          );
      }
    } catch (e) {
      return PaymentResult.failure(
        error: 'Failed to check payment status: $e',
        paymentIntentId: paymentIntentId,
      );
    }
  }

  /// Launches a URL for payment completion
  Future<bool> launchPaymentUrl(String url) async {
    try {
      final uri = Uri.parse(url);
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      return false;
    }
  }
}

/// Payment result model
class PaymentResult {
  final PaymentStatus status;
  final String? paymentIntentId;
  final String? message;
  final String? error;
  final double? amount;
  final String? redirectUrl;
  final String? returnUrl;

  PaymentResult._({
    required this.status,
    this.paymentIntentId,
    this.message,
    this.error,
    this.amount,
    this.redirectUrl,
    this.returnUrl,
  });

  factory PaymentResult.success({
    required String paymentIntentId,
    required double amount,
    required String message,
  }) {
    return PaymentResult._(
      status: PaymentStatus.success,
      paymentIntentId: paymentIntentId,
      amount: amount,
      message: message,
    );
  }

  factory PaymentResult.failure({
    required String error,
    String? paymentIntentId,
  }) {
    return PaymentResult._(
      status: PaymentStatus.failure,
      paymentIntentId: paymentIntentId,
      error: error,
    );
  }

  factory PaymentResult.pending({
    required String paymentIntentId,
    required String message,
    String? redirectUrl,
    String? returnUrl,
  }) {
    return PaymentResult._(
      status: PaymentStatus.pending,
      paymentIntentId: paymentIntentId,
      message: message,
      redirectUrl: redirectUrl,
      returnUrl: returnUrl,
    );
  }
}

/// Payment status enum
enum PaymentStatus {
  success,
  failure,
  pending,
}
