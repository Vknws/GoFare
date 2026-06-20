import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'core/theme/app_theme.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';
import 'core/features/auth/presentation/pages/login_page.dart';

/// Main entry point of the Go Fare application
///
/// Go Fare is a smart transportation companion app that allows users to:
/// - Manage their transportation card balance
/// - View spending history and transact
/// ions
/// - Track vehicle locations
/// - Reload their cards with predefined amounts
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize WebView platform (only for mobile platforms)
  if (!kIsWeb && WebViewPlatform.instance == null) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      WebViewPlatform.instance = AndroidWebViewPlatform();
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      WebViewPlatform.instance = WebKitWebViewPlatform();
    }
  }

  await dotenv.load(fileName: '.env');
  // Initialize Supabase
  final supabaseUrl = dotenv.env['SUPABASE_URL'] ?? '';
  final supabaseKey =
      (dotenv.env['SUPABASE_KEY'] ?? dotenv.env['SUPABASE_ANON_KEY'] ?? '');
  if (supabaseUrl.isEmpty || supabaseKey.isEmpty) {
    throw StateError(
        'Supabase configuration missing: set SUPABASE_URL and SUPABASE_KEY (or SUPABASE_ANON_KEY) in .env');
  }
  await Supabase.initialize(
    url: supabaseUrl,
    anonKey: supabaseKey,
  );
  runApp(const GoFareApp());
}

/// The root widget of the Go Fare application
///
/// This widget sets up the MaterialApp with the app's theme and
/// initial route to the login page.
class GoFareApp extends StatelessWidget {
  const GoFareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // Remove the debug banner for a cleaner look
      debugShowCheckedModeBanner: false,

      // App title displayed in system UI
      title: 'Go Fare',

      // Apply the custom light theme
      theme: AppTheme.light,

      // Start the app with the login page
      home: const LoginPage(),
    );
  }
}
