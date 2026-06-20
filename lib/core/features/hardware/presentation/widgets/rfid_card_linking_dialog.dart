import 'package:flutter/material.dart';
import 'package:go_fare/core/features/hardware/domain/services/rfid_service.dart';
import 'package:go_fare/core/features/hardware/data/services/supabase_rfid_service.dart';
import 'package:go_fare/core/features/hardware/data/repositories/supabase_rfid_repository.dart';
import 'package:go_fare/core/features/hardware/presentation/widgets/real_rfid_card_selector.dart';
import 'package:go_fare/core/theme/app_theme.dart';

/// Dialog for linking RFID cards to user accounts
class RFIDCardLinkingDialog extends StatefulWidget {
  final String userId;

  const RFIDCardLinkingDialog({
    super.key,
    required this.userId,
  });

  /// Shows the RFID card linking dialog
  static Future<bool?> show(BuildContext context, String userId) async {
    return await showDialog<bool>(
      context: context,
      builder: (context) => RFIDCardLinkingDialog(userId: userId),
    );
  }

  @override
  State<RFIDCardLinkingDialog> createState() => _RFIDCardLinkingDialogState();
}

class _RFIDCardLinkingDialogState extends State<RFIDCardLinkingDialog> {
  late final RFIDService _rfidService;
  bool _isScanning = false;
  bool _isLinking = false;
  String? _scannedCardId;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _rfidService = SupabaseRFIDService(SupabaseRFIDRepository());
  }

  Future<void> _scanForCard() async {
    setState(() {
      _isScanning = true;
      _errorMessage = null;
    });

    try {
      final cardId = await _rfidService.readCardId();
      if (cardId != null) {
        setState(() {
          _scannedCardId = cardId;
          _isScanning = false;
        });
      } else {
        setState(() {
          _errorMessage = 'No RFID card detected. Please try again.';
          _isScanning = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to scan RFID card: ${e.toString()}';
        _isScanning = false;
      });
    }
  }

  Future<void> _linkCard() async {
    if (_scannedCardId == null) return;

    setState(() {
      _isLinking = true;
      _errorMessage = null;
    });

    try {
      final success =
          await _rfidService.linkCardToUser(_scannedCardId!, widget.userId);
      if (success) {
        if (mounted) {
          Navigator.of(context).pop(true);
        }
      } else {
        setState(() {
          _errorMessage = 'Failed to link RFID card';
          _isLinking = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLinking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.contactless, color: AppColors.deepBlue),
          const SizedBox(width: 8),
          const Text('Link RFID Card'),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Tap your RFID card on the reader to link it to your account.',
            style: TextStyle(
              color: AppColors.coolGray,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 20),
          if (_scannedCardId != null) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.freshGreen.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border:
                    Border.all(color: AppColors.freshGreen.withOpacity(0.3)),
              ),
              child: Column(
                children: [
                  Icon(Icons.check_circle,
                      color: AppColors.freshGreen, size: 32),
                  const SizedBox(height: 8),
                  const Text(
                    'RFID Card Detected',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.freshGreen,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Card ID: $_scannedCardId',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: AppColors.darkGray,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (_errorMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.errorRed.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.errorRed.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.error_outline,
                      color: AppColors.errorRed, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(
                        color: AppColors.errorRed,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isScanning ? null : _scanForCard,
              icon: _isScanning
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.contactless),
              label: Text(_isScanning ? 'Scanning...' : 'Scan RFID Card'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.deepBlue,
                foregroundColor: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () async {
                final selectedCard = await showDialog<String>(
                  context: context,
                  builder: (context) => const RealRFIDCardSelector(),
                );
                if (selectedCard != null) {
                  setState(() {
                    _scannedCardId = selectedCard;
                    _errorMessage = null;
                  });
                }
              },
              icon: const Icon(Icons.credit_card, size: 16),
              label: const Text('Select Real RFID Card'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.deepBlue,
                side: BorderSide(color: AppColors.deepBlue.withOpacity(0.5)),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        if (_scannedCardId != null)
          ElevatedButton(
            onPressed: _isLinking ? null : _linkCard,
            child: _isLinking
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Link Card'),
          ),
      ],
    );
  }
}
