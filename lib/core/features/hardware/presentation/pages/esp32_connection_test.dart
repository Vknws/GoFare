import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:go_fare/core/theme/app_theme.dart';
import 'package:go_fare/core/constants/esp32_config.dart';

/// Widget to test ESP32 connectivity and display GPS/RFID status
class ESP32ConnectionTest extends StatefulWidget {
  const ESP32ConnectionTest({super.key});

  @override
  State<ESP32ConnectionTest> createState() => _ESP32ConnectionTestState();
}

class _ESP32ConnectionTestState extends State<ESP32ConnectionTest> {
  bool _isLoading = false;
  String _status = 'Not tested';
  Map<String, dynamic>? _gpsData;
  Map<String, dynamic>? _rfidData;
  String? _errorMessage;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ESP32 Connection Test'),
        backgroundColor: AppColors.deepBlue,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Connection Status
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.wifi,
                          color: _status.contains('Connected')
                              ? AppColors.successGreen
                              : AppColors.errorRed,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'ESP32 Status: $_status',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: _status.contains('Connected')
                                        ? AppColors.successGreen
                                        : AppColors.errorRed,
                                  ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'ESP32 URL: ${ESP32Config.esp32BaseUrl}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    Text(
                      'WiFi SSID: ${ESP32Config.esp32HotspotSSID}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Test Buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isLoading ? null : _testGPS,
                    icon: const Icon(Icons.satellite),
                    label: const Text('Test GPS'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.deepBlue,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isLoading ? null : _testRFID,
                    icon: const Icon(Icons.credit_card),
                    label: const Text('Test RFID'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.deepBlue,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // GPS Data Display
            if (_gpsData != null) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.satellite,
                            color: AppColors.successGreen,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'GPS Data (NEO6MV2)',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.successGreen,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_gpsData!['gps_available'] == true) ...[
                        Text('Latitude: ${_gpsData!['gps_data']['latitude']}'),
                        Text(
                            'Longitude: ${_gpsData!['gps_data']['longitude']}'),
                        Text('Speed: ${_gpsData!['gps_data']['speed']} km/h'),
                        Text(
                            'Satellites: ${_gpsData!['gps_data']['satellites']}'),
                        Text('Device: ${_gpsData!['gps_data']['device_id']}'),
                      ] else ...[
                        Text(
                          'No GPS fix available',
                          style: TextStyle(color: AppColors.warningOrange),
                        ),
                        Text('Message: ${_gpsData!['message']}'),
                      ],
                    ],
                  ),
                ),
              ),
            ],

            // RFID Data Display
            if (_rfidData != null) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.credit_card,
                            color: AppColors.deepBlue,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'RFID Data (RC522)',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.deepBlue,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_rfidData!['card_detected'] == true) ...[
                        Text('Card ID: ${_rfidData!['card_data']['card_id']}'),
                        Text(
                            'Tap Type: ${_rfidData!['card_data']['tap_type']}'),
                        Text(
                            'Location: ${_rfidData!['card_data']['location']}'),
                        Text('Reader: ${_rfidData!['card_data']['reader_id']}'),
                        Text(
                            'Timestamp: ${_rfidData!['card_data']['timestamp']}'),
                      ] else ...[
                        Text(
                          'No card detected',
                          style: TextStyle(color: AppColors.warningOrange),
                        ),
                        Text(
                            'Message: ${_rfidData!['message'] ?? 'No recent card read'}'),
                      ],
                    ],
                  ),
                ),
              ),
            ],

            // Error Message
            if (_errorMessage != null) ...[
              Card(
                color: AppColors.errorRed.withOpacity(0.1),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error,
                        color: AppColors.errorRed,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(color: AppColors.errorRed),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const Spacer(),

            // Instructions
            Card(
              color: AppColors.deepBlue.withOpacity(0.1),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Instructions:',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text('1. Make sure ESP32 is powered on'),
                    Text('2. Connect to WiFi: ${ESP32Config.esp32HotspotSSID}'),
                    Text('3. Password: ${ESP32Config.esp32HotspotPassword}'),
                    Text(
                        '4. Test GPS: Should show coordinates if NEO6MV2 has satellite fix'),
                    Text('5. Test RFID: Tap a card on RC522 reader'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _testGPS() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _gpsData = null;
    });

    // Try multiple IP addresses
    final urlsToTry = [
      ESP32Config.gpsUrl,
      ...ESP32Config.alternativeGpsUrls,
    ];

    String? lastError;

    for (int i = 0; i < urlsToTry.length; i++) {
      final url = urlsToTry[i];
      try {
        print(
            '🛰️ Testing GPS connection to ESP32... (Attempt ${i + 1}/${urlsToTry.length})');
        print('   URL: $url');

        final response = await http.get(
          Uri.parse(url),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
        ).timeout(Duration(seconds: ESP32Config.connectionTimeoutSeconds));

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          setState(() {
            _gpsData = data;
            _status =
                'Connected - GPS Tested (${url.split(':')[1].substring(2)})';
          });
          print('✅ GPS test successful: $data');
          return; // Success, exit the loop
        } else {
          lastError = 'GPS HTTP Error: ${response.statusCode}';
          print('❌ GPS test failed: ${response.statusCode}');
        }
      } catch (e) {
        lastError = 'GPS Connection Error: $e';
        print('❌ GPS test error: $e');
        print('   URL: $url');
      }

      // Small delay between attempts
      if (i < urlsToTry.length - 1) {
        await Future.delayed(Duration(milliseconds: 500));
      }
    }

    // If we get here, all attempts failed
    setState(() {
      _errorMessage =
          'All GPS connection attempts failed. Last error: $lastError\n\nTried URLs:\n${urlsToTry.map((url) => '• $url').join('\n')}';
      _status = 'Connection Failed';
    });

    setState(() {
      _isLoading = false;
    });
  }

  Future<void> _testRFID() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _rfidData = null;
    });

    // Try multiple IP addresses
    final urlsToTry = [
      ESP32Config.rfidUrl,
      ...ESP32Config.alternativeRfidUrls,
    ];

    String? lastError;

    for (int i = 0; i < urlsToTry.length; i++) {
      final url = urlsToTry[i];
      try {
        print(
            '💳 Testing RFID connection to ESP32... (Attempt ${i + 1}/${urlsToTry.length})');
        print('   URL: $url');

        final response = await http.get(
          Uri.parse(url),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
        ).timeout(Duration(seconds: ESP32Config.connectionTimeoutSeconds));

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          setState(() {
            _rfidData = data;
            _status =
                'Connected - RFID Tested (${url.split(':')[1].substring(2)})';
          });
          print('✅ RFID test successful: $data');
          return; // Success, exit the loop
        } else {
          lastError = 'RFID HTTP Error: ${response.statusCode}';
          print('❌ RFID test failed: ${response.statusCode}');
        }
      } catch (e) {
        lastError = 'RFID Connection Error: $e';
        print('❌ RFID test error: $e');
        print('   URL: $url');
      }

      // Small delay between attempts
      if (i < urlsToTry.length - 1) {
        await Future.delayed(Duration(milliseconds: 500));
      }
    }

    // If we get here, all attempts failed
    setState(() {
      _errorMessage =
          'All RFID connection attempts failed. Last error: $lastError\n\nTried URLs:\n${urlsToTry.map((url) => '• $url').join('\n')}';
      _status = 'Connection Failed';
    });

    setState(() {
      _isLoading = false;
    });
  }
}
