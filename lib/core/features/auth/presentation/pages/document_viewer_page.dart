import 'package:flutter/material.dart';
import 'package:go_fare/core/theme/app_theme.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:go_fare/core/supabase/supabase_client_service.dart';

class DocumentViewerPage extends StatefulWidget {
  final String documentUrl;
  final String documentName;
  final String documentType;

  const DocumentViewerPage({
    super.key,
    required this.documentUrl,
    required this.documentName,
    required this.documentType,
  });

  @override
  State<DocumentViewerPage> createState() => _DocumentViewerPageState();
}

class _DocumentViewerPageState extends State<DocumentViewerPage> {
  late final WebViewController _webViewController;
  bool _isLoading = true;
  bool _isImage = false;
  bool _isPdf = false;
  String? _accessibleUrl; // URL that can actually be accessed
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _determineDocumentType();
    _prepareDocumentUrl();
  }

  /// Prepare the document URL - try to get a signed URL if needed
  Future<void> _prepareDocumentUrl() async {
    try {
      print(
          'DocumentViewerPage: Preparing document URL: ${widget.documentUrl}');

      // Check if it's a Supabase Storage URL
      final uri = Uri.parse(widget.documentUrl);

      // If it's a Supabase storage URL, try to get signed URL for private buckets
      if (uri.host.contains('supabase.co') &&
          uri.pathSegments.contains('storage')) {
        try {
          // Extract bucket and file path from URL
          // Format: https://project.supabase.co/storage/v1/object/public/bucket/path/to/file
          final pathSegments = uri.pathSegments;
          final objectIndex = pathSegments.indexOf('object');

          if (objectIndex != -1 && pathSegments.length > objectIndex + 2) {
            final accessType =
                pathSegments[objectIndex + 1]; // 'public' or 'sign'
            final bucket = pathSegments[objectIndex + 2];
            final filePath = pathSegments.sublist(objectIndex + 3).join('/');

            print(
                'DocumentViewerPage: Extracted - bucket: $bucket, path: $filePath, access: $accessType');

            // Always try to create a signed URL for better security and access control
            // This works for both public and private buckets
            try {
              print(
                  'DocumentViewerPage: Creating signed URL for bucket: $bucket, path: $filePath');
              final signedUrl = await SupabaseClientService.client.storage
                  .from(bucket)
                  .createSignedUrl(filePath, 3600); // 1 hour expiry

              setState(() {
                _accessibleUrl = signedUrl;
              });

              print('DocumentViewerPage: ✓ Created signed URL successfully');
              print('DocumentViewerPage: Signed URL: $signedUrl');
            } catch (signError) {
              print(
                  'DocumentViewerPage: ✗ Could not create signed URL: $signError');
              print('DocumentViewerPage: Error type: ${signError.runtimeType}');

              // If signed URL fails, try using public URL as fallback
              if (accessType == 'public') {
                print('DocumentViewerPage: Falling back to public URL');
                setState(() {
                  _accessibleUrl = widget.documentUrl;
                });
              } else {
                // Private bucket and signed URL failed - show error
                setState(() {
                  _errorMessage =
                      'Cannot access document. Storage bucket may be private and admin access is not configured. Error: $signError';
                  _accessibleUrl =
                      widget.documentUrl; // Still try to use original URL
                });
              }
            }
          } else {
            // Could not parse URL, use as-is
            print(
                'DocumentViewerPage: Could not parse Supabase URL, using as-is');
            setState(() {
              _accessibleUrl = widget.documentUrl;
            });
          }
        } catch (e) {
          print('DocumentViewerPage: Error processing Supabase URL: $e');
          // Fallback to original URL
          setState(() {
            _accessibleUrl = widget.documentUrl;
          });
        }
      } else {
        // Not a Supabase URL, use as-is
        print('DocumentViewerPage: Not a Supabase URL, using as-is');
        setState(() {
          _accessibleUrl = widget.documentUrl;
        });
      }

      _initializeWebView();
    } catch (e) {
      print('DocumentViewerPage: Error preparing document URL: $e');
      setState(() {
        _errorMessage = 'Failed to load document: $e';
        _accessibleUrl = widget.documentUrl; // Fallback
      });
      _initializeWebView();
    }
  }

  void _determineDocumentType() {
    final url = widget.documentUrl.toLowerCase();
    final fileName = widget.documentName.toLowerCase();

    // Check if it's an image
    _isImage = url.endsWith('.jpg') ||
        url.endsWith('.jpeg') ||
        url.endsWith('.png') ||
        url.endsWith('.gif') ||
        url.endsWith('.webp') ||
        fileName.endsWith('.jpg') ||
        fileName.endsWith('.jpeg') ||
        fileName.endsWith('.png') ||
        fileName.endsWith('.gif') ||
        fileName.endsWith('.webp');

    // Check if it's a PDF
    _isPdf = url.endsWith('.pdf') || fileName.endsWith('.pdf');

    // If it's not explicitly an image or PDF, try to detect from URL
    if (!_isImage && !_isPdf) {
      if (url.contains('image') || url.contains('photo')) {
        _isImage = true;
      } else if (url.contains('pdf') || url.contains('document')) {
        _isPdf = true;
      }
    }
  }

  void _initializeWebView() {
    if (!_isImage && _accessibleUrl != null) {
      _webViewController = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.white)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (String url) {
              setState(() => _isLoading = true);
            },
            onPageFinished: (String url) {
              setState(() => _isLoading = false);
            },
            onWebResourceError: (WebResourceError error) {
              setState(() {
                _isLoading = false;
                _errorMessage = 'Failed to load document: ${error.description}';
              });
              print('DocumentViewerPage: WebView error: ${error.description}');
            },
          ),
        )
        ..loadRequest(Uri.parse(_accessibleUrl!));
    }
  }

  Future<void> _openInBrowser() async {
    try {
      final url = _accessibleUrl ?? widget.documentUrl;
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Unable to open document in browser'),
              backgroundColor: AppColors.errorRed,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.documentType,
              style: const TextStyle(fontSize: 16),
            ),
            Text(
              widget.documentName,
              style:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.open_in_browser),
            onPressed: _openInBrowser,
            tooltip: 'Open in browser',
          ),
        ],
      ),
      body: _errorMessage != null
          ? _buildErrorView()
          : _accessibleUrl == null
              ? const Center(child: CircularProgressIndicator())
              : _isImage
                  ? _buildImageViewer()
                  : _buildWebViewer(),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: AppColors.errorRed,
            ),
            const SizedBox(height: 16),
            Text(
              'Error Loading Document',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage ?? 'Unknown error',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: AppColors.coolGray,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _openInBrowser,
              icon: const Icon(Icons.open_in_browser),
              label: const Text('Try Opening in Browser'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageViewer() {
    if (_accessibleUrl == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return Center(
      child: InteractiveViewer(
        minScale: 0.5,
        maxScale: 4.0,
        child: Image.network(
          _accessibleUrl!,
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) {
              return child;
            }
            return Center(
              child: CircularProgressIndicator(
                value: loadingProgress.expectedTotalBytes != null
                    ? loadingProgress.cumulativeBytesLoaded /
                        loadingProgress.expectedTotalBytes!
                    : null,
              ),
            );
          },
          errorBuilder: (context, error, stackTrace) {
            print('DocumentViewerPage: Image load error: $error');
            print('DocumentViewerPage: Stack trace: $stackTrace');
            print('DocumentViewerPage: Attempted URL: $_accessibleUrl');

            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 64,
                      color: AppColors.errorRed,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Failed to load image',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'The document may be in a private storage bucket.\n'
                      'Please ensure admin storage policies are configured.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.coolGray,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Error: ${error.toString()}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.coolGray,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: _openInBrowser,
                      icon: const Icon(Icons.open_in_browser),
                      label: const Text('Try Opening in Browser'),
                    ),
                  ],
                ),
              ),
            );
          },
          fit: BoxFit.contain,
        ),
      ),
    );
  }

  Widget _buildWebViewer() {
    if (_accessibleUrl == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return Stack(
      children: [
        WebViewWidget(controller: _webViewController),
        if (_isLoading)
          Container(
            color: Colors.white,
            child: const Center(
              child: CircularProgressIndicator(),
            ),
          ),
      ],
    );
  }
}
