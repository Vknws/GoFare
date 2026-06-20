import 'package:flutter/material.dart';
import 'package:go_fare/core/theme/app_theme.dart';
import 'dart:io';

/// Simple network connectivity test for ESP32
class NetworkConnectivityTest extends StatefulWidget {
  const NetworkConnectivityTest({super.key});

  @override
  State<NetworkConnectivityTest> createState() =>
      _NetworkConnectivityTestState();
}

class _NetworkConnectivityTestState extends State<NetworkConnectivityTest> {
  bool _isTesting = false;
  String _testResults = '';
  final List<String> _testIPs = [
    '192.168.167.66', // Your actual ESP32 IP
    '192.168.4.1', // Default ESP32 hotspot
    '192.168.1.1', // Common router
    '192.168.0.1', // Alternative router
    '8.8.8.8', // Google DNS (internet test)
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Network Connectivity Test'),
        backgroundColor: AppColors.deepBlue,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Test Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isTesting ? null : _runConnectivityTest,
                icon: const Icon(Icons.network_check),
                label: const Text('Test Network Connectivity'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.deepBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Test Results
            if (_testResults.isNotEmpty) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Test Results:',
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _testResults,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontFamily: 'monospace',
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 20),

            // Instructions
            Card(
              color: AppColors.warningOrange.withOpacity(0.1),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.warning,
                          color: AppColors.warningOrange,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Troubleshooting Steps:',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.warningOrange,
                                  ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('1. Make sure ESP32 is powered on'),
                    Text('2. Check ESP32 serial monitor for IP address'),
                    Text('3. Connect phone to ESP32Hotspot WiFi'),
                    Text('4. Verify WiFi connection is active'),
                    Text('5. Check if ESP32 web server is running'),
                    Text('6. Try restarting ESP32 if needed'),
                  ],
                ),
              ),
            ),

            const Spacer(),

            // ESP32 Status Check
            Card(
              color: AppColors.successGreen.withOpacity(0.1),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.info,
                          color: AppColors.successGreen,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'ESP32 Status Check:',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.successGreen,
                                  ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('Look for these messages in ESP32 Serial Monitor:'),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'WiFi connected!\nIP address: 192.168.4.1\nWeb server started on port 8080\nGoFare Hardware Integration Ready!',
                        style: TextStyle(
                          color: Colors.green,
                          fontFamily: 'monospace',
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _runConnectivityTest() async {
    setState(() {
      _isTesting = true;
      _testResults = 'Testing network connectivity...\n\n';
    });

    String results = '';

    for (final ip in _testIPs) {
      try {
        results += 'Testing $ip... ';

        // Try to connect to the IP
        final socket =
            await Socket.connect(ip, 8080, timeout: Duration(seconds: 3));
        socket.destroy();
        results += '✅ CONNECTED\n';
      } catch (e) {
        if (ip == '8.8.8.8') {
          // For internet test, try port 53 (DNS)
          try {
            final socket =
                await Socket.connect(ip, 53, timeout: Duration(seconds: 3));
            socket.destroy();
            results += '✅ INTERNET OK\n';
          } catch (e) {
            results += '❌ NO INTERNET\n';
          }
        } else {
          results += '❌ TIMEOUT\n';
        }
      }
    }

    results += '\n';

    // Add diagnosis
    if (results.contains('✅ CONNECTED')) {
      results += '✅ ESP32 is reachable!\n';
      results += 'Check ESP32 web server endpoints:\n';
      results += '• http://192.168.4.1:8080/gps\n';
      results += '• http://192.168.4.1:8080/rfid\n';
    } else if (results.contains('✅ INTERNET OK')) {
      results += '⚠️ Internet works but ESP32 not reachable\n';
      results += 'Possible issues:\n';
      results += '• ESP32 not powered on\n';
      results += '• ESP32 not creating hotspot\n';
      results += '• Phone not connected to ESP32Hotspot\n';
      results += '• ESP32 web server not running\n';
    } else {
      results += '❌ No network connectivity\n';
      results += 'Check WiFi connection and ESP32 status\n';
    }

    setState(() {
      _testResults = results;
      _isTesting = false;
    });
  }
}
