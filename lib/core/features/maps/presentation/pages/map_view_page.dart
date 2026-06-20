import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_fare/core/features/maps/presentation/widgets/geolinker_webview.dart';
import 'package:go_fare/core/features/maps/domain/services/location_service.dart';
import 'package:go_fare/core/features/maps/data/services/supabase_location_service.dart';
import 'package:go_fare/core/theme/app_theme.dart';
import 'package:go_fare/core/constants/geolinker_config.dart';
import 'package:url_launcher/url_launcher.dart';

/// MapView page showing all users' locations with GeoLinker integration
class MapViewPage extends StatefulWidget {
  final String userId;
  final String userRole;

  const MapViewPage({
    super.key,
    required this.userId,
    required this.userRole,
  });

  @override
  State<MapViewPage> createState() => _MapViewPageState();
}

class _MapViewPageState extends State<MapViewPage> {
  late final LocationService _locationService;
  Position? _currentPosition;
  /// Phone/ESP32-assisted location is optional — GeoLinker already shows [GoFare_tracker] from the cloud.
  bool _optionalLocationLoading = true;
  String? _optionalLocationNote;
  bool _isTracking = false;
  List<Map<String, dynamic>> _allUsers = [];

  @override
  void initState() {
    super.initState();
    _locationService = SupabaseLocationService();
    _loadAllUsers();
    _initializeOptionalLocation();
  }

  Future<void> _initializeOptionalLocation() async {
    setState(() {
      _optionalLocationLoading = true;
      _optionalLocationNote = null;
    });

    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        final requestPermission = await Geolocator.requestPermission();
        if (requestPermission == LocationPermission.denied) {
          setState(() {
            _optionalLocationNote =
                'Location permission off — map still shows ${GeoLinkerConfig.defaultTrackerDeviceId} from GeoLinker.';
            _optionalLocationLoading = false;
          });
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        setState(() {
          _optionalLocationNote =
              'Location blocked in settings — open GeoLinker map uses your tracker device only.';
          _optionalLocationLoading = false;
        });
        return;
      }

      print('🛰️ Attempting optional phone/ESP32 location for map extras...');
      final position = await _locationService.getCurrentLocation();

      if (position != null) {
        print(
            '📍 Optional map center: ${position.latitude}, ${position.longitude}');
      } else {
        print('ℹ️ No optional location — GeoLinker URL still shows cloud tracker.');
      }

      if (mounted) {
        setState(() {
          _currentPosition = position;
          _optionalLocationLoading = false;
        });
      }

      await _loadAllUsers();
    } catch (e) {
      print('❌ Optional location error (map still works): $e');
      if (mounted) {
        setState(() {
          _optionalLocationNote =
              'Could not read this device location. Live tracker: ${GeoLinkerConfig.defaultTrackerDeviceId}.';
          _optionalLocationLoading = false;
        });
      }
    }
  }

  Future<void> _loadAllUsers() async {
    try {
      final users = await _locationService.getAllUsersLocations();
      setState(() {
        _allUsers = users;
      });
    } catch (e) {
      print('Error loading users: $e');
    }
  }

  Future<void> _startLocationTracking() async {
    try {
      await _locationService.startLocationTracking(widget.userId);
      setState(() {
        _isTracking = true;
      });

      // Show success message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Location tracking started'),
            backgroundColor: AppColors.successGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to start tracking: ${e.toString()}'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _stopLocationTracking() async {
    try {
      await _locationService.stopLocationTracking(widget.userId);
      setState(() {
        _isTracking = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Location tracking stopped'),
            backgroundColor: AppColors.warningOrange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to stop tracking: ${e.toString()}'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  String _buildGeoLinkerUrl() {
    final base = Uri.parse(GeoLinkerConfig.getWebAppUrlWithAuthNoTrail());
    final q = Map<String, String>.from(base.queryParameters);
    if (_currentPosition != null) {
      q['lat'] = '${_currentPosition!.latitude}';
      q['lng'] = '${_currentPosition!.longitude}';
    }
    var url = base.replace(queryParameters: q).toString();

    for (final user in _allUsers) {
      if (user['latitude'] != null && user['longitude'] != null) {
        final userLat = user['latitude'];
        final userLng = user['longitude'];
        url += '&markers=$userLat,$userLng';
      }
    }

    print(
        '🗺️ GeoLinker URL with API key (trail disabled, GoFare_tracker): $url');
    return url;
  }

  Future<void> _openGeoLinkerAccountDashboard() async {
    final uri = Uri.parse(GeoLinkerConfig.overviewDashboardUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not open ${GeoLinkerConfig.overviewDashboardUrl}'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.directions_bus, size: 22),
                SizedBox(width: 8),
                Text('Vehicle Tracking'),
              ],
            ),
            Text(
              GeoLinkerConfig.defaultTrackerDeviceId,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Colors.white.withOpacity(0.9),
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.deepBlue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: _openGeoLinkerAccountDashboard,
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: 'Circuit Digest account & My Trackers',
          ),
          IconButton(
            onPressed:
                _isTracking ? _stopLocationTracking : _startLocationTracking,
            icon: Icon(_isTracking ? Icons.location_off : Icons.location_on),
            tooltip: _isTracking ? 'Stop Supabase tracking' : 'Start Supabase tracking',
          ),
          IconButton(
            onPressed: _loadAllUsers,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh user markers',
          ),
        ],
      ),
      body: _buildBody(),
      floatingActionButton: _buildFloatingActionButton(),
    );
  }

  Widget _buildBody() {
    final geolinkerUrl = _buildGeoLinkerUrl();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_optionalLocationLoading)
          const LinearProgressIndicator(
            minHeight: 3,
            color: AppColors.deepBlue,
          ),
        if (_optionalLocationNote != null && !_optionalLocationLoading)
          Material(
            color: AppColors.deepBlue.withOpacity(0.08),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.info_outline,
                      size: 20, color: AppColors.deepBlue.withOpacity(0.8)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _optionalLocationNote!,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.deepBlue.withOpacity(0.95),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _initializeOptionalLocation,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: GeoLinkerWebView(
            key: ValueKey(geolinkerUrl),
            initialUrl: geolinkerUrl,
            enableLocationServices: true,
            hideAppBar: true,
            onPageFinished: (url) {
              print('Map loaded: $url');
            },
            onPageError: (error) {
              print('Map error: $error');
            },
          ),
        ),
      ],
    );
  }

  Widget? _buildFloatingActionButton() {
    if (_currentPosition == null) return null;

    return FloatingActionButton(
      onPressed: () {
        // Center map on current location
        // This would require updating the WebView URL
        _loadAllUsers();
      },
      backgroundColor: AppColors.deepBlue,
      child: const Icon(Icons.my_location, color: Colors.white),
    );
  }
}
