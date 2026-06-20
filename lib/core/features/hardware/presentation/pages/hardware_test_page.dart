import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:async';
import 'package:go_fare/core/theme/app_theme.dart';
import 'package:go_fare/core/features/hardware/presentation/pages/esp32_connection_test.dart';
import 'package:go_fare/core/features/hardware/presentation/pages/esp32_ip_diagnostic.dart';
import 'package:go_fare/core/features/hardware/presentation/pages/network_connectivity_test.dart';

class HardwareTestPage extends StatefulWidget {
  const HardwareTestPage({super.key});

  @override
  State<HardwareTestPage> createState() => _HardwareTestPageState();
}

class _HardwareTestPageState extends State<HardwareTestPage> {
  String _testResult = 'Ready to test...';
  bool _isTesting = false;
  String _esp32IP = '192.168.1.100';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hardware Test'),
        backgroundColor: AppColors.deepBlue,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'ESP32 Connection Test',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),

            // ESP32 Connection Test Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ESP32ConnectionTest(),
                    ),
                  );
                },
                icon: const Icon(Icons.wifi),
                label: const Text('Test ESP32 GPS & RFID Connection'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.deepBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),

            const SizedBox(height: 12),

            // ESP32 IP Diagnostic Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ESP32IPDiagnostic(),
                    ),
                  );
                },
                icon: const Icon(Icons.help),
                label: const Text('Find ESP32 IP Address'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.warningOrange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Network Connectivity Test Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const NetworkConnectivityTest(),
                    ),
                  );
                },
                icon: const Icon(Icons.network_check),
                label: const Text('Test Network Connectivity'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.errorRed,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),

            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 16),

            const Text(
              'Manual IP Test',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            TextField(
              decoration: const InputDecoration(
                labelText: 'ESP32 IP Address',
                border: OutlineInputBorder(),
                hintText: '192.168.1.100',
                helperText: 'Enter only the IP address (e.g., 192.168.167.66)',
              ),
              onChanged: (value) {
                setState(() {
                  // Remove any port numbers if user accidentally included them
                  _esp32IP = value.split(':').first;
                });
              },
            ),
            const SizedBox(height: 16),

            // Test Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isTesting ? null : _testConnection,
                child: _isTesting
                    ? const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 8),
                          Text('Testing...'),
                        ],
                      )
                    : const Text('Test ESP32 Connection'),
              ),
            ),
            const SizedBox(height: 16),

            // Results
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey[300]!),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Test Results:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _testResult,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Instructions
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Instructions:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 8),
                    Text('1. Make sure ESP32 is connected to WiFi'),
                    Text('2. Check Serial Monitor for ESP32 IP address'),
                    Text('3. Enter the correct IP address above'),
                    Text('4. Click "Test ESP32 Connection"'),
                    Text(
                        '5. If successful, place an RFID card near the reader'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _testConnection() async {
    setState(() {
      _isTesting = true;
      _testResult = 'Testing connection...\n';
    });

    try {
      // First, test basic connectivity
      _testResult += 'Step 1: Testing basic connectivity to $_esp32IP\n';
      _testResult += 'ESP32 IP: $_esp32IP\n';
      _testResult += 'Port: 8080\n';

      // Test RFID endpoint
      final rfidUrl = 'http://$_esp32IP:8080/rfid';
      _testResult += 'Step 2: Testing RFID endpoint: $rfidUrl\n';
      _testResult += 'Attempting connection...\n';

      // Add more detailed error handling
      _testResult += 'Timeout: 10 seconds\n';

      final rfidResponse = await http
          .get(
            Uri.parse(rfidUrl),
          )
          .timeout(const Duration(seconds: 10));

      _testResult += 'RFID Response Status: ${rfidResponse.statusCode}\n';
      _testResult += 'RFID Response Body: ${rfidResponse.body}\n\n';

      // Test GPS endpoint
      final gpsUrl = 'http://$_esp32IP:8080/gps';
      _testResult += 'Testing GPS endpoint: $gpsUrl\n';

      final gpsResponse = await http
          .get(
            Uri.parse(gpsUrl),
          )
          .timeout(const Duration(seconds: 5));

      _testResult += 'GPS Response Status: ${gpsResponse.statusCode}\n';
      _testResult += 'GPS Response Body: ${gpsResponse.body}\n\n';

      if (rfidResponse.statusCode == 200 && gpsResponse.statusCode == 200) {
        _testResult += '✅ SUCCESS: ESP32 is connected and responding!\n';
        _testResult += 'You can now use the Hardware Integration page.';
      } else {
        _testResult += '❌ ERROR: ESP32 responded with error codes';
      }
    } catch (e) {
      _testResult += '❌ ERROR: Could not connect to ESP32\n';
      _testResult += 'Error Type: ${e.runtimeType}\n';
      _testResult += 'Error Details: $e\n\n';

      // Specific error analysis
      if (e.toString().contains('Failed to fetch')) {
        _testResult += '🔍 ANALYSIS: Network connectivity issue\n';
        _testResult += 'This usually means:\n';
        _testResult += '• ESP32 is not connected to WiFi\n';
        _testResult += '• ESP32 web server is not running\n';
        _testResult += '• Wrong IP address\n';
        _testResult +=
            '• Different network (ESP32 and phone on different WiFi)\n\n';
      } else if (e.toString().contains('timeout')) {
        _testResult += '🔍 ANALYSIS: Connection timeout\n';
        _testResult += 'ESP32 might be unreachable or slow to respond\n\n';
      } else {
        _testResult += '🔍 ANALYSIS: Unknown error\n';
      }

      _testResult += '📋 TROUBLESHOOTING STEPS:\n';
      _testResult +=
          '1. Check ESP32 Serial Monitor for "Web server started on port 8080"\n';
      _testResult += '2. Test in web browser: http://$_esp32IP:8080/rfid\n';
      _testResult += '3. Verify both devices are on same WiFi network\n';
      _testResult += '4. Check ESP32 IP address in Serial Monitor\n';
      _testResult += '5. Restart ESP32 if needed';
    }

    setState(() {
      _isTesting = false;
    });
  }
}
