import 'package:flutter/material.dart';
import 'package:go_fare/core/features/wallet/domain/data/repositories/wallet_repository_dock.dart';
import 'package:go_fare/core/features/wallet/domain/usecases/get_balance.dart';
import 'package:go_fare/core/features/wallet/presentation/pages/spending_history_page.dart';
import 'package:go_fare/core/features/wallet/presentation/widgets/reload_amount_dialog.dart';
import 'package:go_fare/core/features/auth/presentation/pages/login_page.dart';
import 'package:go_fare/core/features/hardware/presentation/pages/rfid_card_management_page.dart';
import 'package:go_fare/core/features/auth/data/services/supabase_auth_service.dart';
import 'package:go_fare/core/features/auth/data/repositories/supabase_user_repository.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';
import 'package:go_fare/core/features/auth/presentation/pages/operator_home_page.dart';
import 'package:go_fare/core/features/auth/presentation/pages/admin_home_page.dart';
import 'package:go_fare/core/features/auth/presentation/pages/user_profile_page.dart';
import 'package:go_fare/core/features/maps/presentation/widgets/geolinker_webview.dart';
import 'package:go_fare/core/features/hardware/data/services/rfid_service.dart';
import 'package:go_fare/core/features/fare/data/services/fare_matrix_service_dock.dart';
import 'package:go_fare/core/theme/app_theme.dart';
import 'package:go_fare/core/constants/geolinker_config.dart';
import 'dart:async';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _walletRepo = WalletRepositoryDock();
  final _rfidService = RFIDService();
  final _fareMatrixService = FareMatrixServiceDock();

  late final GetBalance _getBalance = GetBalance(_walletRepo);

  double? _balance;
  String? _currentUserId;
  String? _currentUserName;
  ValueNotifier<double>? _balanceNotifier;
  StreamSubscription? _tapEventSubscription;

  // Fare Matrix values
  double? _baseFare;
  double? _ratePerKm;
  bool _isLoadingFareMatrix = false;

  @override
  void initState() {
    super.initState();
    _checkUserRoleAndRedirect();
    _initializeUserAndBalance();
    _loadFareMatrix();
    _startRFIDPolling();
    _listenToFareMatrixChanges();
  }

  /// Initialize user ID and load balance (ensures balance loads after userId is set)
  Future<void> _initializeUserAndBalance() async {
    await _getCurrentUserId();
    // Load balance after userId is set
    await _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Refresh balance when page becomes visible again
    if (_currentUserId != null) {
      _load();
    }
  }

  /// Listen to fare matrix changes and auto-update the UI
  void _listenToFareMatrixChanges() {
    _fareMatrixService.fareMatrixNotifier.addListener(_onFareMatrixChanged);
  }

  void _onFareMatrixChanged() {
    final fareMatrix = _fareMatrixService.fareMatrixNotifier.value;
    setState(() {
      _baseFare = fareMatrix['baseFare'];
      _ratePerKm = fareMatrix['ratePerKm'];
    });
    print(
        'HomePage: 🔄 Fare matrix auto-updated - Base: ₱$_baseFare, Rate/km: ₱$_ratePerKm');
  }

  /// Check user role and redirect if they don't have access to Passenger dashboard
  Future<void> _checkUserRoleAndRedirect() async {
    try {
      final authService = SupabaseAuthService(
        SupabaseUserRepository(),
        SupabaseClientService.client,
      );
      final user = await authService.getCurrentUser();

      if (user != null) {
        final userRole = user.userRole;
        print('HomePage: User role check - Current role: $userRole');

        // If user is not a Passenger, redirect to their appropriate dashboard
        if (userRole == 'Transport Operator') {
          print(
              'HomePage: Redirecting Transport Operator to Operator Dashboard');
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const OperatorHomePage()),
            );
          }
          return;
        } else if (userRole == 'Admin') {
          print('HomePage: Redirecting Admin to Admin Dashboard');
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const AdminHomePage()),
            );
          }
          return;
        }

        // If user is Passenger, allow access
        if (userRole == 'Passenger') {
          print('HomePage: Passenger access granted');
        } else {
          print(
              'HomePage: ⚠️ Unknown role: $userRole - Allowing access but logging warning');
        }
      }
    } catch (e) {
      print('HomePage: Error checking user role: $e');
      // Don't block access if there's an error, but log it
    }
  }

  @override
  void dispose() {
    _balanceNotifier?.removeListener(_onBalanceNotifierChanged);
    _tapEventSubscription?.cancel();
    _fareMatrixService.fareMatrixNotifier.removeListener(_onFareMatrixChanged);
    // Don't stop RFID polling here - it's now global and should run regardless of current page
    // _rfidService.stopRFIDPolling();
    // _rfidService.dispose();
    super.dispose();
  }

  /// Start RFID polling to detect card taps (if not already running)
  Future<void> _startRFIDPolling() async {
    try {
      print('HomePage: Ensuring RFID polling is active for fare deduction...');
      final started = await _rfidService.startRFIDPolling();
      if (started) {
        print('HomePage: ✅ RFID polling is active');

        // Listen to tap events (optional - for logging/debugging)
        _tapEventSubscription = _rfidService.tapEventStream.listen((event) {
          print(
              'HomePage: 📱 Card tap event received: ${event.cardId} (${event.tapType})');
        });
      } else {
        print(
            'HomePage: ⚠️ RFID polling is already running or failed to start');
      }
    } catch (e) {
      print('HomePage: ❌ Error ensuring RFID polling: $e');
    }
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
          _currentUserName = (user.fullName ?? '').trim();
        });
        _subscribeToBalanceChanges();
        print('HomePage: ✅ User ID set: $_currentUserId');
      } else {
        print('HomePage: ⚠️ No user found');
      }
    } catch (e) {
      print('Error getting current user: $e');
    }
  }

  void _subscribeToBalanceChanges() {
    _balanceNotifier?.removeListener(_onBalanceNotifierChanged);
    if (_currentUserId == null) return;
    _balanceNotifier = _walletRepo.balanceNotifierFor(_currentUserId!);
    _balanceNotifier!.addListener(_onBalanceNotifierChanged);
    // Initialize balance immediately with current notifier value
    _balance = _balanceNotifier!.value;
    print('HomePage: ✅ Subscribed to balance changes for user $_currentUserId');
    print('HomePage: Initial balance from notifier: ₱$_balance');
    if (mounted) {
      setState(() {});
    }
  }

  void _onBalanceNotifierChanged() {
    if (!mounted) return;
    final notifier = _balanceNotifier;
    if (notifier == null) return;
    final newBalance = notifier.value;
    final oldBalance = _balance;
    print('HomePage: 🔄 Balance notifier changed: ₱$oldBalance → ₱$newBalance');
    setState(() {
      _balance = newBalance;
    });
    print('HomePage: ✅ Balance UI updated automatically');
  }

  Future<void> _load() async {
    print('HomePage: Loading balance from database...');
    if (_currentUserId != null) {
      // Ensure notifier is initialized before loading
      if (_balanceNotifier == null) {
        _subscribeToBalanceChanges();
      }

      // Load balance from database (this will also update the notifier via getBalance)
      final b = await _getBalance(_currentUserId!);
      print('HomePage: ✅ Balance loaded from database: ₱${b.amount}');

      // The notifier should already be updated by getBalance() in WalletRepositoryDock
      // The ValueListenableBuilder in the UI will automatically update when notifier changes
      // But we'll also sync the local state for consistency
      if (mounted) {
        setState(() {
          _balance = b.amount;
        });
      }
      print('HomePage: ✅ Balance state synced: ₱$_balance');
    } else {
      print('HomePage: ⚠️ Cannot load balance - userId is null');
    }
  }

  Future<void> _loadFareMatrix() async {
    setState(() => _isLoadingFareMatrix = true);
    try {
      final baseFare = await _fareMatrixService.getBaseFare();
      final ratePerKm = await _fareMatrixService.getRatePerKm();
      setState(() {
        _baseFare = baseFare;
        _ratePerKm = ratePerKm;
        _isLoadingFareMatrix = false;
      });
    } catch (e) {
      print('HomePage: Error loading fare matrix: $e');
      setState(() => _isLoadingFareMatrix = false);
    }
  }

  Future<void> _loadWithSuccessNotification() async {
    print('_loadWithSuccessNotification: Previous balance: $_balance');
    final previousBalance = _balance;
    await _load();
    print('_loadWithSuccessNotification: New balance: $_balance');

    // Show success notification if balance increased
    if (mounted &&
        previousBalance != null &&
        _balance != null &&
        _balance! > previousBalance) {
      final increase = _balance! - previousBalance;
      print('_loadWithSuccessNotification: Balance increased by $increase');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Balance Updated!',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              Text('New balance: ₱${_balance!.toStringAsFixed(2)}'),
              Text('Added: ₱${increase.toStringAsFixed(2)}'),
            ],
          ),
          backgroundColor: AppColors.freshGreen,
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      print('_loadWithSuccessNotification: No balance increase detected');
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasUserName =
        _currentUserName != null && _currentUserName!.isNotEmpty;
    final appBarTitleStyle = Theme.of(context).appBarTheme.titleTextStyle ??
        Theme.of(context).textTheme.titleLarge;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Go Fare',
          style: appBarTitleStyle?.copyWith(color: Colors.white) ??
              const TextStyle(color: Colors.white),
        ),
        actions: [
          if (hasUserName)
            SizedBox(
              width: MediaQuery.of(context).size.width * 0.38,
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'Welcome $_currentUserName!',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: appBarTitleStyle?.copyWith(color: Colors.white) ??
                        const TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const UserProfilePage(),
                ),
              );
            },
            icon: const Icon(Icons.person),
            tooltip: 'Profile',
          ),
          IconButton(
            onPressed: () {
              // Show logout confirmation dialog
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Logout'),
                  content: const Text('Are you sure you want to logout?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                            color: Color.fromARGB(255, 243, 244, 247)),
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        // Get root navigator BEFORE closing dialog
                        final rootNavigator =
                            Navigator.of(context, rootNavigator: true);

                        // Close dialog first
                        Navigator.of(context).pop();

                        // Sign out from Supabase to clear session
                        try {
                          final authService = SupabaseAuthService(
                            SupabaseUserRepository(),
                            SupabaseClientService.client,
                          );
                          await authService.signOut();
                          print('HomePage: ✅ Session cleared on logout');
                        } catch (e) {
                          print('HomePage: ⚠️ Error signing out: $e');
                        }

                        // Stop RFID polling on logout
                        try {
                          await _rfidService.stopRFIDPolling();
                          print('HomePage: RFID polling stopped on logout');
                        } catch (e) {
                          print('HomePage: Error stopping RFID polling: $e');
                        }

                        // Wait a frame to ensure dialog is fully closed
                        await Future.delayed(const Duration(milliseconds: 200));

                        // Navigate to login page using captured root navigator
                        rootNavigator.pushAndRemoveUntil(
                          MaterialPageRoute(
                            builder: (context) => const LoginPage(),
                          ),
                          (route) => false, // Remove all previous routes
                        );
                      },
                      child: const Text(
                        'Logout',
                        style: TextStyle(color: AppColors.errorRed),
                      ),
                    ),
                  ],
                ),
              );
            },
            icon: const Icon(Icons.logout),
          )
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _load();
          await _loadFareMatrix();
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _BalanceCard(
              balanceNotifier: _balanceNotifier,
              initialBalance: _balance,
              onRefresh: () async {
                await _load();
              },
              onReload: () async {
                // Show reload amount selection dialog with PayMongo integration
                await ReloadAmountDialog.show(
                  context,
                  userId: _currentUserId ?? 'user-id-placeholder',
                  onPaymentSuccess: () async {
                    print('HomePage: Payment success callback triggered');
                    // Refresh balance when payment is successful
                    if (mounted) {
                      print('HomePage: Calling _loadWithSuccessNotification');
                      await _loadWithSuccessNotification();
                      print('HomePage: _loadWithSuccessNotification completed');
                    }
                  },
                );
              },
            ),
            const SizedBox(height: 16),
            _FareMatrixCard(
              baseFare: _baseFare,
              ratePerKm: _ratePerKm,
              isLoading: _isLoadingFareMatrix,
            ),
            const SizedBox(height: 16),
            _VehicleTrackingCard(
              userId: _currentUserId,
            ),
            const SizedBox(height: 16),
            _Tile(
              icon: Icons.receipt_long,
              title: 'Spending History',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const SpendingHistoryPage(),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            _Tile(
              icon: Icons.contactless,
              title: 'RFID Cards',
              onTap: () {
                if (_currentUserId != null) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => RFIDCardManagementPage(
                        userId: _currentUserId!,
                      ),
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please log in to access RFID cards'),
                      backgroundColor: AppColors.errorRed,
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  final ValueNotifier<double>? balanceNotifier;
  final double? initialBalance;
  final VoidCallback onReload;
  final VoidCallback? onRefresh;
  const _BalanceCard({
    required this.balanceNotifier,
    this.initialBalance,
    required this.onReload,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    // Use ValueListenableBuilder to automatically rebuild when balance changes
    if (balanceNotifier != null) {
      return ValueListenableBuilder<double>(
        valueListenable: balanceNotifier!,
        builder: (context, balance, child) {
          print('_BalanceCard: Rebuilding with balance: $balance');
          return _buildBalanceContent(context, balance);
        },
      );
    } else {
      // Fallback if notifier is not available yet
      return _buildBalanceContent(context, initialBalance);
    }
  }

  Widget _buildBalanceContent(BuildContext context, double? amount) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Account Balance',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: AppColors.coolGray,
                          fontWeight: FontWeight.w600,
                        )),
                // Show a subtle indicator when balance is updating
                if (amount != null)
                  Icon(
                    Icons.account_balance_wallet,
                    size: 20,
                    color: AppColors.deepBlue.withOpacity(0.6),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              amount == null ? '-' : '₱${amount.toStringAsFixed(2)}',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: AppColors.deepBlue,
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: onReload,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: const Text(
                  'Reload Card',
                  style: TextStyle(fontSize: 16),
                ),
              ),
            ),
            if (onRefresh != null) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () {
                    print('Manual refresh button pressed');
                    onRefresh!();
                  },
                  child: const Text('Refresh Balance'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback? onTap;
  const _Tile({required this.icon, required this.title, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 36, color: AppColors.deepBlue),
              const SizedBox(height: 8),
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

class _FareMatrixCard extends StatelessWidget {
  final double? baseFare;
  final double? ratePerKm;
  final bool isLoading;

  const _FareMatrixCard({
    required this.baseFare,
    required this.ratePerKm,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.receipt_long,
                  color: AppColors.deepBlue,
                  size: 18,
                ),
                const SizedBox(width: 6),
                const Text(
                  'Fare Matrix',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.deepBlue,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(8.0),
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: _buildCompactFareInfo(
                      icon: Icons.payments,
                      label: 'Base Fare',
                      value: baseFare != null
                          ? '₱${baseFare!.toStringAsFixed(2)}'
                          : 'N/A',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildCompactFareInfo(
                      icon: Icons.straighten,
                      label: 'Rate/km',
                      value: ratePerKm != null
                          ? '₱${ratePerKm!.toStringAsFixed(2)}'
                          : 'N/A',
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCompactFareInfo({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.deepBlue.withOpacity(0.05),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.deepBlue, size: 14),
              const SizedBox(width: 4),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.coolGray,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.deepBlue,
            ),
          ),
        ],
      ),
    );
  }
}

class _VehicleTrackingCard extends StatelessWidget {
  final String? userId;

  const _VehicleTrackingCard({
    required this.userId,
  });

  String _buildGeoLinkerUrl() {
    final url = GeoLinkerConfig.getWebAppUrlWithAuthNoTrail();
    print('🏠 HomePage: Building GeoLinker URL');
    print('🏠 HomePage: URL: $url');
    return url;
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.directions_bus,
                      color: AppColors.deepBlue,
                      size: 24,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Vehicle Tracking',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.deepBlue,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'GeoLinker map · device ${GeoLinkerConfig.defaultTrackerDeviceId}',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.coolGray,
                  ),
                ),
              ],
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              // Use 70% of screen height for longer view, with minimum of 600px
              final screenHeight = MediaQuery.of(context).size.height;
              final calculatedHeight = screenHeight * 0.70;
              final mapHeight =
                  calculatedHeight > 600 ? calculatedHeight : 600.0;

              return SizedBox(
                height: mapHeight,
                child: ClipRRect(
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(12),
                    bottomRight: Radius.circular(12),
                  ),
                  child: GeoLinkerWebView(
                    initialUrl: _buildGeoLinkerUrl(),
                    enableLocationServices: true,
                    hideAppBar: true,
                    onPageFinished: (url) {
                      print('HomePage: GeoLinker map loaded: $url');
                    },
                    onPageError: (error) {
                      print('HomePage: GeoLinker map error: $error');
                    },
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
