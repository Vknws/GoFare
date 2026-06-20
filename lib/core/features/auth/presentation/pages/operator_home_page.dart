import 'package:flutter/material.dart';
import 'package:go_fare/core/features/auth/presentation/pages/login_page.dart';
import 'package:go_fare/core/theme/app_theme.dart';
import 'package:go_fare/core/constants/geolinker_config.dart';
import 'package:go_fare/core/features/maps/presentation/pages/map_view_page.dart';
import 'package:go_fare/core/features/hardware/data/services/gps_tracking_service.dart';
import 'package:go_fare/core/features/wallet/domain/data/repositories/transaction_repository_dock.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';
import 'package:go_fare/core/features/wallet/domain/entities/transaction.dart';
import 'package:go_fare/core/features/hardware/data/services/rfid_service.dart';
import 'package:go_fare/core/features/auth/data/services/supabase_auth_service.dart';
import 'package:go_fare/core/features/auth/data/repositories/supabase_user_repository.dart';
import 'package:go_fare/core/features/auth/data/repositories/daily_assignment_repository.dart';
import 'package:go_fare/core/features/home/presentation/pages/home_page.dart';
import 'package:go_fare/core/features/auth/presentation/pages/admin_home_page.dart';

class OperatorHomePage extends StatefulWidget {
  const OperatorHomePage({super.key});

  @override
  State<OperatorHomePage> createState() => _OperatorHomePageState();
}

class _OperatorHomePageState extends State<OperatorHomePage> {
  int _selectedIndex = 0; // 0: Dashboard, 1: Daily Assignment

  // Current user ID for map tracking
  String? _currentUserId;

  // Daily Assignment form controllers
  final _driverNameController = TextEditingController();
  final _paoController = TextEditingController();
  final _vehicleNumberController = TextEditingController();
  bool _isSubmittingAssignment = false;

  // Recent transactions for dashboard (fare payments from spending history)
  List<Transaction> _recentFareTransactions = [];
  bool _isLoadingRecentTransactions = false;

  // GPS Tracking Service
  final GPSTrackingService _gpsService = GPSTrackingService();
  bool _isGpsTracking = false;
  String? _currentVehicleId;

  // Note: RFIDTransactionRepository no longer needed for passenger counting
  // We now count tap_in transactions directly from spending_history

  // Wallet Transaction Repository (for fare payments from spending history)
  final TransactionRepositoryDock _walletTransactionRepository =
      TransactionRepositoryDock();

  // Daily Assignment Repository
  final DailyAssignmentRepository _dailyAssignmentRepository =
      DailyAssignmentRepository();

  // Today's Overview Data
  int _totalPassengersToday = 0;
  double _totalCollectedToday = 0.0;
  int _totalCardHolders = 0;
  bool _isLoadingOverview = false;
  int? _lastLoadedIndex;

  @override
  void initState() {
    super.initState();
    _checkUserRoleAndRedirect();
    _getCurrentUserId();
    // Check if GPS tracking should be active (from previous session)
    _checkGPSStatus();
    // Load today's overview data
    _loadTodaysOverview();
    // Load recent transactions
    _loadRecentTransactions();
  }

  /// Get current user ID for map tracking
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
      }
    } catch (e) {
      print('OperatorHomePage: Error getting current user ID: $e');
    }
  }

  /// Check user role and redirect if they don't have access to Operator dashboard
  Future<void> _checkUserRoleAndRedirect() async {
    try {
      final authService = SupabaseAuthService(
        SupabaseUserRepository(),
        SupabaseClientService.client,
      );
      final user = await authService.getCurrentUser();

      if (user != null) {
        final userRole = user.userRole;
        print('OperatorHomePage: User role check - Current role: $userRole');

        // If user is not a Transport Operator, redirect to their appropriate dashboard
        if (userRole == 'Passenger') {
          print(
              'OperatorHomePage: Redirecting Passenger to Passenger Dashboard');
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const HomePage()),
            );
          }
          return;
        } else if (userRole == 'Admin') {
          print('OperatorHomePage: Redirecting Admin to Admin Dashboard');
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const AdminHomePage()),
            );
          }
          return;
        }

        // If user is Transport Operator, allow access
        if (userRole == 'Transport Operator') {
          print('OperatorHomePage: Transport Operator access granted');
        } else {
          print('OperatorHomePage: ⚠️ Unknown role: $userRole - Access denied');
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const LoginPage()),
            );
          }
        }
      } else {
        print('OperatorHomePage: No user found - Redirecting to login');
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const LoginPage()),
          );
        }
      }
    } catch (e) {
      print('OperatorHomePage: Error checking user role: $e');
      // Redirect to login on error
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const LoginPage()),
        );
      }
    }
  }

  @override
  void dispose() {
    _driverNameController.dispose();
    _paoController.dispose();
    _vehicleNumberController.dispose();
    // Note: We don't stop GPS tracking on dispose - it should continue running
    // _gpsService.dispose(); // Uncomment if you want to stop tracking when leaving page
    super.dispose();
  }

  Future<void> _checkGPSStatus() async {
    // Check if there's an active vehicle assignment and start tracking
    // This can be extended to check from a database or shared preferences
  }

  /// Load today's overview data (total passengers and collected fare)
  Future<void> _loadTodaysOverview() async {
    setState(() => _isLoadingOverview = true);

    try {
      // Get today's date range
      final now = DateTime.now();
      final startOfDay = DateTime(now.year, now.month, now.day);
      final endOfDay = startOfDay.add(const Duration(days: 1));

      // Count total passengers by counting tap_in transactions from spending_history
      final tapInTransactions =
          await _walletTransactionRepository.getTapInTransactions(
        startDate: startOfDay,
        endDate: endOfDay,
      );

      // Each tap_in represents one passenger
      _totalPassengersToday = tapInTransactions.length;

      // Load fare payment transactions from spending history for accurate totals
      final fareTransactions =
          await _walletTransactionRepository.getAllFareTransactions(
        startDate: startOfDay,
        endDate: endOfDay,
      );

      // Calculate total collected fare from fare transactions
      _totalCollectedToday = fareTransactions.fold(
        0.0,
        (sum, transaction) => sum + transaction.amount,
      );

      // Count total card holders from user_rfid_cards table (active cards only)
      await _loadTotalCardHolders();

      print('OperatorHomePage: Today\'s Overview loaded');
      print(
          'OperatorHomePage: Total Passengers (tap_in count): $_totalPassengersToday');
      print(
          'OperatorHomePage: Total Collected: ₱${_totalCollectedToday.toStringAsFixed(2)}');
      print('OperatorHomePage: Total Card Holders: $_totalCardHolders');
    } catch (e) {
      print('OperatorHomePage: Error loading today\'s overview: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingOverview = false);
      }
    }
  }

  /// Load total card holders count from user_rfid_cards table
  /// Counts unique/distinct user_ids to get the total number of users who have cards
  Future<void> _loadTotalCardHolders() async {
    try {
      // Get all user_ids from user_rfid_cards where is_active = true
      // We'll count distinct/unique user_ids to get the total number of card holders (users)
      final response = await SupabaseClientService.client
          .from('user_rfid_cards')
          .select('user_id')
          .eq('is_active', true);

      print('OperatorHomePage: Raw response from user_rfid_cards: $response');
      print(
          'OperatorHomePage: Total rows returned: ${(response as List).length}');

      // Extract user_ids and filter out nulls
      final allUserIds = (response as List)
          .map((row) => row['user_id'] as String?)
          .where((userId) => userId != null && userId.isNotEmpty)
          .toList();

      print(
          'OperatorHomePage: All user IDs (after filtering nulls): $allUserIds');
      print(
          'OperatorHomePage: Total user-card links (including duplicates): ${allUserIds.length}');

      // Get unique/distinct users by converting to a Set
      // A Set automatically removes duplicates, giving us only unique user IDs
      final uniqueUsers = allUserIds.toSet();
      final uniqueUserCount = uniqueUsers.length;

      print(
          'OperatorHomePage: Unique/distinct users (card holders): $uniqueUsers');
      print('OperatorHomePage: Total unique card holders: $uniqueUserCount');

      // Debug: Show each user ID and how many times it appears
      final userCounts = <String, int>{};
      for (final userId in allUserIds) {
        if (userId != null) {
          userCounts[userId] = (userCounts[userId] ?? 0) + 1;
        }
      }
      print('OperatorHomePage: User ID counts: $userCounts');
      print('OperatorHomePage: Breakdown - Each user and their card count:');
      userCounts.forEach((userId, count) {
        print('  User $userId: $count card(s)');
      });

      setState(() {
        _totalCardHolders = uniqueUserCount;
      });

      print(
          'OperatorHomePage: Total Card Holders: $_totalCardHolders (${allUserIds.length} total card-user links, $uniqueUserCount unique users)');
    } catch (e) {
      print('OperatorHomePage: Error loading total card holders: $e');
      print('OperatorHomePage: Error stack trace: ${StackTrace.current}');
      // Set to 0 on error
      setState(() {
        _totalCardHolders = 0;
      });
    }
  }

  /// Load recent transactions for the dashboard
  Future<void> _loadRecentTransactions() async {
    setState(() => _isLoadingRecentTransactions = true);

    try {
      // Load the 10 most recent fare payment transactions from all passengers' spending history
      final transactions =
          await _walletTransactionRepository.getAllFareTransactions(
        limit: 10,
      );

      setState(() {
        _recentFareTransactions = transactions;
      });

      print(
          'OperatorHomePage: Loaded ${transactions.length} recent fare payment transactions');
    } catch (e, stackTrace) {
      print('OperatorHomePage: Error loading recent fare transactions: $e');
      print('OperatorHomePage: Stack trace: $stackTrace');
    } finally {
      if (mounted) {
        setState(() => _isLoadingRecentTransactions = false);
      }
    }
  }

  // Note: _calculateTotalPassengers method removed - now counting tap_in transactions directly from spending_history

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Transport Operator'),
        actions: [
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
                        style: TextStyle(color: AppColors.coolGray),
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
                          print(
                              'OperatorHomePage: ✅ Session cleared on logout');
                        } catch (e) {
                          print('OperatorHomePage: ⚠️ Error signing out: $e');
                        }

                        // Stop RFID polling on logout
                        try {
                          final rfidService = RFIDService();
                          await rfidService.stopRFIDPolling();
                          print(
                              'OperatorHomePage: RFID polling stopped on logout');
                        } catch (e) {
                          print(
                              'OperatorHomePage: Error stopping RFID polling: $e');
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
      drawer: _buildSidePanel(),
      body: _buildBody(),
    );
  }

  Widget _buildSidePanel() {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const DrawerHeader(
            decoration: BoxDecoration(
              color: AppColors.deepBlue,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.directions_bus,
                  color: Colors.white,
                  size: 40,
                ),
                SizedBox(height: 8),
                Text(
                  'Transport Operator',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Fleet Management',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          _buildDrawerItem(
            icon: Icons.dashboard,
            title: 'Dashboard',
            index: 0,
          ),
          _buildDrawerItem(
            icon: Icons.assignment,
            title: 'Daily Assignment',
            index: 1,
          ),
          // Hardware Test - Commented out
          // _buildDrawerItem(
          //   icon: Icons.bug_report,
          //   title: 'Hardware Test',
          //   index: 4,
          // ),
        ],
      ),
    );
  }

  Widget _buildDrawerItem({
    required IconData icon,
    required String title,
    required int index,
  }) {
    final isSelected = _selectedIndex == index;
    return ListTile(
      leading: Icon(
        icon,
        color: isSelected ? AppColors.deepBlue : AppColors.coolGray,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: isSelected ? AppColors.deepBlue : AppColors.darkGray,
          fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
        ),
      ),
      selected: isSelected,
      selectedTileColor: AppColors.deepBlue.withOpacity(0.1),
      onTap: () {
        setState(() => _selectedIndex = index);
        Navigator.pop(context); // Close drawer
      },
    );
  }

  Widget _buildBody() {
    // Refresh today's overview and recent transactions when dashboard is selected (only once per selection)
    if (_selectedIndex == 0 && _lastLoadedIndex != 0) {
      _lastLoadedIndex = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadTodaysOverview();
        _loadRecentTransactions();
      });
    } else if (_selectedIndex != 0) {
      _lastLoadedIndex = _selectedIndex;
    }

    switch (_selectedIndex) {
      case 0:
        return _buildDashboard();
      case 1:
        return _buildDailyAssignment();
      default:
        return _buildDashboard();
    }
  }

  Widget _buildDashboard() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Metrics Section
          _buildMetricsSection(),
          const SizedBox(height: 12),

          // GPS Tracking Section
          _buildTrackingSection(),
          const SizedBox(height: 12),

          // Fare Transaction Table
          _buildFareTransactionTable(),
          const SizedBox(height: 16), // Add bottom padding to prevent overflow
        ],
      ),
    );
  }

  Widget _buildMetricsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Today\'s Overview',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.deepBlue,
              ),
            ),
            IconButton(
              icon: _isLoadingOverview || _isLoadingRecentTransactions
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              onPressed: (_isLoadingOverview || _isLoadingRecentTransactions)
                  ? null
                  : () {
                      _loadTodaysOverview();
                      _loadRecentTransactions();
                    },
              tooltip: 'Refresh Overview',
            ),
          ],
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1.1,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          children: [
            _buildMetricCard(
              title: 'Total Passengers',
              value: _isLoadingOverview ? '...' : '$_totalPassengersToday',
              icon: Icons.people,
              color: AppColors.freshGreen,
              onTap: _loadTodaysOverview,
            ),
            _buildMetricCard(
              title: 'Total Collected Today',
              value: _isLoadingOverview
                  ? '...'
                  : '₱${_totalCollectedToday.toStringAsFixed(2)}',
              icon: Icons.attach_money,
              color: AppColors.deepBlue,
              onTap: _loadTodaysOverview,
            ),
            _buildMetricCard(
              title: 'Total Card Holder',
              value: _isLoadingOverview ? '...' : '$_totalCardHolders',
              icon: Icons.credit_card,
              color: AppColors.warmYellow,
              onTap: _loadTodaysOverview,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    VoidCallback? onTap,
  }) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 24,
                color: color,
              ),
              const SizedBox(height: 6),
              Text(
                value,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.coolGray,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(height: 4),
                const Icon(
                  Icons.refresh,
                  size: 12,
                  color: AppColors.coolGray,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTrackingSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Vehicle Tracking',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppColors.deepBlue,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Card(
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    if (_currentUserId != null) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => MapViewPage(
                            userId: _currentUserId!,
                            userRole: 'operator',
                          ),
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                              'Please wait while we load your account information'),
                          backgroundColor: AppColors.errorRed,
                        ),
                      );
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Icon(
                          Icons.directions_bus,
                          size: 48,
                          color: AppColors.deepBlue,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Track Vehicle',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: AppColors.deepBlue,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'GeoLinker · ${GeoLinkerConfig.defaultTrackerDeviceId}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.coolGray,
                          ),
                        ),
                        if (_isGpsTracking && _currentVehicleId != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: AppColors.freshGreen.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.satellite_alt,
                                      size: 16,
                                      color: AppColors.freshGreen,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Tracking: ${_vehicleNumberController.text.isNotEmpty ? _vehicleNumberController.text.toUpperCase() : _currentVehicleId!.toUpperCase().replaceAll('_', '-')}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.freshGreen,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'GPS data from NEO6MV2 → GeoLinker',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.coolGray,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFareTransactionTable() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Recent Transactions',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.deepBlue,
              ),
            ),
            IconButton(
              icon: _isLoadingRecentTransactions
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              onPressed: _isLoadingRecentTransactions
                  ? null
                  : () {
                      _loadRecentTransactions();
                    },
              tooltip: 'Refresh transactions',
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: _isLoadingRecentTransactions
              ? const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(
                    child: CircularProgressIndicator(),
                  ),
                )
              : _recentFareTransactions.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(
                              Icons.receipt_long,
                              size: 48,
                              color: AppColors.coolGray,
                            ),
                            SizedBox(height: 16),
                            Text(
                              'No transactions yet',
                              style: TextStyle(
                                fontSize: 16,
                                color: AppColors.coolGray,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Transaction data will appear here once passengers start using the system',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppColors.coolGray,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        columns: const [
                          DataColumn(
                              label: Text('Date & Time',
                                  style:
                                      TextStyle(fontWeight: FontWeight.bold))),
                          DataColumn(
                              label: Text('User ID',
                                  style:
                                      TextStyle(fontWeight: FontWeight.bold))),
                          DataColumn(
                              label: Text('Description',
                                  style:
                                      TextStyle(fontWeight: FontWeight.bold))),
                          DataColumn(
                              label: Text('Geofence',
                                  style:
                                      TextStyle(fontWeight: FontWeight.bold))),
                          DataColumn(
                              label: Text('Vehicle ID',
                                  style:
                                      TextStyle(fontWeight: FontWeight.bold))),
                          DataColumn(
                              label: Text('Fare Amount',
                                  style:
                                      TextStyle(fontWeight: FontWeight.bold))),
                        ],
                        rows: _recentFareTransactions.map((transaction) {
                          // Format timestamp from spending_history table
                          // Use the timestamp field directly from the database
                          final timestamp = transaction.timestamp.toLocal();
                          final timeStr =
                              '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}';
                          final dateStr =
                              '${timestamp.month}/${timestamp.day}/${timestamp.year.toString().substring(2)}';

                          // Get user ID (shortened for display)
                          final userId = transaction.userId ?? 'N/A';
                          final shortUserId = userId.length > 8
                              ? '${userId.substring(0, 8)}...'
                              : userId;

                          // Get description
                          final description =
                              transaction.description ?? 'Fare Payment';

                          // Get geofence name
                          final geofenceName =
                              transaction.geofenceName ?? 'N/A';

                          // Get vehicle ID
                          final vehicleId = transaction.vehicleId ?? 'N/A';

                          // Get fare amount
                          final fareStr =
                              '₱${transaction.amount.toStringAsFixed(2)}';

                          return DataRow(
                            cells: [
                              DataCell(
                                Tooltip(
                                  message:
                                      '${timestamp.year}-${timestamp.month.toString().padLeft(2, '0')}-${timestamp.day.toString().padLeft(2, '0')} ${timeStr}',
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        dateStr,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: AppColors.coolGray,
                                        ),
                                      ),
                                      Text(
                                        timeStr,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              DataCell(
                                Tooltip(
                                  message: userId,
                                  child: Text(
                                    shortUserId,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                              ),
                              DataCell(
                                SizedBox(
                                  width: 150,
                                  child: Text(
                                    description,
                                    style: const TextStyle(fontSize: 12),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              DataCell(
                                Tooltip(
                                  message: geofenceName,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (geofenceName != 'N/A')
                                        const Icon(
                                          Icons.location_on,
                                          size: 14,
                                          color: AppColors.deepBlue,
                                        ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          geofenceName,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: geofenceName != 'N/A'
                                                ? AppColors.deepBlue
                                                : AppColors.coolGray,
                                            fontWeight: geofenceName != 'N/A'
                                                ? FontWeight.w500
                                                : FontWeight.normal,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              DataCell(Text(vehicleId)),
                              DataCell(Text(
                                fareStr,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: transaction.amount > 0
                                      ? AppColors.errorRed
                                      : AppColors.coolGray,
                                ),
                              )),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
        ),
        if (!_isLoadingRecentTransactions &&
            _recentFareTransactions.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.deepBlue.withOpacity(0.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.deepBlue.withOpacity(0.2),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Total from Recent Transactions',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.deepBlue,
                  ),
                ),
                Text(
                  '₱${_recentFareTransactions.fold<double>(0.0, (sum, t) => sum + t.amount).toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.errorRed,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _submitDailyAssignment() async {
    if (_driverNameController.text.isEmpty ||
        _paoController.text.isEmpty ||
        _vehicleNumberController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please fill in all fields'),
          backgroundColor: AppColors.errorRed,
        ),
      );
      return;
    }

    setState(() => _isSubmittingAssignment = true);

    try {
      // Get form values
      final vehicleNumber = _vehicleNumberController.text.trim().toUpperCase();
      final driverName = _driverNameController.text.trim();
      final paoName = _paoController.text.trim();

      // Save daily assignment to database
      print('📝 Saving daily assignment to database...');
      print('📝 Current User ID: $_currentUserId');

      try {
        final savedAssignment =
            await _dailyAssignmentRepository.createAssignment(
          driverName: driverName,
          paoName: paoName,
          vehicleNumber: vehicleNumber,
          operatorId: _currentUserId,
        );
        print('✅ Daily assignment saved to database successfully');
        print('✅ Saved assignment ID: ${savedAssignment.id}');

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✅ Daily assignment saved to database!'),
              backgroundColor: AppColors.freshGreen,
              duration: Duration(seconds: 2),
            ),
          );
        }
      } catch (e, stackTrace) {
        print('❌ Error saving daily assignment to database: $e');
        print('❌ Stack trace: $stackTrace');

        // Show detailed error message to user
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '❌ Database Error',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    e.toString(),
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
              backgroundColor: AppColors.errorRed,
              duration: const Duration(seconds: 5),
            ),
          );
        }
      }

      // Stop existing GPS tracking if any
      if (_currentVehicleId != null && _isGpsTracking) {
        await _gpsService.stopVehicleTracking(_currentVehicleId!);
      }

      // Start GPS tracking for the assigned vehicle
      // Use consistent device ID format for GeoLinker
      // Use "tracker" as base ID to match existing GeoLinker entry "GoFare_tracker"
      // Or use vehicle number if you want separate trackers per vehicle
      final vehicleId =
          'tracker'; // This will become "GoFare_tracker" in GeoLinker
      // Alternative: final vehicleId = vehicleNumber.replaceAll('-', '_').toLowerCase();

      print('🛰️ Starting GPS tracking for vehicle: $vehicleNumber');
      print('🛰️ Device ID in GeoLinker will be: GoFare_$vehicleId');

      final trackingStarted = await _gpsService.initializeVehicleTracking(
        vehicleId: vehicleId,
        vehicleNumber: vehicleNumber,
        driverName: driverName,
      );

      if (trackingStarted) {
        setState(() {
          _isGpsTracking = true;
          _currentVehicleId = vehicleId;
        });

        print('✅ GPS tracking started successfully for GeoLinker');

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content:
                  Text('Daily assignment submitted & GPS tracking started!'),
              backgroundColor: AppColors.freshGreen,
              duration: Duration(seconds: 3),
            ),
          );
        }
      } else {
        print('⚠️ GPS tracking failed to start');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  'Assignment saved, but GPS tracking failed. Check ESP32 connection.'),
              backgroundColor: AppColors.warningOrange,
              duration: Duration(seconds: 4),
            ),
          );
        }
      }

      if (!mounted) return;

      setState(() => _isSubmittingAssignment = false);

      // Don't clear form - keep vehicle info visible
      // _driverNameController.clear();
      // _paoController.clear();
      // _vehicleNumberController.clear();
    } catch (e) {
      print('❌ Error submitting assignment and starting GPS tracking: $e');
      if (mounted) {
        setState(() => _isSubmittingAssignment = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: AppColors.errorRed,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    }
  }

  Widget _buildDailyAssignment() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Header
        const Text(
          'Daily Assignment',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: AppColors.deepBlue,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Assign drivers and PAOs to vehicles for today\'s operations',
          style: TextStyle(
            fontSize: 14,
            color: AppColors.coolGray,
          ),
        ),
        const SizedBox(height: 24),

        // Assignment Form
        Card(
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Assignment Details',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.deepBlue,
                  ),
                ),
                const SizedBox(height: 20),

                // Driver Name Field
                _buildTextField(
                  controller: _driverNameController,
                  label: 'Driver Name',
                  icon: Icons.person,
                  hintText: 'Enter driver\'s full name',
                ),
                const SizedBox(height: 16),

                // PAO Field
                _buildTextField(
                  controller: _paoController,
                  label: 'PAO (Passenger Assistant Officer)',
                  icon: Icons.badge,
                  hintText: 'Enter PAO\'s full name',
                ),
                const SizedBox(height: 16),

                // Vehicle Number Field
                _buildTextField(
                  controller: _vehicleNumberController,
                  label: 'Vehicle Number',
                  icon: Icons.directions_bus,
                  hintText: 'Enter vehicle number (e.g., JEEP-001)',
                ),
                const SizedBox(height: 24),

                // Submit Button
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed:
                        _isSubmittingAssignment ? null : _submitDailyAssignment,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.deepBlue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: _isSubmittingAssignment
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          )
                        : const Text(
                            'Submit Assignment',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required String hintText,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: AppColors.darkGray,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          decoration: InputDecoration(
            hintText: hintText,
            prefixIcon: Icon(icon, color: AppColors.deepBlue),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(
                color: AppColors.deepBlue,
                width: 2,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
          ),
        ),
      ],
    );
  }
}
