import 'package:flutter/material.dart';
import 'package:go_fare/core/features/wallet/domain/data/repositories/transaction_repository_dock.dart';
import 'package:go_fare/core/features/wallet/domain/entities/transaction.dart';
import 'package:go_fare/core/features/wallet/domain/usecases/get_transactions.dart';
import 'package:go_fare/core/features/auth/data/services/supabase_auth_service.dart';
import 'package:go_fare/core/features/auth/data/repositories/supabase_user_repository.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';
import 'package:go_fare/core/theme/app_theme.dart';

class SpendingHistoryPage extends StatefulWidget {
  const SpendingHistoryPage({super.key});

  @override
  State<SpendingHistoryPage> createState() => _SpendingHistoryPageState();
}

class _SpendingHistoryPageState extends State<SpendingHistoryPage> {
  final _transactionRepo = TransactionRepositoryDock();
  late final GetTransactions _getTransactions =
      GetTransactions(_transactionRepo);

  List<Transaction> _transactions = [];
  bool _isLoading = true;
  String? _currentUserId;

  @override
  void initState() {
    super.initState();
    _getCurrentUserId();
  }

  Future<void> _getCurrentUserId() async {
    try {
      final authService = SupabaseAuthService(
        SupabaseUserRepository(),
        SupabaseClientService.client,
      );
      final user = await authService.getCurrentUser();
      if (user != null) {
        setState(() {
          _currentUserId = user.id;
        });
        _loadTransactions();
      }
    } catch (e) {
      print('Error getting current user: $e');
    }
  }

  Future<void> _loadTransactions() async {
    if (_currentUserId == null) return;

    print(
        'SpendingHistoryPage: Loading transactions for user $_currentUserId...');
    setState(() => _isLoading = true);

    try {
      // Load last 100 transactions from the last 90 days for better performance
      final transactions = await _getTransactions(
        userId: _currentUserId,
        limit: 100,
        startDate: DateTime.now().subtract(const Duration(days: 90)),
      );

      print('SpendingHistoryPage: Loaded ${transactions.length} transactions');
      if (mounted) {
        setState(() {
          _transactions = transactions;
          _isLoading = false;
        });
      }
      print(
          'SpendingHistoryPage: Transactions set in state: ${_transactions.length}');
    } catch (e) {
      print('SpendingHistoryPage: Error loading transactions: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load transactions: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Spending History'),
        actions: [
          IconButton(
            onPressed: _loadTransactions,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text(
                    'Loading transactions...',
                    style: TextStyle(
                      color: AppColors.coolGray,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            )
          : _transactions.isEmpty
              ? const Center(
                  child: Text(
                    'No transactions found',
                    style: TextStyle(fontSize: 16, color: AppColors.coolGray),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadTransactions,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _transactions.length,
                    itemBuilder: (context, index) {
                      final transaction = _transactions[index];
                      return _TransactionCard(transaction: transaction);
                    },
                  ),
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: _loadTransactions,
        backgroundColor: AppColors.deepBlue,
        child: const Icon(Icons.refresh, color: Colors.white),
      ),
    );
  }
}

class _TransactionCard extends StatelessWidget {
  final Transaction transaction;

  const _TransactionCard({required this.transaction});

  @override
  Widget build(BuildContext context) {
    final isReload = transaction.type == TransactionType.reload;
    final isTapIn = transaction.description?.contains('Tap In') == true;
    final isTapOut = transaction.description?.contains('Tap Out') == true;

    final amountColor = isReload ? AppColors.freshGreen : AppColors.errorRed;
    IconData icon;
    String typeLabel;

    if (isReload) {
      icon = Icons.add_circle;
      typeLabel = 'Reload';
    } else if (isTapIn) {
      icon = Icons.login;
      typeLabel = 'Tap In';
    } else if (isTapOut) {
      icon = Icons.logout;
      typeLabel = 'Tap Out';
    } else {
      icon = Icons.remove_circle;
      typeLabel = 'Fare Payment';
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: amountColor.withOpacity(0.1),
          child: Icon(icon, color: amountColor),
        ),
        title: Text(
          transaction.description ??
              (isReload ? 'Card Reload via PayMongo' : 'Fare Payment'),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _formatDate(transaction.timestamp),
              style: const TextStyle(color: AppColors.coolGray),
            ),
            if (transaction.vehicleId != null)
              Text(
                'Vehicle: ${transaction.vehicleId}',
                style: const TextStyle(
                  color: AppColors.coolGray,
                  fontSize: 12,
                ),
              ),
            if (transaction.cardId != null)
              Text(
                'Card: ${transaction.cardId}',
                style: const TextStyle(
                  color: AppColors.coolGray,
                  fontSize: 12,
                ),
              ),
            if (transaction.geofenceName != null)
              Text(
                '📍 ${transaction.geofenceName}',
                style: const TextStyle(
                  color: AppColors.deepBlue,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
          ],
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${isReload ? '+' : '-'}₱${transaction.amount.abs().toStringAsFixed(2)}',
              style: TextStyle(
                color: amountColor,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            Text(
              typeLabel,
              style: TextStyle(
                color: amountColor,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final difference = now.difference(date);

    if (difference.inDays > 0) {
      return '${difference.inDays} day${difference.inDays > 1 ? 's' : ''} ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours} hour${difference.inHours > 1 ? 's' : ''} ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes} minute${difference.inMinutes > 1 ? 's' : ''} ago';
    } else {
      return 'Just now';
    }
  }
}
