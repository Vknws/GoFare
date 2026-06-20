import 'package:flutter/material.dart';
import 'package:go_fare/core/features/auth/presentation/pages/login_page.dart';
import 'package:go_fare/core/theme/app_theme.dart';
import 'package:go_fare/core/constants/geolinker_config.dart';
import 'package:go_fare/core/features/maps/presentation/pages/map_view_page.dart';
import 'package:go_fare/core/features/fare/data/services/fare_matrix_service_dock.dart';
import 'package:go_fare/core/features/hardware/data/services/rfid_service.dart';
import 'package:go_fare/core/features/auth/data/services/supabase_auth_service.dart';
import 'package:go_fare/core/features/auth/data/repositories/supabase_user_repository.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';
import 'package:go_fare/core/features/home/presentation/pages/home_page.dart';
import 'package:go_fare/core/features/auth/presentation/pages/operator_home_page.dart';
import 'package:go_fare/core/features/auth/presentation/pages/approve_discounted_passengers_page.dart';

class AdminHomePage extends StatefulWidget {
  const AdminHomePage({super.key});

  @override
  State<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends State<AdminHomePage> {
  final _baseFareController = TextEditingController(text: '12.00');
  final _ratePerKmController = TextEditingController(text: '2.50');
  final _maxTripDistanceController = TextEditingController(text: '7.0');
  bool _isUpdatingFare = false;
  final _fareMatrixService = FareMatrixServiceDock();

  // Total Active Go Cards count
  int _totalActiveGoCards = 0;
  bool _isLoadingGoCards = false;

  // Total Card Holders count (unique users with active cards)
  int _totalCardHolders = 0;
  bool _isLoadingCardHolders = false;

  // Fare Matrix history (for admin audit)
  List<Map<String, dynamic>> _fareMatrixHistory = [];
  bool _isLoadingFareMatrixHistory = false;

  // Current user ID for map tracking
  String? _currentUserId;

  @override
  void initState() {
    super.initState();
    _checkUserRoleAndRedirect();
    _getCurrentUserId();
    _loadTotalActiveGoCards();
    _loadTotalCardHolders();
    _loadFareMatrix();
    _loadFareMatrixHistory();
  }

  /// Load current fare matrix from database and populate text fields
  Future<void> _loadFareMatrix() async {
    try {
      final baseFare = await _fareMatrixService.getBaseFare();
      final ratePerKm = await _fareMatrixService.getRatePerKm();
      final maxTripDistanceKm =
          await _fareMatrixService.getMaxTripDistanceKm();

      if (mounted) {
        setState(() {
          _baseFareController.text = baseFare.toStringAsFixed(2);
          _ratePerKmController.text = ratePerKm.toStringAsFixed(2);
          _maxTripDistanceController.text =
              maxTripDistanceKm.toStringAsFixed(1);
        });
        print(
            'AdminHomePage: ✅ Loaded fare matrix - Base: ₱$baseFare, Rate/km: ₱$ratePerKm, MaxTrip: ${maxTripDistanceKm}km');
      }
    } catch (e) {
      print('AdminHomePage: ⚠️ Error loading fare matrix: $e');
      // Keep default values if loading fails
    }
  }

  /// Load fare matrix history so Admin can review changes over time.
  Future<void> _loadFareMatrixHistory() async {
    setState(() => _isLoadingFareMatrixHistory = true);

    try {
      final history = await _fareMatrixService.getFareMatrixHistory(limit: 30);
      if (!mounted) return;

      setState(() {
        _fareMatrixHistory = history;
        _isLoadingFareMatrixHistory = false;
      });
    } catch (e) {
      print('AdminHomePage: ⚠️ Error loading fare matrix history: $e');
      if (!mounted) return;

      setState(() {
        _fareMatrixHistory = [];
        _isLoadingFareMatrixHistory = false;
      });
    }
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
      print('AdminHomePage: Error getting current user ID: $e');
    }
  }

  @override
  void dispose() {
    _baseFareController.dispose();
    _ratePerKmController.dispose();
    _maxTripDistanceController.dispose();
    super.dispose();
  }

  /// Check user role and redirect if they don't have access to Admin dashboard
  Future<void> _checkUserRoleAndRedirect() async {
    try {
      final authService = SupabaseAuthService(
        SupabaseUserRepository(),
        SupabaseClientService.client,
      );
      final user = await authService.getCurrentUser();

      if (user != null) {
        final userRole = user.userRole;
        print('AdminHomePage: User role check - Current role: $userRole');

        // If user is not an Admin, redirect to their appropriate dashboard
        if (userRole == 'Passenger') {
          print('AdminHomePage: Redirecting Passenger to Passenger Dashboard');
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const HomePage()),
            );
          }
          return;
        } else if (userRole == 'Transport Operator') {
          print(
              'AdminHomePage: Redirecting Transport Operator to Operator Dashboard');
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const OperatorHomePage()),
            );
          }
          return;
        }

        // If user is Admin, allow access
        if (userRole == 'Admin') {
          print('AdminHomePage: Admin access granted');
        } else {
          print('AdminHomePage: ⚠️ Unknown role: $userRole - Access denied');
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const LoginPage()),
            );
          }
        }
      } else {
        print('AdminHomePage: No user found - Redirecting to login');
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const LoginPage()),
          );
        }
      }
    } catch (e) {
      print('AdminHomePage: Error checking user role: $e');
      // Redirect to login on error
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const LoginPage()),
        );
      }
    }
  }

  /// Load total active Go Cards count from user_rfid_cards table
  Future<void> _loadTotalActiveGoCards() async {
    setState(() => _isLoadingGoCards = true);

    try {
      // Get all rows from user_rfid_cards where is_active = true
      final response = await SupabaseClientService.client
          .from('user_rfid_cards')
          .select('id')
          .eq('is_active', true);

      final count = (response as List).length;

      print('AdminHomePage: Total Active Go Cards: $count');

      if (mounted) {
        setState(() {
          _totalActiveGoCards = count;
          _isLoadingGoCards = false;
        });
      }
    } catch (e) {
      print('AdminHomePage: Error loading total active Go Cards: $e');
      if (mounted) {
        setState(() {
          _totalActiveGoCards = 0;
          _isLoadingGoCards = false;
        });
      }
    }
  }

  /// Load total card holders count from user_rfid_cards table
  /// Counts unique/distinct user_ids to get the total number of users who have cards
  Future<void> _loadTotalCardHolders() async {
    setState(() => _isLoadingCardHolders = true);

    try {
      // Get all user_ids from user_rfid_cards where is_active = true
      // We'll count distinct/unique user_ids to get the total number of card holders (users)
      final response = await SupabaseClientService.client
          .from('user_rfid_cards')
          .select('user_id')
          .eq('is_active', true);

      print('AdminHomePage: Raw response from user_rfid_cards: $response');
      print('AdminHomePage: Total rows returned: ${(response as List).length}');

      // Extract user_ids and filter out nulls
      final allUserIds = (response as List)
          .map((row) => row['user_id'] as String?)
          .where((userId) => userId != null && userId.isNotEmpty)
          .toList();

      print('AdminHomePage: All user IDs (after filtering nulls): $allUserIds');
      print(
          'AdminHomePage: Total user-card links (including duplicates): ${allUserIds.length}');

      // Get unique/distinct users by converting to a Set
      // A Set automatically removes duplicates, giving us only unique user IDs
      final uniqueUsers = allUserIds.toSet();
      final uniqueUserCount = uniqueUsers.length;

      print(
          'AdminHomePage: Unique/distinct users (card holders): $uniqueUsers');
      print('AdminHomePage: Total unique card holders: $uniqueUserCount');

      if (mounted) {
        setState(() {
          _totalCardHolders = uniqueUserCount;
          _isLoadingCardHolders = false;
        });
      }

      print(
          'AdminHomePage: Total Card Holders: $_totalCardHolders (${allUserIds.length} total card-user links, $uniqueUserCount unique users)');
    } catch (e) {
      print('AdminHomePage: Error loading total card holders: $e');
      print('AdminHomePage: Error stack trace: ${StackTrace.current}');
      if (mounted) {
        setState(() {
          _totalCardHolders = 0;
          _isLoadingCardHolders = false;
        });
      }
    }
  }


  Future<void> _updateFareMatrix() async {
    if (_baseFareController.text.isEmpty ||
        _ratePerKmController.text.isEmpty ||
        _maxTripDistanceController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please fill in all fare fields'),
          backgroundColor: AppColors.errorRed,
        ),
      );
      return;
    }

    final baseFare = double.tryParse(_baseFareController.text);
    final ratePerKm = double.tryParse(_ratePerKmController.text);
    final maxTripDistanceKm =
        double.tryParse(_maxTripDistanceController.text);

    if (baseFare == null || ratePerKm == null || maxTripDistanceKm == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter valid numbers'),
          backgroundColor: AppColors.errorRed,
        ),
      );
      return;
    }

    if (baseFare < 0 || ratePerKm < 0 || maxTripDistanceKm <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Fare values cannot be negative and distance must be > 0'),
          backgroundColor: AppColors.errorRed,
        ),
      );
      return;
    }

    setState(() => _isUpdatingFare = true);

    try {
      // Update fare matrix
      await _fareMatrixService.updateFareMatrix(
        baseFare: baseFare,
        ratePerKm: ratePerKm,
        maxTripDistanceKm: maxTripDistanceKm,
      );

      await _loadFareMatrixHistory();

      if (!mounted) return;

      setState(() => _isUpdatingFare = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Fare matrix updated successfully\nBase Fare: ₱$baseFare, Rate/km: ₱$ratePerKm, Max Trip: ${maxTripDistanceKm}km\nImplementation Date: ${DateTime.now().toString().split('.')[0]}'),
          backgroundColor: AppColors.freshGreen,
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() => _isUpdatingFare = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update fare matrix: $e'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin'),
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
                        final rootNavigator = Navigator.of(context, rootNavigator: true);
                        
                        // Close dialog first
                        Navigator.of(context).pop();
                        
                        // Sign out from Supabase to clear session
                        try {
                          final authService = SupabaseAuthService(
                            SupabaseUserRepository(),
                            SupabaseClientService.client,
                          );
                          await authService.signOut();
                          print('AdminHomePage: ✅ Session cleared on logout');
                        } catch (e) {
                          print('AdminHomePage: ⚠️ Error signing out: $e');
                        }
                        
                        // Stop RFID polling on logout
                        try {
                          final rfidService = RFIDService();
                          await rfidService.stopRFIDPolling();
                          print(
                              'AdminHomePage: RFID polling stopped on logout');
                        } catch (e) {
                          print(
                              'AdminHomePage: Error stopping RFID polling: $e');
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
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Dashboard Metrics Section
          _buildMetricsSection(),
          const SizedBox(height: 20),

          // Approve Discounted Passengers Navigation
          _buildDiscountedPassengersNavigation(),
          const SizedBox(height: 20),

          // GPS Tracking Section
          _buildTrackingSection(),
          const SizedBox(height: 20),

          // Fare Matrix Section
          _buildFareMatrixSection(),
        ],
      ),
    );
  }

  Widget _buildMetricsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Overview',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppColors.deepBlue,
          ),
        ),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1.1,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          children: [
            _buildMetricCard(
              title: 'Total Active Go Cards',
              value: _isLoadingGoCards ? '...' : '$_totalActiveGoCards',
              icon: Icons.credit_card,
              color: AppColors.freshGreen,
              onTap: _loadTotalActiveGoCards,
            ),
            _buildMetricCard(
              title: 'Total Card Holder',
              value: _isLoadingCardHolders ? '...' : '$_totalCardHolders',
              icon: Icons.people,
              color: AppColors.warmYellow,
              onTap: _loadTotalCardHolders,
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

  Widget _buildDiscountedPassengersNavigation() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Approve Discounted Passengers',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppColors.deepBlue,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Review and approve discount verification for Students, Senior Citizens, and PWD',
          style: TextStyle(
            fontSize: 14,
            color: AppColors.coolGray,
          ),
        ),
        const SizedBox(height: 16),
        Card(
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const ApproveDiscountedPassengersPage(),
                ),
              );
            },
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Icon(
                    Icons.verified_user,
                    size: 48,
                    color: AppColors.deepBlue,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Manage Discount Verifications',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: AppColors.deepBlue,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Approve or reject discount verification requests',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.coolGray,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_ios,
                    color: AppColors.coolGray,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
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
        const SizedBox(height: 16),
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
                            userRole: 'admin',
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

  Widget _buildFareMatrixSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Set Fare Matrix',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppColors.deepBlue,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Configure base fare, rate per kilometer, and maximum trip distance for fare computation',
          style: TextStyle(
            fontSize: 14,
            color: AppColors.coolGray,
          ),
        ),
        const SizedBox(height: 16),
        Card(
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Base Fare (₱)',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppColors.darkGray,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _baseFareController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              hintText: '12.00',
                              prefixText: '₱ ',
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
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Rate per KM (₱)',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppColors.darkGray,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _ratePerKmController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              hintText: '2.50',
                              prefixText: '₱ ',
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
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Maximum Trip Distance (km)',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.darkGray,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _maxTripDistanceController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        hintText: '7.0',
                        suffixText: 'km',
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
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 45,
                  child: ElevatedButton(
                    onPressed: _isUpdatingFare ? null : _updateFareMatrix,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.deepBlue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: _isUpdatingFare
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
                            'Update Fare Matrix',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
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
                        color: AppColors.freshGreen,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Fare calculation: Base Fare (covers first 4km) + ((Distance - Free 4km, up to Max Trip Distance) × Rate per KM)',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.freshGreen,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                _buildFareMatrixHistorySection(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFareMatrixHistorySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Fare Matrix History',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.deepBlue,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Refresh history',
              onPressed: _isLoadingFareMatrixHistory ? null : _loadFareMatrixHistory,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_isLoadingFareMatrixHistory)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_fareMatrixHistory.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.coolGray.withOpacity(0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'No fare matrix history found.',
              style: TextStyle(
                color: AppColors.coolGray,
                fontSize: 13,
              ),
            ),
          )
        else
          ..._fareMatrixHistory.map(_buildFareMatrixHistoryItem),
      ],
    );
  }

  Widget _buildFareMatrixHistoryItem(Map<String, dynamic> row) {
    final baseFare = (row['base_fare'] as num?)?.toDouble() ?? 0.0;
    final ratePerKm = (row['rate_per_km'] as num?)?.toDouble() ?? 0.0;
    final maxTripDistanceKm =
        (row['max_trip_distance_km'] as num?)?.toDouble() ?? 0.0;
    final implementationDateRaw = row['implementation_date'] as String?;
    final implementationDate = implementationDateRaw != null
        ? DateTime.tryParse(implementationDateRaw)
        : null;
    final isActive = row['is_active'] as bool? ?? false;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isActive
            ? AppColors.freshGreen.withOpacity(0.08)
            : AppColors.coolGray.withOpacity(0.05),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isActive
              ? AppColors.freshGreen.withOpacity(0.35)
              : AppColors.coolGray.withOpacity(0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  implementationDate != null
                      ? 'Implemented: ${_formatDateTime(implementationDate)}'
                      : 'Implemented: -',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.darkGray,
                  ),
                ),
              ),
              if (isActive)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.freshGreen,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'ACTIVE',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Base: ₱${baseFare.toStringAsFixed(2)}  •  Rate/km: ₱${ratePerKm.toStringAsFixed(2)}  •  Max Trip: ${maxTripDistanceKm.toStringAsFixed(1)} km',
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.darkGray,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final mm = local.month.toString().padLeft(2, '0');
    final dd = local.day.toString().padLeft(2, '0');
    final yyyy = local.year.toString();
    final hh = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$yyyy-$mm-$dd $hh:$min';
  }
}
