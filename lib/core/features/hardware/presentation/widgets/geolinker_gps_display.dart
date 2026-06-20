import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_fare/core/theme/app_theme.dart';
import 'package:go_fare/core/features/hardware/domain/entities/gps_location.dart';
import 'package:go_fare/core/features/hardware/domain/entities/vehicle_tracking.dart';
import 'package:go_fare/core/features/hardware/data/services/gps_tracking_service.dart';

class GeoLinkerGPSDisplay extends StatefulWidget {
  final String? selectedVehicleId;
  final Function(String)? onVehicleSelected;
  final bool showAllVehicles;
  final bool showRouteHistory;

  const GeoLinkerGPSDisplay({
    super.key,
    this.selectedVehicleId,
    this.onVehicleSelected,
    this.showAllVehicles = true,
    this.showRouteHistory = false,
  });

  @override
  State<GeoLinkerGPSDisplay> createState() => _GeoLinkerGPSDisplayState();
}

class _GeoLinkerGPSDisplayState extends State<GeoLinkerGPSDisplay> {
  final GPSTrackingService _gpsService = GPSTrackingService();

  List<VehicleTracking> _vehicles = [];
  List<GPSLocation> _routeHistory = [];

  bool _isLoading = true;
  String? _errorMessage;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _initializeGPS();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _gpsService.dispose();
    super.dispose();
  }

  Future<void> _initializeGPS() async {
    try {
      setState(() => _isLoading = true);

      // Load active vehicles
      await _loadActiveVehicles();

      // If showing route history for selected vehicle
      if (widget.selectedVehicleId != null && widget.showRouteHistory) {
        await _loadRouteHistory(widget.selectedVehicleId!);
      }

      // Start auto-refresh timer
      _startAutoRefresh();

      setState(() => _isLoading = false);
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to initialize GPS tracking: $e';
        _isLoading = false;
      });
    }
  }

  void _startAutoRefresh() {
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      _loadActiveVehicles();
    });
  }

  Future<void> _loadActiveVehicles() async {
    try {
      final vehicles = await _gpsService.getActiveVehicleLocations();
      setState(() => _vehicles = vehicles);
    } catch (e) {
      print('Error loading vehicles: $e');
    }
  }

  Future<void> _loadRouteHistory(String vehicleId) async {
    try {
      final endTime = DateTime.now();
      final startTime = endTime.subtract(const Duration(hours: 24));

      final history = await _gpsService.getVehicleTrackingHistory(
        vehicleId: vehicleId,
        startTime: startTime,
        endTime: endTime,
      );

      setState(() => _routeHistory = history);
    } catch (e) {
      print('Error loading route history: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Loading GPS tracking data from GeoLinker...'),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: AppColors.coolGray,
            ),
            const SizedBox(height: 16),
            Text(
              _errorMessage!,
              style: const TextStyle(
                fontSize: 16,
                color: AppColors.coolGray,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _initializeGPS,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    return _buildGeoLinkerGPSDisplay();
  }

  Widget _buildGeoLinkerGPSDisplay() {
    return Column(
      children: [
        // Header with GPS status
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.deepBlue.withOpacity(0.1),
            border: Border(
              bottom: BorderSide(color: AppColors.coolGray.withOpacity(0.3)),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.gps_fixed, color: AppColors.deepBlue),
              const SizedBox(width: 8),
              const Text(
                'GPS Tracking via CircuitDigest GeoLinker',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.deepBlue,
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: _initializeGPS,
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh GPS Data',
              ),
            ],
          ),
        ),

        // GPS Status Info
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.blue.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.blue),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'GPS Tracking Status',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 8),
              Text('Active Vehicles: ${_vehicles.length}'),
              Text('Selected Vehicle: ${widget.selectedVehicleId ?? 'None'}'),
              Text('Data Source: CircuitDigest GeoLinker'),
              Text('API Key: UwDdFCK48j6V'),
              const SizedBox(height: 8),
              const Text(
                'Features:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const Text('• Real-time GPS tracking'),
              const Text('• Historical route data'),
              const Text('• Vehicle status monitoring'),
              const Text('• Auto-refresh every 10 seconds'),
            ],
          ),
        ),

        // Vehicle list
        if (_vehicles.isNotEmpty)
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _vehicles.length,
              itemBuilder: (context, index) {
                final vehicle = _vehicles[index];
                final isSelected =
                    vehicle.vehicleId == widget.selectedVehicleId;
                return _buildVehicleCard(vehicle, isSelected);
              },
            ),
          )
        else
          Expanded(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.directions_bus,
                    size: 64,
                    color: AppColors.coolGray,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'No vehicles found',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.coolGray,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'GPS tracking data will appear here\nwhen vehicles are active',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.coolGray,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _initializeGPS,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Refresh Data'),
                  ),
                ],
              ),
            ),
          ),

        // Route history for selected vehicle
        if (widget.selectedVehicleId != null && _routeHistory.isNotEmpty)
          Container(
            height: 200,
            margin: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.grey[300]!),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(Icons.route, color: AppColors.deepBlue),
                      const SizedBox(width: 8),
                      const Text(
                        'Route History (Last 24 Hours)',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () async {
                          if (widget.selectedVehicleId != null) {
                            await _loadRouteHistory(widget.selectedVehicleId!);
                          }
                        },
                        child: const Text('Refresh'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: _routeHistory.length,
                    itemBuilder: (context, index) {
                      final location = _routeHistory[index];
                      return _buildRouteHistoryItem(location);
                    },
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildVehicleCard(VehicleTracking vehicle, bool isSelected) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: isSelected ? 4 : 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: isSelected ? AppColors.deepBlue : Colors.grey[300]!,
          width: isSelected ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: () => widget.onVehicleSelected?.call(vehicle.vehicleId),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.directions_bus,
                    color: isSelected ? AppColors.deepBlue : AppColors.coolGray,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      vehicle.vehicleNumber,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isSelected
                            ? AppColors.deepBlue
                            : AppColors.darkGray,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: _getStatusColor(vehicle.status).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border:
                          Border.all(color: _getStatusColor(vehicle.status)),
                    ),
                    child: Text(
                      vehicle.status.toUpperCase(),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: _getStatusColor(vehicle.status),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Driver: ${vehicle.driverName}',
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.coolGray,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Location: ${vehicle.currentLocation.latitude.toStringAsFixed(6)}, ${vehicle.currentLocation.longitude.toStringAsFixed(6)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.coolGray,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Last Update: ${vehicle.formattedLastUpdate}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.coolGray,
                ),
              ),
              if (vehicle.currentLocation.speed > 0) ...[
                const SizedBox(height: 4),
                Text(
                  'Speed: ${vehicle.currentLocation.speed.toStringAsFixed(1)} km/h',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.coolGray,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRouteHistoryItem(GPSLocation location) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            Icons.location_on,
            size: 16,
            color: AppColors.deepBlue,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${location.latitude.toStringAsFixed(6)}, ${location.longitude.toStringAsFixed(6)}',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          Text(
            '${location.timestamp.hour.toString().padLeft(2, '0')}:${location.timestamp.minute.toString().padLeft(2, '0')}',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.coolGray,
            ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'online':
        return AppColors.freshGreen;
      case 'offline':
        return AppColors.errorRed;
      case 'maintenance':
        return AppColors.warmYellow;
      default:
        return AppColors.coolGray;
    }
  }
}
