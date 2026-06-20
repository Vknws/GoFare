import 'package:flutter/material.dart';
import 'package:go_fare/core/theme/app_theme.dart';

/// Simple diagnostic tool to help find ESP32 IP address
class ESP32IPDiagnostic extends StatefulWidget {
  const ESP32IPDiagnostic({super.key});

  @override
  State<ESP32IPDiagnostic> createState() => _ESP32IPDiagnosticState();
}

class _ESP32IPDiagnosticState extends State<ESP32IPDiagnostic> {
  final List<String> _diagnosticSteps = [
    '1. Power on your ESP32 device',
    '2. Wait for ESP32 to create WiFi hotspot',
    '3. On your phone, go to WiFi settings',
    '4. Look for WiFi network: "ESP32Hotspot"',
    '5. Connect to ESP32Hotspot',
    '6. Password: (see ESP32_HOTSPOT_PASSWORD in .env / esp32_go_fare.ino)',
    '7. Once connected, check your phone\'s WiFi settings',
    '8. Look for "Gateway" or "Router" IP address',
    '9. This should be your ESP32 IP (usually 192.168.4.1)',
    '10. Update the IP in esp32_config.dart if different',
  ];

  final List<String> _commonIPs = [
    '192.168.4.1', // Default ESP32 hotspot
    '192.168.1.1', // Common router
    '192.168.0.1', // Alternative router
    '10.0.0.1', // Some configurations
    '172.20.10.1', // iPhone hotspot
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ESP32 IP Diagnostic'),
        backgroundColor: AppColors.deepBlue,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Instructions
            Card(
              color: AppColors.deepBlue.withOpacity(0.1),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'How to Find ESP32 IP Address:',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: AppColors.deepBlue,
                          ),
                    ),
                    const SizedBox(height: 12),
                    ..._diagnosticSteps.map((step) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            step,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        )),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Common IPs
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Common ESP32 IP Addresses:',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 12),
                    ..._commonIPs.map((ip) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Icon(
                                Icons.computer,
                                color: AppColors.deepBlue,
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                ip,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w500,
                                    ),
                              ),
                            ],
                          ),
                        )),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Configuration Help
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
                          Icons.settings,
                          color: AppColors.successGreen,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Configuration File:',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.successGreen,
                                  ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'File: lib/core/constants/esp32_config.dart',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontFamily: 'monospace',
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Change line 12:',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'static const String esp32BaseUrl = \'http://YOUR_IP:8080\';',
                        style: const TextStyle(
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

            const Spacer(),

            // Troubleshooting Tips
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
                          'Troubleshooting Tips:',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.warningOrange,
                                  ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('• Make sure ESP32 is powered on'),
                    Text('• Check ESP32 serial monitor for IP address'),
                    Text('• Try connecting to ESP32Hotspot WiFi first'),
                    Text('• Restart ESP32 if connection fails'),
                    Text('• Check ESP32 code is uploaded correctly'),
                    Text('• Verify NEO6MV2 GPS module is connected'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
