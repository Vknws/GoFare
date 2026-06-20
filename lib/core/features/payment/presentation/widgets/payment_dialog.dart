import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_fare/core/theme/app_theme.dart';
import 'package:go_fare/core/features/payment/data/services/payment_flow_service.dart';
import 'package:go_fare/core/features/wallet/domain/data/repositories/wallet_repository_dock.dart';

/// Payment dialog for handling card reload payments
///
/// This dialog integrates with PayMongo to process payments through GCash
/// and other payment methods.
class PaymentDialog extends StatefulWidget {
  final double amount;
  final String userId;
  final VoidCallback? onPaymentSuccess;

  const PaymentDialog({
    super.key,
    required this.amount,
    required this.userId,
    this.onPaymentSuccess,
  });

  /// Shows the payment dialog
  static Future<PaymentResult?> show(
    BuildContext context, {
    required double amount,
    required String userId,
    VoidCallback? onPaymentSuccess,
  }) {
    return showDialog<PaymentResult>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PaymentDialog(
        amount: amount,
        userId: userId,
        onPaymentSuccess: onPaymentSuccess,
      ),
    );
  }

  @override
  State<PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<PaymentDialog> {
  final PaymentFlowService _paymentService = PaymentFlowService();
  final WalletRepositoryDock _walletRepo = WalletRepositoryDock();
  PaymentStatus _paymentStatus = PaymentStatus.pending;
  String _statusMessage = 'Initializing payment...';
  String? _errorMessage;
  String? _redirectUrl;
  String? _returnUrl;
  String? _paymentIntentId;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _processPayment();
  }

  Future<void> _processPayment() async {
    setState(() {
      _isProcessing = true;
      _statusMessage = 'Creating payment intent...';
    });

    try {
      final result = await _paymentService.processCardReload(
        amount: widget.amount,
        userId: widget.userId,
      );

      setState(() {
        _paymentStatus = result.status;
        _statusMessage = result.message ?? '';
        _errorMessage = result.error;
        _redirectUrl = result.redirectUrl;
        _returnUrl = result.returnUrl;
        _paymentIntentId = result.paymentIntentId;
        _isProcessing = false;
      });

      if (result.status == PaymentStatus.success) {
        print('PaymentDialog: Payment successful, reloading wallet');
        // Reload the wallet with the payment amount
        await _reloadWallet();
        print('PaymentDialog: Calling onPaymentSuccess callback');
        widget.onPaymentSuccess?.call();
        print('PaymentDialog: onPaymentSuccess callback completed');
        // Auto-close dialog after 2 seconds on success
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) {
            Navigator.of(context).pop(result);
          }
        });
      }
    } catch (e) {
      setState(() {
        _paymentStatus = PaymentStatus.failure;
        _errorMessage = e.toString();
        _isProcessing = false;
      });
    }
  }

  Future<void> _openPaymentUrl() async {
    if (_redirectUrl != null) {
      final paymentService = PaymentFlowService();
      final launched = await paymentService.launchPaymentUrl(_redirectUrl!);

      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to open payment page. Please try again.'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      } else if (launched) {
        // Start checking payment status periodically
        _startStatusChecking();
      }
    }
  }

  void _startStatusChecking() {
    // Check payment status every 3 seconds
    Timer.periodic(const Duration(seconds: 3), (timer) async {
      if (_paymentStatus == PaymentStatus.success ||
          _paymentStatus == PaymentStatus.failure) {
        timer.cancel();
        return;
      }

      try {
        // Only check status, don't create new payment flow
        final result = await _paymentService.checkPaymentStatus(
          _paymentIntentId!,
        );

        if (mounted) {
          setState(() {
            _paymentStatus = result.status;
            _statusMessage = result.message ?? '';
            _errorMessage = result.error;
          });

          if (result.status == PaymentStatus.success) {
            timer.cancel();
            print(
              'PaymentDialog: Status check - Payment successful, reloading wallet',
            );
            // Reload the wallet with the payment amount
            await _reloadWallet();
            print(
              'PaymentDialog: Status check - Calling onPaymentSuccess callback',
            );
            widget.onPaymentSuccess?.call();
            print(
              'PaymentDialog: Status check - onPaymentSuccess callback completed',
            );
            Future.delayed(const Duration(seconds: 2), () {
              if (mounted) Navigator.of(context).pop(result);
            });
          } else if (result.status == PaymentStatus.failure) {
            timer.cancel();
          }
        }
      } catch (e) {
        // Continue checking on error
      }
    });
  }

  /// Reloads the wallet with the payment amount
  Future<void> _reloadWallet() async {
    try {
      print(
        'PaymentDialog: Starting wallet reload for amount: ${widget.amount}',
      );
      await _walletRepo.reload(userId: widget.userId, amount: widget.amount);
      final updatedBalance =
          await _walletRepo.getBalance(userId: widget.userId);
      print(
        'PaymentDialog: Wallet reload completed. Current balance: ${updatedBalance.amount}',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Payment Successful!',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                Text(
                  '₱${widget.amount.toStringAsFixed(2)} added to your wallet',
                ),
                const Text('Transaction recorded in spending history'),
              ],
            ),
            backgroundColor: AppColors.freshGreen,
            duration: const Duration(seconds: 4),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Payment successful but failed to reload wallet: ${e.toString()}',
            ),
            backgroundColor: AppColors.warmYellow,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.deepBlue.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Icon(
                    Icons.payment,
                    color: AppColors.deepBlue,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Card Reload Payment',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.deepBlue,
                        ),
                      ),
                      Text(
                        'Amount: ₱${widget.amount.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.coolGray,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Payment Status
            _buildPaymentStatus(),
            const SizedBox(height: 24),

            // Action Buttons
            _buildActionButtons(),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentStatus() {
    Color statusColor;
    IconData statusIcon;

    switch (_paymentStatus) {
      case PaymentStatus.success:
        statusColor = AppColors.freshGreen;
        statusIcon = Icons.check_circle;
        break;
      case PaymentStatus.failure:
        statusColor = AppColors.errorRed;
        statusIcon = Icons.error;
        break;
      case PaymentStatus.pending:
        statusColor = AppColors.warmYellow;
        statusIcon = Icons.hourglass_empty;
        break;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: statusColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: statusColor.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Icon(statusIcon, color: statusColor, size: 32),
          const SizedBox(height: 12),
          Text(
            _getStatusTitle(),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: statusColor,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _statusMessage,
            style: const TextStyle(fontSize: 14, color: AppColors.coolGray),
            textAlign: TextAlign.center,
          ),
          if (_returnUrl != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.deepBlue.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.deepBlue.withOpacity(0.3)),
              ),
              child: Column(
                children: [
                  const Text(
                    'After payment completion, you will be redirected to:',
                    style: TextStyle(fontSize: 12, color: AppColors.coolGray),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _returnUrl!,
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppColors.deepBlue,
                      fontWeight: FontWeight.w500,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ],
          if (_errorMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              _errorMessage!,
              style: const TextStyle(fontSize: 12, color: AppColors.errorRed),
              textAlign: TextAlign.center,
            ),
          ],
          if (_isProcessing) ...[
            const SizedBox(height: 16),
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.deepBlue),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _getStatusTitle() {
    switch (_paymentStatus) {
      case PaymentStatus.success:
        return 'Payment Successful!';
      case PaymentStatus.failure:
        return 'Payment Failed';
      case PaymentStatus.pending:
        return 'Processing Payment...';
    }
  }

  Widget _buildActionButtons() {
    return Row(
      children: [
        if (_paymentStatus == PaymentStatus.failure) ...[
          Expanded(
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                'Cancel',
                style: TextStyle(color: AppColors.coolGray),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              onPressed: _processPayment,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.deepBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text('Retry'),
            ),
          ),
        ] else if (_paymentStatus == PaymentStatus.success) ...[
          Expanded(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.freshGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text('Done'),
            ),
          ),
        ] else if (_paymentStatus == PaymentStatus.pending &&
            _redirectUrl != null) ...[
          Expanded(
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                'Cancel',
                style: TextStyle(color: AppColors.coolGray),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              onPressed: _openPaymentUrl,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.warmYellow,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text('Open Payment'),
            ),
          ),
        ] else ...[
          Expanded(
            child: TextButton(
              onPressed:
                  _isProcessing ? null : () => Navigator.of(context).pop(),
              child: const Text(
                'Cancel',
                style: TextStyle(color: AppColors.coolGray),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
