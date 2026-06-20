import 'package:flutter/material.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

/// Test widget to verify WebView platform initialization
class WebViewPlatformTest extends StatelessWidget {
  const WebViewPlatformTest({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('WebView Platform Test'),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              WebViewPlatform.instance != null
                  ? Icons.check_circle
                  : Icons.error,
              color:
                  WebViewPlatform.instance != null ? Colors.green : Colors.red,
              size: 64,
            ),
            const SizedBox(height: 16),
            Text(
              WebViewPlatform.instance != null
                  ? 'WebView Platform: ✅ INITIALIZED'
                  : 'WebView Platform: ❌ NOT INITIALIZED',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: WebViewPlatform.instance != null
                        ? Colors.green
                        : Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Platform: ${WebViewPlatform.instance?.runtimeType ?? 'null'}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
