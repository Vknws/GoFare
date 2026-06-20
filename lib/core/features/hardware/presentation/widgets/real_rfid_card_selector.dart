import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_fare/core/theme/app_theme.dart';

/// A dialog to select real RFID card numbers for testing
class RealRFIDCardSelector extends StatefulWidget {
  const RealRFIDCardSelector({super.key});

  @override
  State<RealRFIDCardSelector> createState() => _RealRFIDCardSelectorState();
}

class _RealRFIDCardSelectorState extends State<RealRFIDCardSelector> {
  final List<String> _realRFIDCards = [
    '17F29A66', // Your real RFID card 1
    'B9D98589', // Your real RFID card 2
    'C3FC7BE4', // Your real RFID card 3
  ];

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.contactless, color: AppColors.deepBlue),
          const SizedBox(width: 8),
          const Text('Real RFID Cards'),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Select one of your physical RFID cards for testing:',
              style: TextStyle(fontSize: 14, color: AppColors.coolGray),
            ),
            const SizedBox(height: 16),
            ..._realRFIDCards.map((card) => _buildCardItem(card)),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.freshGreen.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.freshGreen.withOpacity(0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    color: AppColors.freshGreen.withOpacity(0.8),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'These are your actual physical RFID cards. Use them to test the linking functionality.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.coolGray,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _buildCardItem(String cardId) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.deepBlue.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(
            Icons.contactless,
            color: AppColors.deepBlue,
            size: 20,
          ),
        ),
        title: Text(
          cardId,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: const Text('Physical RFID Card'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: cardId));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('RFID ID $cardId copied to clipboard!'),
                    backgroundColor: AppColors.freshGreen,
                  ),
                );
              },
              icon: const Icon(Icons.copy, size: 16),
              tooltip: 'Copy RFID ID',
            ),
            IconButton(
              onPressed: () => Navigator.of(context).pop(cardId),
              icon: const Icon(Icons.check, size: 16),
              tooltip: 'Use this RFID card',
            ),
          ],
        ),
      ),
    );
  }
}
