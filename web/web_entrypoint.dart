import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_fare/main.dart' as app;

void main() {
  // Use pathUrlStrategy instead of hashUrlStrategy for cleaner URLs
  usePathUrlStrategy();

  // Run the main app
  app.main();
}

