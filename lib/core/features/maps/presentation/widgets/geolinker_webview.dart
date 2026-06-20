import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:go_fare/core/theme/app_theme.dart';
import 'package:go_fare/core/constants/geolinker_config.dart';

/// GeoLinker WebView widget for displaying interactive maps
class GeoLinkerWebView extends StatefulWidget {
  final String? initialUrl;
  final Map<String, String>? headers;
  final bool enableJavaScript;
  final bool enableLocationServices;
  final bool hideAppBar;
  final Function(String)? onUrlChanged;
  final Function(String)? onPageFinished;
  final Function(String)? onPageError;

  const GeoLinkerWebView({
    super.key,
    this.initialUrl,
    this.headers,
    this.enableJavaScript = true,
    this.enableLocationServices = true,
    this.hideAppBar = false,
    this.onUrlChanged,
    this.onPageFinished,
    this.onPageError,
  });

  @override
  State<GeoLinkerWebView> createState() => _GeoLinkerWebViewState();
}

class _GeoLinkerWebViewState extends State<GeoLinkerWebView> {
  late final WebViewController _controller;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _initializeWebView();
    // Auto-refresh disabled to prevent interrupting login process
    // _startAutoRefresh();
  }

  @override
  void dispose() {
    super.dispose();
  }

  void _initializeWebView() {
    // On web platform, automatically open GeoLinker web app in browser using url_launcher
    if (kIsWeb) {
      // Automatically open GeoLinker in browser when widget initializes on web
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openGeoLinkerInBrowser();
      });
      setState(() {
        _isLoading = false;
      });
      return;
    }

    _controller = WebViewController()
      ..setJavaScriptMode(widget.enableJavaScript
          ? JavaScriptMode.unrestricted
          : JavaScriptMode.disabled)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (int progress) {
            // Update loading progress if needed
          },
          onPageStarted: (String url) {
            setState(() {
              _isLoading = true;
              _errorMessage = null;
            });
            widget.onUrlChanged?.call(url);
          },
          onPageFinished: (String url) {
            setState(() {
              _isLoading = false;
            });
            widget.onPageFinished?.call(url);

            // Auto-login: API key + optional email/password (all non-web mobile WebViews)
            if (!kIsWeb) {
              _enableScrolling();

              Future.delayed(const Duration(milliseconds: 1000), () {
                _enableScrolling();
              });
              Future.delayed(const Duration(milliseconds: 3000), () {
                _enableScrolling();
              });

              void runAuthAttempts(String label) {
                print('🔐 $label');
                _performAutoLogin();
                if (GeoLinkerConfig.hasAccountCredentials) {
                  _performCircuitDigestAccountLogin();
                }
              }

              Future.delayed(const Duration(milliseconds: 1000), () {
                runAuthAttempts('GeoLinker auth (attempt 1)...');
              });
              Future.delayed(const Duration(milliseconds: 3000), () {
                runAuthAttempts('GeoLinker auth (attempt 2)...');
                _enableRealTimeUpdates();
              });
              Future.delayed(const Duration(milliseconds: 5000), () {
                runAuthAttempts('GeoLinker auth (attempt 3)...');
              });
              Future.delayed(const Duration(milliseconds: 8000), () {
                runAuthAttempts('GeoLinker auth (attempt 4)...');
                _enableRealTimeUpdates();
              });
              Future.delayed(const Duration(milliseconds: 12000), () {
                runAuthAttempts('GeoLinker auth (final attempt)...');
              });
            }
          },
          onWebResourceError: (WebResourceError error) {
            setState(() {
              _isLoading = false;
              String errorMsg = error.description;

              // Provide more helpful error messages
              if (error.errorCode == -2 ||
                  error.description.contains('ERR_NAME_NOT_RESOLVED')) {
                errorMsg = 'Network Error: Cannot resolve hostname.\n\n'
                    'Please check:\n'
                    '• Internet connection is active\n'
                    '• Device has network access\n'
                    '• DNS is working properly\n\n'
                    'Error: ${error.description}';
              } else if (error.errorCode == -6 ||
                  error.description.contains('ERR_INTERNET_DISCONNECTED')) {
                errorMsg = 'No Internet Connection.\n\n'
                    'Please connect to WiFi or mobile data.';
              } else if (error.errorCode == -8 ||
                  error.description.contains('ERR_TIMED_OUT')) {
                errorMsg = 'Connection Timeout.\n\n'
                    'The server took too long to respond.\n'
                    'Please try again.';
              } else if (error.description.contains('ERR_BLOCKED_BY_ORB') ||
                  error.description.contains('ERR_BLOCKED_BY_CLIENT') ||
                  error.description.contains('CORS')) {
                errorMsg = 'Security/CORS Error: Content blocked.\n\n'
                    'This is a browser security restriction.\n'
                    'Try refreshing the page.\n\n'
                    'Error: ${error.description}';
              }

              _errorMessage = errorMsg;
            });
            print('❌ WebView Error: ${error.errorCode} - ${error.description}');
            widget.onPageError?.call(error.description);
          },
          onNavigationRequest: (NavigationRequest request) {
            // Allow all navigation requests
            return NavigationDecision.navigate;
          },
        ),
      );

    // Configure Android WebView settings to handle CORS/ORB issues
    // Note: ERR_BLOCKED_BY_ORB is a browser security feature that's difficult to bypass
    // The best workaround is to open the URL in an external browser if WebView fails
    if (_controller.platform is AndroidWebViewController) {
      AndroidWebViewController.enableDebugging(false);
      final androidController =
          _controller.platform as AndroidWebViewController;
      androidController.setMediaPlaybackRequiresUserGesture(false);

      // Enable scrolling and gesture recognition in WebView
      androidController.setOnShowFileSelector((params) async {
        return [];
      });

      // Configure WebView settings for better scrolling
      // Note: These settings are applied via JavaScript injection in _enableScrolling()

      // Add JavaScript channel for auto-login
      _controller.addJavaScriptChannel(
        'GeoLinkerAuth',
        onMessageReceived: (JavaScriptMessage message) {
          print('GeoLinker Auth Message: ${message.message}');
        },
      );
    }

    // Load initial URL with error handling
    if (widget.initialUrl != null && widget.initialUrl!.isNotEmpty) {
      print('🗺️ Loading GeoLinker URL: ${widget.initialUrl}');
      try {
        _loadUrl(widget.initialUrl!);
      } catch (e) {
        print('❌ Error loading URL: $e');
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load URL: $e';
        });
      }
    } else {
      print('🗺️ Loading default GeoLinker URL');
      _loadDefaultGeoLinkerUrl();
    }
  }

  void _loadUrl(String url) {
    try {
      final uri = Uri.parse(url);
      final hasApiKey = uri.queryParameters.containsKey('api_key') ||
          uri.queryParameters.containsKey('apikey') ||
          uri.queryParameters.containsKey('token');
      final hasDeviceId = uri.queryParameters.containsKey('device_id');

      if (!hasApiKey || !hasDeviceId) {
        final merged = Map<String, String>.from(uri.queryParameters);
        if (!hasApiKey) merged['api_key'] = GeoLinkerConfig.apiKey;
        if (!hasDeviceId) {
          merged['device_id'] = GeoLinkerConfig.defaultTrackerDeviceId;
        }
        url = uri.replace(queryParameters: merged).toString();
        if (!hasApiKey) {
          print('🔐 Added API key to URL for auto-login');
          print('🔐 API Key: ${GeoLinkerConfig.apiKey.substring(0, 4)}...');
        }
        if (!hasDeviceId) {
          print('🔐 Added device_id=${GeoLinkerConfig.defaultTrackerDeviceId}');
        }
      } else {
        print('🔐 API key and device_id already present in URL');
      }

      // Load URL directly without custom headers to avoid ORB issues
      _controller.loadRequest(Uri.parse(url));
      print('✅ Loading GeoLinker URL with auto-login: $url');
      print(
          '🔐 Full URL (first 100 chars): ${url.length > 100 ? url.substring(0, 100) + "..." : url}');
    } catch (e) {
      print('❌ Error loading URL: $e');
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to load URL: $e';
      });
    }
  }

  void _loadDefaultGeoLinkerUrl() {
    // Default GeoLinker URL with API key for automatic login (no trail, current location only)
    final defaultUrl = GeoLinkerConfig.getWebAppUrlWithAuthNoTrail();
    _loadUrl(defaultUrl);
  }

  void _reload() {
    _controller.reload();
  }

  void _goBack() {
    _controller.goBack();
  }

  void _goForward() {
    _controller.goForward();
  }

  /// Enable scrolling in WebView content
  Future<void> _enableScrolling() async {
    try {
      final jsCode = '''
        (function() {
          try {
            // Enable scrolling on body and html elements
            document.body.style.overflow = 'auto';
            document.body.style.overflowY = 'auto';
            document.body.style.overflowX = 'auto';
            document.documentElement.style.overflow = 'auto';
            document.documentElement.style.overflowY = 'auto';
            document.documentElement.style.overflowX = 'auto';
            
            // Enable touch scrolling
            document.body.style.webkitOverflowScrolling = 'touch';
            document.documentElement.style.webkitOverflowScrolling = 'touch';
            
            // Remove any fixed positioning that might block scrolling
            const style = document.createElement('style');
            style.textContent = `
              body, html {
                overflow: auto !important;
                overflow-y: auto !important;
                overflow-x: auto !important;
                -webkit-overflow-scrolling: touch !important;
                height: auto !important;
                min-height: 100% !important;
                position: relative !important;
              }
              /* Enable scrolling on all containers */
              * {
                -webkit-overflow-scrolling: touch !important;
              }
              /* Remove any fixed heights that prevent scrolling */
              [style*="height: 100vh"], [style*="height:100vh"] {
                height: auto !important;
                min-height: 100vh !important;
              }
              /* Enable touch events for scrolling */
              body, html, * {
                touch-action: pan-y pan-x !important;
              }
            `;
            document.head.appendChild(style);
            
            // Force enable touch events
            document.body.style.touchAction = 'pan-y pan-x';
            document.documentElement.style.touchAction = 'pan-y pan-x';
            
            console.log('✅ Scrolling enabled in WebView');
            return 'Scrolling enabled';
          } catch(e) {
            console.error('❌ Error enabling scrolling:', e);
            return 'Error: ' + e.toString();
          }
        })();
      ''';

      final result = await _controller.runJavaScriptReturningResult(jsCode);
      print('📜 Scrolling enable script result: $result');
    } catch (e) {
      print('⚠️ Error enabling scrolling: $e');
    }
  }

  /// Perform automatic login using JavaScript injection (for Android WebView)
  Future<void> _performAutoLogin() async {
    try {
      // Inject JavaScript to auto-login with API key
      // This will attempt to fill login form and submit if the page structure supports it
      final apiKey = GeoLinkerConfig.apiKey;
      final jsCode = '''
        (function() {
          try {
            console.log('🔐 GeoLinker auto-login script starting...');
            console.log('🔐 API Key: ${apiKey.substring(0, 4)}...');
            
            const apiKeyValue = '${apiKey}';
            let loginSuccess = false;
            
            // Wait for page to be fully loaded
            function attemptLogin() {
              console.log('✅ Page is ready, attempting login...');
              
              // Method 1: Check if URL already has api_key parameter and page should auto-login
              const urlParams = new URLSearchParams(window.location.search);
              const apiKeyFromUrl = urlParams.get('api_key') || urlParams.get('apikey') || urlParams.get('token') || apiKeyValue;
              console.log('🔑 Using API key:', apiKeyFromUrl ? (apiKeyFromUrl.substring(0, 4) + '...') : 'NOT FOUND');
              
              // Try to trigger auto-login if page supports it
              const autoLoginFunctions = [
                'onApiKeyReady', 'handleApiKey', 'authenticate', 'autoLogin', 
                'setApiKey', 'login', 'signIn', 'handleAuth', 'initAuth',
                'processApiKey', 'validateApiKey', 'setAuthToken', 'setApiKeyFromUrl'
              ];
              
              autoLoginFunctions.forEach(funcName => {
                if (typeof window[funcName] === 'function') {
                  console.log('✅ Calling window.' + funcName + '()');
                  try {
                    window[funcName](apiKeyFromUrl || apiKeyValue);
                    loginSuccess = true;
                  } catch(e) {
                    console.log('⚠️ Error calling ' + funcName + ':', e);
                  }
                }
              });
              
              // Method 2: Try to find and fill API key input field with multiple selectors
              // IMPORTANT: Exclude captcha fields and other non-API-key inputs
              const excludeSelectors = [
                'input[name*="captcha"]', 'input[id*="captcha"]', 'input[class*="captcha"]',
                'input[name*="recaptcha"]', 'input[id*="recaptcha"]', 'input[class*="recaptcha"]',
                'input[name*="g-recaptcha"]', 'input[id*="g-recaptcha"]',
                'input[type="email"]', 'input[type="tel"]', 'input[type="number"]',
                'input[placeholder*="captcha"]', 'input[placeholder*="Captcha"]',
                'input[placeholder*="code"]', 'input[placeholder*="Code"]',
                'input[name*="code"]', 'input[id*="code"]'
              ];
              
              function isExcluded(input) {
                const name = (input.name || '').toLowerCase();
                const id = (input.id || '').toLowerCase();
                const className = (input.className || '').toLowerCase();
                const placeholder = (input.placeholder || '').toLowerCase();
                const type = (input.type || '').toLowerCase();
                
                // Exclude captcha-related fields
                if (name.includes('captcha') || name.includes('recaptcha') || name.includes('code')) return true;
                if (id.includes('captcha') || id.includes('recaptcha') || id.includes('code')) return true;
                if (className.includes('captcha') || className.includes('recaptcha')) return true;
                if (placeholder.includes('captcha') || placeholder.includes('code')) return true;
                
                // Exclude email, tel, number types (not API key fields)
                if (type === 'email' || type === 'tel' || type === 'number') return true;
                
                // Exclude if it's inside a captcha container
                const parent = input.closest('[class*="captcha"], [id*="captcha"], [class*="recaptcha"], [id*="recaptcha"]');
                if (parent) return true;
                
                return false;
              }
              
              // Priority selectors - most specific first
              const prioritySelectors = [
                'input[name="api_key"]', 'input[name="apikey"]', 'input[name="token"]',
                'input[id="api_key"]', 'input[id="apikey"]', 'input[id="token"]',
                'input[id="apiKey"]', 'input[id="api-key"]',
                'input[name*="api"][name*="key"]', 'input[id*="api"][id*="key"]',
                'input[placeholder*="API"][placeholder*="Key"]', 'input[placeholder*="Api"][placeholder*="Key"]',
                'input[name*="api_key"]', 'input[name*="apikey"]',
                'input[id*="api_key"]', 'input[id*="apikey"]',
                'input[class*="api"][class*="key"]'
              ];
              
              // Fallback selectors - less specific
              const fallbackSelectors = [
                'input[type="text"][name*="api"]', 'input[type="text"][name*="key"]',
                'input[type="text"][placeholder*="API"]', 'input[type="text"][placeholder*="Key"]',
                'input[type="text"][id*="api"]', 'input[type="text"][id*="key"]'
              ];
              
              let apiKeyInput = null;
              
              // Try priority selectors first
              for (let selector of prioritySelectors) {
                try {
                  const inputs = document.querySelectorAll(selector);
                  for (let input of inputs) {
                    if (input.offsetParent !== null && !isExcluded(input)) {
                      apiKeyInput = input;
                      console.log('✅ Found API key input field with priority selector:', selector);
                      break;
                    }
                  }
                  if (apiKeyInput) break;
                } catch(e) {
                  continue;
                }
              }
              
              // If not found, try fallback selectors
              if (!apiKeyInput) {
                for (let selector of fallbackSelectors) {
                  try {
                    const inputs = document.querySelectorAll(selector);
                    for (let input of inputs) {
                      if (input.offsetParent !== null && !isExcluded(input)) {
                        apiKeyInput = input;
                        console.log('✅ Found API key input field with fallback selector:', selector);
                        break;
                      }
                    }
                    if (apiKeyInput) break;
                  } catch(e) {
                    continue;
                  }
                }
              }
              
              // Last resort: find any text input that's not excluded, but be very careful
              if (!apiKeyInput) {
                try {
                  const allTextInputs = document.querySelectorAll('input[type="text"]');
                  for (let input of allTextInputs) {
                    if (input.offsetParent !== null && !isExcluded(input)) {
                      // Additional check: make sure it's not a captcha by checking nearby labels/text
                      const label = input.closest('label, .label, [class*="label"]');
                      const labelText = label ? (label.textContent || '').toLowerCase() : '';
                      if (!labelText.includes('captcha') && !labelText.includes('code')) {
                        apiKeyInput = input;
                        console.log('✅ Found potential API key input field (last resort)');
                        break;
                      }
                    }
                  }
                } catch(e) {
                  console.log('⚠️ Error in last resort input search:', e);
                }
              }
              
              if (apiKeyInput) {
                console.log('✅ Filling API key input field...');
                apiKeyInput.focus();
                apiKeyInput.value = apiKeyFromUrl || apiKeyValue;
                apiKeyInput.setAttribute('value', apiKeyFromUrl || apiKeyValue);
                
                // Trigger all possible events
                ['input', 'change', 'blur', 'keyup', 'keydown', 'keypress', 'focus'].forEach(eventType => {
                  apiKeyInput.dispatchEvent(new Event(eventType, { bubbles: true, cancelable: true }));
                });
                
                // Try to find and click login/submit button
                const buttonSelectors = [
                  'button[type="submit"]', 'input[type="submit"]',
                  'button', 'a[role="button"]', '[role="button"]',
                  '.login-button', '.submit-button', '.btn-login', '.btn-submit',
                  '#login-button', '#submit-button', '#btn-login', '#btn-submit'
                ];
                
                let loginButton = null;
                for (let selector of buttonSelectors) {
                  try {
                    const buttons = document.querySelectorAll(selector);
                    for (let btn of buttons) {
                      const text = (btn.textContent || btn.innerText || '').toLowerCase();
                      if (text.includes('login') || text.includes('sign in') || 
                          text.includes('submit') || text.includes('enter') || 
                          text.includes('go') || btn.type === 'submit') {
                        loginButton = btn;
                        console.log('✅ Found login button:', text || selector);
                        break;
                      }
                    }
                    if (loginButton) break;
                  } catch(e) {
                    continue;
                  }
                }
                
                if (loginButton) {
                  console.log('✅ Clicking login button...');
                  setTimeout(() => {
                    loginButton.click();
                    loginSuccess = true;
                  }, 300);
                } else {
                  // Try form submission
                  const form = apiKeyInput.closest('form');
                  if (form) {
                    console.log('✅ Submitting form...');
                    setTimeout(() => {
                      form.submit();
                      loginSuccess = true;
                    }, 300);
                  }
                }
              } else {
                console.log('⚠️ API key input field not found - trying other methods...');
              }
              
              // Method 3: Try to set API key in localStorage or sessionStorage
              if (typeof(Storage) !== "undefined") {
                try {
                  const storageKeys = ['geolinker_api_key', 'api_key', 'apikey', 'token', 'auth_token'];
                  storageKeys.forEach(key => {
                    localStorage.setItem(key, apiKeyFromUrl || apiKeyValue);
                    sessionStorage.setItem(key, apiKeyFromUrl || apiKeyValue);
                  });
                  console.log('✅ API key stored in localStorage and sessionStorage');
                  loginSuccess = true;
                } catch(e) {
                  console.log('⚠️ Could not set API key in storage:', e);
                }
              }
              
              // Method 4: Try to dispatch custom events
              try {
                const events = ['apiKeyReady', 'geolinkerAuth', 'authReady', 'apiKeySet', 'loginReady'];
                events.forEach(eventName => {
                  window.dispatchEvent(new CustomEvent(eventName, { 
                    detail: { apiKey: apiKeyFromUrl || apiKeyValue },
                    bubbles: true,
                    cancelable: true
                  }));
                });
                console.log('✅ Dispatched custom events for API key');
              } catch(e) {
                console.log('⚠️ Could not dispatch events:', e);
              }
              
              console.log(loginSuccess ? '✅ Auto-login attempted' : '⚠️ Auto-login - no method found');
              return loginSuccess ? 'Auto-login script executed - login attempted' : 'Auto-login script executed - no login method found';
            }
            
            // Wait for page to be ready
            if (document.readyState === 'complete' || document.readyState === 'interactive') {
              attemptLogin();
            } else {
              window.addEventListener('load', attemptLogin);
              document.addEventListener('DOMContentLoaded', attemptLogin);
              // Also try after a delay
              setTimeout(attemptLogin, 1000);
              setTimeout(attemptLogin, 3000);
            }
            
            return 'Auto-login script initialized';
          } catch(e) {
            console.error('❌ Auto-login error:', e);
            return 'Auto-login error: ' + e.toString();
          }
        })();
      ''';

      final result = await _controller.runJavaScriptReturningResult(jsCode);
      print('🔐 Auto-login script result: $result');
    } catch (e) {
      print(
          '⚠️ Auto-login script error (this is normal if page structure differs): $e');
    }
  }

  /// Fills email/password on Circuit Digest login pages when credentials are provided via --dart-define.
  Future<void> _performCircuitDigestAccountLogin() async {
    if (!GeoLinkerConfig.hasAccountCredentials) return;
    try {
      final emailLit = jsonEncode(GeoLinkerConfig.accountEmail);
      final passLit = jsonEncode(GeoLinkerConfig.accountPassword);
      final jsCode = '''
        (function() {
          try {
            const email = $emailLit;
            const password = $passLit;
            function setReactFriendlyValue(el, v) {
              if (!el) return;
              try {
                const isArea = el instanceof HTMLTextAreaElement;
                const proto = isArea ? window.HTMLTextAreaElement.prototype : window.HTMLInputElement.prototype;
                const desc = Object.getOwnPropertyDescriptor(proto, 'value');
                if (desc && desc.set) desc.set.call(el, v);
                else el.value = v;
              } catch (e) {
                el.value = v;
              }
              el.dispatchEvent(new Event('input', { bubbles: true }));
              el.dispatchEvent(new Event('change', { bubbles: true }));
            }
            const emailSelectors = [
              'input[type="email"]',
              'input[name="email"]',
              'input[name="username"]',
              'input[name="user"]',
              'input[id="email"]',
              'input[id="username"]',
              'input[autocomplete="email"]',
              'input[autocomplete="username"]'
            ];
            const passSelectors = [
              'input[type="password"]',
              'input[name="password"]',
              'input[id="password"]',
              'input[autocomplete="current-password"]'
            ];
            let em = null, pw = null;
            for (const s of emailSelectors) {
              const el = document.querySelector(s);
              if (el && el.offsetParent !== null) { em = el; break; }
            }
            for (const s of passSelectors) {
              const el = document.querySelector(s);
              if (el && el.offsetParent !== null) { pw = el; break; }
            }
            if (!em || !pw) {
              console.log('CircuitDigest account autofill: no visible email/password fields');
              return 'no-fields';
            }
            setReactFriendlyValue(em, email);
            setReactFriendlyValue(pw, password);
            const form = em.closest('form');
            if (form) {
              const btn = form.querySelector('button[type="submit"], input[type="submit"]');
              if (btn) {
                setTimeout(function() { btn.click(); }, 500);
                return 'submit-click';
              }
              setTimeout(function() { form.submit(); }, 500);
              return 'form-submit';
            }
            const anyBtn = document.querySelector('button[type="submit"]');
            if (anyBtn) {
              setTimeout(function() { anyBtn.click(); }, 500);
              return 'global-submit';
            }
            return 'no-submit';
          } catch (e) {
            console.error('CircuitDigest account autofill error', e);
            return 'error';
          }
        })();
      ''';

      final result = await _controller.runJavaScriptReturningResult(jsCode);
      print('🔐 Circuit Digest account login script: $result');
    } catch (e) {
      print('⚠️ Circuit Digest account login: $e');
    }
  }

  /// Enable real-time updates on GeoLinker page via JavaScript injection
  Future<void> _enableRealTimeUpdates() async {
    try {
      final jsCode = '''
        (function() {
          try {
            console.log('🔄 Enabling real-time updates on GeoLinker...');
            
            // Method 1: Try to enable auto-refresh if GeoLinker supports it
            if (typeof window.enableAutoRefresh === 'function') {
              window.enableAutoRefresh(5000); // 5 second refresh
              console.log('✅ Enabled auto-refresh via window.enableAutoRefresh()');
            }
            
            // Method 2: Try to set refresh interval
            if (typeof window.setRefreshInterval === 'function') {
              window.setRefreshInterval(5000);
              console.log('✅ Set refresh interval via window.setRefreshInterval()');
            }
            
            // Method 3: Try to enable real-time mode
            if (typeof window.enableRealtime === 'function') {
              window.enableRealtime(true);
              console.log('✅ Enabled real-time mode via window.enableRealtime()');
            }
            
            // Method 4: Try to trigger map refresh
            if (typeof window.refreshMap === 'function') {
              // Set up periodic refresh every 6 seconds
              if (!window._geolinkerRefreshInterval) {
                window._geolinkerRefreshInterval = setInterval(function() {
                  window.refreshMap();
                }, 6000);
                console.log('✅ Set up periodic map refresh (6 seconds)');
              }
            }
            
            // Method 5: Try to enable WebSocket or polling if available
            if (typeof window.connectRealtime === 'function') {
              window.connectRealtime();
              console.log('✅ Connected to real-time updates via WebSocket');
            }
            
            // Method 6: Dispatch custom event for real-time enablement
            try {
              window.dispatchEvent(new CustomEvent('enableRealtime', { detail: { interval: 5000 } }));
              console.log('✅ Dispatched enableRealtime event');
            } catch(e) {
              console.log('⚠️ Could not dispatch real-time event:', e);
            }
            
            return 'Real-time updates enabled';
          } catch(e) {
            console.error('❌ Error enabling real-time updates:', e);
            return 'Error: ' + e.toString();
          }
        })();
      ''';

      final result = await _controller.runJavaScriptReturningResult(jsCode);
      print('🔄 Real-time updates script result: $result');
    } catch (e) {
      print(
          '⚠️ Real-time updates script error (this is normal if page structure differs): $e');
    }
  }

  /// Open GeoLinker web app in browser (for web platform) with API key for auto-login
  Future<void> _openGeoLinkerInBrowser() async {
    try {
      // Use URL with API key parameter for automatic authentication (no trail, current location only)
      final url = widget.initialUrl != null && widget.initialUrl!.isNotEmpty
          ? widget.initialUrl!
          : GeoLinkerConfig.getWebAppUrlWithAuthNoTrail();

      print('🌐 Opening GeoLinker web app in browser with auto-login: $url');

      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        print('✅ GeoLinker web app opened in browser with API key');
      } else {
        print('❌ Cannot launch URL: $url');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Cannot open URL: $url'),
              backgroundColor: AppColors.errorRed,
            ),
          );
        }
      }
    } catch (e) {
      print('❌ Error opening GeoLinker web app: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to open GeoLinker: ${e.toString()}'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = Stack(
      children: [
        if (_errorMessage != null)
          _buildErrorWidget()
        else if (kIsWeb)
          _buildWebPlatformWidget()
        else
          // WebView with scrolling enabled
          // Scrolling is handled by JavaScript injection in _enableScrolling()
          // The WebViewWidget itself supports native scrolling gestures
          WebViewWidget(controller: _controller),
        if (_isLoading && _errorMessage == null)
          const Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(AppColors.deepBlue),
            ),
          ),
      ],
    );

    if (widget.hideAppBar) {
      return body;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('GeoLinker Map'),
        backgroundColor: AppColors.deepBlue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
            tooltip: 'Reload',
          ),
          IconButton(
            onPressed: _goBack,
            icon: const Icon(Icons.arrow_back),
            tooltip: 'Go Back',
          ),
          IconButton(
            onPressed: _goForward,
            icon: const Icon(Icons.arrow_forward),
            tooltip: 'Go Forward',
          ),
        ],
      ),
      body: body,
    );
  }

  Widget _buildWebPlatformWidget() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.map,
              size: 80,
              color: AppColors.deepBlue,
            ),
            const SizedBox(height: 24),
            Text(
              'GeoLinker Map',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: AppColors.deepBlue,
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            Text(
              'On web platform, GeoLinker opens in a new browser tab for the best experience.',
              style: Theme.of(context).textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Click the button below to open the GeoLinker web app.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.coolGray,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: _openGeoLinkerInBrowser,
              icon: const Icon(Icons.open_in_browser, size: 24),
              label: const Text(
                'Open GeoLinker Web App',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.deepBlue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: () {
                final url = widget.initialUrl ??
                    GeoLinkerConfig.getWebAppUrlWithAuthNoTrail();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('URL: $url'),
                    duration: const Duration(seconds: 3),
                  ),
                );
              },
              icon: const Icon(Icons.info_outline),
              label: const Text('Show URL'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorWidget() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.error_outline,
              size: 64,
              color: AppColors.errorRed,
            ),
            const SizedBox(height: 16),
            Text(
              'Failed to load map',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: AppColors.errorRed,
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage ?? 'Unknown error occurred',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _reload,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.deepBlue,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
