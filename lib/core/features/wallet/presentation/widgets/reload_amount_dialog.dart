import 'package:flutter/material.dart';
import 'package:go_fare/core/theme/app_theme.dart';
import 'package:go_fare/core/constants/app_constants.dart';
import 'package:go_fare/core/features/payment/presentation/widgets/payment_dialog.dart';
import 'package:go_fare/core/features/payment/data/services/payment_flow_service.dart';

/// Dialog for selecting reload amount
///
/// This dialog presents predefined amount options for card reloading.
/// Users can choose from common reload amounts and proceed to payment via PayMongo.
class ReloadAmountDialog extends StatelessWidget {
  final Function(double) onAmountSelected;
  final String userId;
  final VoidCallback? onPaymentSuccess;

  const ReloadAmountDialog({
    super.key,
    required this.onAmountSelected,
    required this.userId,
    this.onPaymentSuccess,
  });

  /// Shows the reload amount selection dialog
  ///
  /// Returns the selected amount or null if cancelled
  static Future<double?> show(
    BuildContext context, {
    required String userId,
    VoidCallback? onPaymentSuccess,
  }) {
    return showDialog<double>(
      context: context,
      builder: (context) => ReloadAmountDialog(
        userId: userId,
        onAmountSelected: (amount) => Navigator.of(context).pop(amount),
        onPaymentSuccess: onPaymentSuccess,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Use predefined reload amounts from constants
    final amounts = AppConstants.reloadAmounts;

    return AlertDialog(
      title: const Text(
        'Select Reload Amount',
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: AppColors.deepBlue,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Choose how much you want to add to your card:',
            style: TextStyle(color: AppColors.coolGray),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: amounts
                .map((amount) => _AmountButton(
                      amount: amount,
                      onTap: () => _handleAmountSelection(context, amount),
                    ))
                .toList(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            'Cancel',
            style: TextStyle(color: AppColors.coolGray),
          ),
        ),
      ],
    );
  }

  /// Handles amount selection and initiates payment flow
  void _handleAmountSelection(BuildContext context, double amount) async {
    // Close the amount selection dialog
    Navigator.of(context).pop(amount);

    // Show payment dialog
    final result = await PaymentDialog.show(
      context,
      amount: amount,
      userId: userId,
      onPaymentSuccess: () {
        print('ReloadAmountDialog: Payment success callback triggered');
        // Call the original callback with the amount
        onAmountSelected(amount);
        // Call the payment success callback if provided
        print('ReloadAmountDialog: Calling onPaymentSuccess callback');
        onPaymentSuccess?.call();
        print('ReloadAmountDialog: onPaymentSuccess callback completed');
      },
    );

    // Handle payment result if needed
    if (result != null && result.status == PaymentStatus.success) {
      // Payment was successful, the onPaymentSuccess callback was already called
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text('Card reloaded successfully: ₱${amount.toStringAsFixed(2)}'),
          backgroundColor: AppColors.freshGreen,
        ),
      );
    } else if (result != null && result.status == PaymentStatus.failure) {
      // Payment failed
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Payment failed: ${result.error ?? 'Unknown error'}'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }
}

/// Individual amount selection button
///
/// Displays a reload amount option with visual feedback.
/// Shows the amount in pesos and a plus icon to indicate addition.
class _AmountButton extends StatelessWidget {
  final double amount;
  final VoidCallback onTap;

  const _AmountButton({
    required this.amount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 80,
        height: 60,
        decoration: BoxDecoration(
          color: AppColors.freshGreen.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppColors.freshGreen.withOpacity(0.3),
            width: 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '₱${amount.toStringAsFixed(0)}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.freshGreen,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 2),
            Icon(
              Icons.add_circle_outline,
              color: AppColors.freshGreen,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }
}
