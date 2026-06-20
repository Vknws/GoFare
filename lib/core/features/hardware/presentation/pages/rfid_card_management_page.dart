import 'package:flutter/material.dart';
import 'package:go_fare/core/features/hardware/domain/services/rfid_service.dart';
import 'package:go_fare/core/features/hardware/data/services/supabase_rfid_service.dart';
import 'package:go_fare/core/features/hardware/data/repositories/supabase_rfid_repository.dart';
import 'package:go_fare/core/features/hardware/presentation/widgets/rfid_card_linking_dialog.dart';
import 'package:go_fare/core/theme/app_theme.dart';

/// Page for managing RFID cards linked to user account
class RFIDCardManagementPage extends StatefulWidget {
  final String userId;

  const RFIDCardManagementPage({
    super.key,
    required this.userId,
  });

  @override
  State<RFIDCardManagementPage> createState() => _RFIDCardManagementPageState();
}

class _RFIDCardManagementPageState extends State<RFIDCardManagementPage> {
  late final RFIDService _rfidService;
  List<String> _linkedCards = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _rfidService = SupabaseRFIDService(SupabaseRFIDRepository());
    _loadLinkedCards();
  }

  Future<void> _loadLinkedCards() async {
    setState(() => _isLoading = true);
    try {
      final cards = await _rfidService.getUserCards(widget.userId);
      setState(() {
        _linkedCards = cards;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load RFID cards: ${e.toString()}'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _linkNewCard() async {
    final success = await RFIDCardLinkingDialog.show(context, widget.userId);
    if (success == true && mounted) {
      await _loadLinkedCards();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('RFID card linked successfully!'),
          backgroundColor: AppColors.freshGreen,
        ),
      );
    }
  }

  Future<void> _unlinkCard(String cardId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Unlink RFID Card'),
        content: Text('Are you sure you want to unlink card $cardId?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'Unlink',
              style: TextStyle(color: AppColors.errorRed),
            ),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      try {
        await _rfidService.unlinkCardFromUser(
          cardId: cardId,
          userId: widget.userId,
        );
        await _loadLinkedCards();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('RFID card unlinked successfully'),
              backgroundColor: AppColors.freshGreen,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to unlink card: ${e.toString()}'),
              backgroundColor: AppColors.errorRed,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('RFID Cards'),
        actions: [
          IconButton(
            onPressed: _linkNewCard,
            icon: const Icon(Icons.add),
            tooltip: 'Link New RFID Card',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _linkedCards.isEmpty
              ? _buildEmptyState()
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _linkedCards.length,
                  itemBuilder: (context, index) {
                    final cardId = _linkedCards[index];
                    return _buildCardItem(cardId);
                  },
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _linkNewCard,
        backgroundColor: AppColors.deepBlue,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.contactless),
        label: const Text('Link RFID Card'),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: AppColors.deepBlue.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.contactless,
                size: 80,
                color: AppColors.deepBlue,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'No RFID Cards Linked',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Link your RFID card to enable contactless payments',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.coolGray,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: _linkNewCard,
              icon: const Icon(Icons.contactless),
              label: const Text('Link Your First RFID Card'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.deepBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 16,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardItem(String cardId) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.deepBlue.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.contactless,
                color: AppColors.deepBlue,
                size: 28,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'RFID Card',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    cardId,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 14,
                      color: AppColors.coolGray,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.freshGreen.withOpacity(0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Active',
                style: TextStyle(
                  color: AppColors.freshGreen,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 12),
            PopupMenuButton(
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'unlink',
                  child: Row(
                    children: [
                      Icon(Icons.link_off, color: AppColors.errorRed, size: 16),
                      const SizedBox(width: 8),
                      const Text('Unlink'),
                    ],
                  ),
                ),
              ],
              onSelected: (value) {
                if (value == 'unlink') {
                  _unlinkCard(cardId);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
