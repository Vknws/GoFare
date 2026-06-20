import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_fare/core/theme/app_theme.dart';
import 'package:go_fare/core/features/hardware/presentation/widgets/geolinker_gps_display.dart';
import 'package:go_fare/core/features/hardware/data/services/gps_tracking_service.dart';
import 'package:go_fare/core/features/hardware/data/services/rfid_service.dart';
import 'package:go_fare/core/features/hardware/domain/entities/vehicle_tracking.dart';
import 'package:go_fare/core/features/hardware/domain/entities/card_tap_event.dart';
import 'package:go_fare/core/features/hardware/domain/entities/rfid_card.dart';

class HardwareIntegrationPage extends StatefulWidget {
  const HardwareIntegrationPage({super.key});

  @override
  State<HardwareIntegrationPage> createState() =>
      _HardwareIntegrationPageState();
}

class _HardwareIntegrationPageState extends State<HardwareIntegrationPage>
    with TickerProviderStateMixin {
  final GPSTrackingService _gpsService = GPSTrackingService();
  final RFIDService _rfidService = RFIDService();

  late TabController _tabController;

  List<VehicleTracking> _vehicles = [];
  List<CardTapEvent> _recentTaps = [];
  List<RFIDCard> _registeredCards = [];

  String? _selectedVehicleId;
  bool _isGpsTracking = false;
  bool _isRfidPolling = false;
  String _statusMessage = 'Hardware integration ready';

  StreamSubscription<CardTapEvent>? _tapEventSubscription;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _initializeHardware();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _tapEventSubscription?.cancel();
    _gpsService.dispose();
    _rfidService.dispose();
    super.dispose();
  }

  Future<void> _initializeHardware() async {
    try {
      setState(() => _statusMessage = 'Initializing hardware...');

      // Start RFID polling
      final rfidStarted = await _rfidService.startRFIDPolling();
      if (rfidStarted) {
        setState(() => _isRfidPolling = true);
        _statusMessage = 'RFID polling started';
      }

      // Listen to tap events
      _tapEventSubscription = _rfidService.tapEventStream.listen((event) {
        setState(() {
          _recentTaps.insert(0, event);
          if (_recentTaps.length > 50) {
            _recentTaps = _recentTaps.take(50).toList();
          }
        });
      });

      // Load registered cards
      _registeredCards = _rfidService.getAllCards();

      // Load vehicles
      await _loadVehicles();

      setState(() => _statusMessage = 'Hardware integration ready');
    } catch (e) {
      setState(() => _statusMessage = 'Hardware initialization failed: $e');
    }
  }

  Future<void> _loadVehicles() async {
    try {
      final vehicles = await _gpsService.getActiveVehicleLocations();
      setState(() => _vehicles = vehicles);
    } catch (e) {
      print('Error loading vehicles: $e');
    }
  }

  Future<void> _startGpsTracking() async {
    if (_selectedVehicleId == null) {
      _showSnackBar('Please select a vehicle first', isError: true);
      return;
    }

    try {
      setState(() => _statusMessage = 'Starting GPS tracking...');

      final vehicle = _vehicles.firstWhere(
        (v) => v.vehicleId == _selectedVehicleId,
      );

      final started = await _gpsService.initializeVehicleTracking(
        vehicleId: vehicle.vehicleId,
        vehicleNumber: vehicle.vehicleNumber,
        driverName: vehicle.driverName,
      );

      if (started) {
        setState(() => _isGpsTracking = true);
        _statusMessage = 'GPS tracking started for ${vehicle.vehicleNumber}';
        _showSnackBar('GPS tracking started', isError: false);
      } else {
        _statusMessage = 'Failed to start GPS tracking';
        _showSnackBar('Failed to start GPS tracking', isError: true);
      }
    } catch (e) {
      setState(() => _statusMessage = 'GPS tracking error: $e');
      _showSnackBar('GPS tracking error: $e', isError: true);
    }
  }

  Future<void> _stopGpsTracking() async {
    if (_selectedVehicleId == null) return;

    try {
      await _gpsService.stopVehicleTracking(_selectedVehicleId!);
      setState(() {
        _isGpsTracking = false;
        _statusMessage = 'GPS tracking stopped';
      });
      _showSnackBar('GPS tracking stopped', isError: false);
    } catch (e) {
      _showSnackBar('Error stopping GPS tracking: $e', isError: true);
    }
  }

  void _showSnackBar(String message, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : AppColors.freshGreen,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hardware Integration'),
        backgroundColor: AppColors.deepBlue,
        foregroundColor: Colors.white,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(icon: Icon(Icons.map), text: 'GPS Tracking'),
            Tab(icon: Icon(Icons.credit_card), text: 'RFID Cards'),
            Tab(icon: Icon(Icons.touch_app), text: 'Recent Taps'),
          ],
        ),
      ),
      body: Column(
        children: [
          // Status bar
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            color: AppColors.coolGray.withOpacity(0.1),
            child: Row(
              children: [
                Icon(
                  _isGpsTracking ? Icons.gps_fixed : Icons.gps_off,
                  color: _isGpsTracking
                      ? AppColors.freshGreen
                      : AppColors.coolGray,
                ),
                const SizedBox(width: 8),
                Icon(
                  _isRfidPolling ? Icons.credit_card : Icons.credit_card_off,
                  color: _isRfidPolling
                      ? AppColors.freshGreen
                      : AppColors.coolGray,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    _statusMessage,
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
              ],
            ),
          ),

          // Tab content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildGpsTrackingTab(),
                _buildRfidCardsTab(),
                _buildRecentTapsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGpsTrackingTab() {
    return Column(
      children: [
        // Vehicle selection
        Container(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Select Vehicle',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _selectedVehicleId,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'Choose a vehicle',
                ),
                items: _vehicles.map((vehicle) {
                  return DropdownMenuItem(
                    value: vehicle.vehicleId,
                    child: Text(
                        '${vehicle.vehicleNumber} - ${vehicle.driverName}'),
                  );
                }).toList(),
                onChanged: (value) {
                  setState(() => _selectedVehicleId = value);
                },
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  ElevatedButton(
                    onPressed:
                        _isGpsTracking ? _stopGpsTracking : _startGpsTracking,
                    style: ElevatedButton.styleFrom(
                      backgroundColor:
                          _isGpsTracking ? Colors.red : AppColors.freshGreen,
                    ),
                    child: Text(
                        _isGpsTracking ? 'Stop Tracking' : 'Start Tracking'),
                  ),
                  const SizedBox(width: 16),
                  ElevatedButton(
                    onPressed: _loadVehicles,
                    child: const Text('Refresh Vehicles'),
                  ),
                ],
              ),
            ],
          ),
        ),

        // GPS Display
        Expanded(
          child: GeoLinkerGPSDisplay(
            selectedVehicleId: _selectedVehicleId,
            onVehicleSelected: (vehicleId) {
              setState(() => _selectedVehicleId = vehicleId);
            },
            showAllVehicles: true,
            showRouteHistory: true,
          ),
        ),
      ],
    );
  }

  Widget _buildRfidCardsTab() {
    return Column(
      children: [
        // Add card button
        Container(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              ElevatedButton.icon(
                onPressed: _showAddCardDialog,
                icon: const Icon(Icons.add),
                label: const Text('Add Card'),
              ),
              const SizedBox(width: 16),
              ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _registeredCards = _rfidService.getAllCards();
                  });
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh'),
              ),
            ],
          ),
        ),

        // Cards list
        Expanded(
          child: _registeredCards.isEmpty
              ? const Center(
                  child: Text(
                    'No registered cards found',
                    style: TextStyle(fontSize: 16, color: AppColors.coolGray),
                  ),
                )
              : ListView.builder(
                  itemCount: _registeredCards.length,
                  itemBuilder: (context, index) {
                    final card = _registeredCards[index];
                    return _buildCardItem(card);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildRecentTapsTab() {
    return Column(
      children: [
        // Clear taps button
        Container(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              ElevatedButton.icon(
                onPressed: () {
                  setState(() => _recentTaps.clear());
                },
                icon: const Icon(Icons.clear_all),
                label: const Text('Clear All'),
              ),
              const SizedBox(width: 16),
              Text('${_recentTaps.length} recent taps'),
            ],
          ),
        ),

        // Taps list
        Expanded(
          child: _recentTaps.isEmpty
              ? const Center(
                  child: Text(
                    'No recent taps',
                    style: TextStyle(fontSize: 16, color: AppColors.coolGray),
                  ),
                )
              : ListView.builder(
                  itemCount: _recentTaps.length,
                  itemBuilder: (context, index) {
                    final tap = _recentTaps[index];
                    return _buildTapItem(tap);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCardItem(RFIDCard card) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: _getCardColor(card.cardTypeColor),
          child: Text(
            card.cardTypeIcon,
            style: const TextStyle(fontSize: 20),
          ),
        ),
        title: Text(card.passengerDisplayName),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${card.cardTypeDisplay} - ${card.maskedId}'),
            Text('Last used: ${card.formattedLastUsed}'),
          ],
        ),
        trailing: Icon(
          card.isActive ? Icons.check_circle : Icons.cancel,
          color: card.isActive ? AppColors.freshGreen : Colors.red,
        ),
        onTap: () => _showCardDetails(card),
      ),
    );
  }

  Widget _buildTapItem(CardTapEvent tap) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: _getTapColor(tap.tapTypeColor),
          child: Text(
            tap.tapTypeIcon,
            style: const TextStyle(fontSize: 20),
          ),
        ),
        title: Text('Card ${tap.cardId}'),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tap.eventSummary),
            Text('Location: ${tap.locationDisplay}'),
          ],
        ),
        trailing: Text(
          tap.formattedTimestamp,
          style: const TextStyle(fontSize: 12, color: AppColors.coolGray),
        ),
      ),
    );
  }

  Color _getCardColor(String colorName) {
    switch (colorName.toLowerCase()) {
      case 'blue':
        return Colors.blue;
      case 'green':
        return Colors.green;
      case 'gray':
        return Colors.grey;
      case 'purple':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  Color _getTapColor(String colorName) {
    switch (colorName.toLowerCase()) {
      case 'green':
        return Colors.green;
      case 'red':
        return Colors.red;
      case 'blue':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }

  void _showAddCardDialog() {
    showDialog(
      context: context,
      builder: (context) => _AddCardDialog(
        onCardAdded: (card) {
          setState(() {
            _registeredCards = _rfidService.getAllCards();
          });
        },
      ),
    );
  }

  void _showCardDetails(RFIDCard card) {
    showDialog(
      context: context,
      builder: (context) => _CardDetailsDialog(card: card),
    );
  }
}

class _AddCardDialog extends StatefulWidget {
  final Function(RFIDCard) onCardAdded;

  const _AddCardDialog({required this.onCardAdded});

  @override
  State<_AddCardDialog> createState() => _AddCardDialogState();
}

class _AddCardDialogState extends State<_AddCardDialog> {
  final _formKey = GlobalKey<FormState>();
  final _cardIdController = TextEditingController();
  final _passengerIdController = TextEditingController();
  final _passengerNameController = TextEditingController();
  String _selectedCardType = 'regular';
  bool _isLoading = false;

  @override
  void dispose() {
    _cardIdController.dispose();
    _passengerIdController.dispose();
    _passengerNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add RFID Card'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _cardIdController,
              decoration: const InputDecoration(
                labelText: 'Card ID',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Please enter card ID';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _selectedCardType,
              decoration: const InputDecoration(
                labelText: 'Card Type',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'student', child: Text('Student Card')),
                DropdownMenuItem(
                    value: 'senior', child: Text('Senior Citizen Card')),
                DropdownMenuItem(value: 'regular', child: Text('Regular Card')),
                DropdownMenuItem(
                    value: 'employee', child: Text('Employee Card')),
              ],
              onChanged: (value) {
                setState(() => _selectedCardType = value!);
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _passengerIdController,
              decoration: const InputDecoration(
                labelText: 'Passenger ID',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _passengerNameController,
              decoration: const InputDecoration(
                labelText: 'Passenger Name',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isLoading ? null : _addCard,
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Add Card'),
        ),
      ],
    );
  }

  Future<void> _addCard() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final rfidService = RFIDService();
      final success = await rfidService.registerCard(
        cardId: _cardIdController.text,
        cardType: _selectedCardType,
        passengerId: _passengerIdController.text,
        passengerName: _passengerNameController.text,
      );

      if (success) {
        widget.onCardAdded(RFIDCard(
          id: _cardIdController.text,
          cardType: _selectedCardType,
          passengerId: _passengerIdController.text,
          passengerName: _passengerNameController.text,
          isActive: true,
          registeredAt: DateTime.now(),
          lastUsed: DateTime.now(),
        ));
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Card added successfully'),
            backgroundColor: AppColors.freshGreen,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to add card'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() => _isLoading = false);
    }
  }
}

class _CardDetailsDialog extends StatelessWidget {
  final RFIDCard card;

  const _CardDetailsDialog({required this.card});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Card Details - ${card.maskedId}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildDetailRow('Card Type', card.cardTypeDisplay),
          _buildDetailRow('Card ID', card.fullId),
          _buildDetailRow('Passenger', card.passengerDisplayName),
          _buildDetailRow('Status', card.isActive ? 'Active' : 'Inactive'),
          _buildDetailRow('Registered', card.formattedRegisteredAt),
          _buildDetailRow('Last Used', card.formattedLastUsed),
          _buildDetailRow('Recently Used', card.isRecentlyUsed ? 'Yes' : 'No'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
