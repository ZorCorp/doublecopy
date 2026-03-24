import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants.dart';
import '../../../core/logger.dart';
import 'github_webview_auth.dart';

/// Mobile-specific GitHub authentication using Device Flow
/// This is the recommended approach for mobile apps as it doesn't require client_secret
Future<String?> authenticateWithGitHub() async {
  // This function is called from the login screen
  // We need to return a token, but Device Flow is async with user interaction
  // So we throw an exception to indicate the caller should use the dialog-based flow
  throw UnsupportedError(
    'Use showDeviceFlowDialog() for mobile authentication',
  );
}

/// Show the Device Flow authentication dialog
/// Returns the access token on success, null on cancellation
Future<String?> showDeviceFlowDialog(BuildContext context) async {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (context) => const _DeviceFlowDialog(),
  );
}

class _DeviceFlowDialog extends StatefulWidget {
  const _DeviceFlowDialog();

  @override
  State<_DeviceFlowDialog> createState() => _DeviceFlowDialogState();
}

class _DeviceFlowDialogState extends State<_DeviceFlowDialog> {
  final _dio = Dio();

  String? _userCode;
  String? _verificationUri;
  String? _verificationUriComplete; // Pre-filled URL with code
  String? _deviceCode;
  int _interval = 5;
  int _expiresIn = 900;

  bool _isLoading = true;
  bool _isPolling = false;
  bool _webViewOpen = false;
  String? _error;
  Timer? _expiryTimer;
  int _secondsRemaining = 0;

  @override
  void initState() {
    super.initState();
    _startDeviceFlow();
  }

  @override
  void dispose() {
    _isPolling = false; // Stop poll loop
    _expiryTimer?.cancel();
    _dio.close();
    super.dispose();
  }

  Future<void> _startDeviceFlow() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // Step 1: Request device and user codes
      final response = await _dio.post(
        'https://github.com/login/device/code',
        options: Options(
          headers: {
            'Accept': 'application/json',
          },
          contentType: Headers.formUrlEncodedContentType,
        ),
        data: 'client_id=${AppConstants.githubClientId}&scope=${AppConstants.githubScopes.join(' ')}',
      );

      final data = response.data as Map<String, dynamic>;

      final userCode = data['user_code'] as String;

      final verificationUri = data['verification_uri'] as String;
      // Always construct pre-filled URL (more reliable than relying on GitHub to provide it)
      final prefilledUrl = data['verification_uri_complete'] as String?
          ?? '$verificationUri?user_code=$userCode';

      setState(() {
        _deviceCode = data['device_code'] as String;
        _userCode = userCode;
        _verificationUri = verificationUri;
        _verificationUriComplete = prefilledUrl; // Always set pre-filled URL
        _interval = data['interval'] as int? ?? 5;
        _expiresIn = data['expires_in'] as int? ?? 900;
        _secondsRemaining = _expiresIn;
        _isLoading = false;
      });

      AppLogger.i('Device flow started, user code: $_userCode');
      AppLogger.i('Using pre-filled verification URL: $prefilledUrl');

      // Auto-copy code to clipboard for easy pasting
      Clipboard.setData(ClipboardData(text: userCode));

      // Start expiry countdown
      _expiryTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (mounted) {
          setState(() {
            _secondsRemaining--;
            if (_secondsRemaining <= 0) {
              timer.cancel();
              _error = 'Code expired. Please try again.';
            }
          });
        }
      });

    } catch (e) {
      AppLogger.e('Device flow initialization failed', error: e);
      setState(() {
        _isLoading = false;
        _error = 'Failed to start authentication. Please try again.';
      });
    }
  }

  Future<void> _openVerificationUrl() async {
    if (_verificationUri == null || _userCode == null) return;

    // Start polling before opening WebView
    _startPolling();

    // Open WebView with auto-fill capability
    if (mounted) {
      _webViewOpen = true;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => GitHubWebViewAuth(
            verificationUri: _verificationUri!,
            userCode: _userCode!,
            onClose: () {
              Navigator.of(context).pop();
            },
          ),
        ),
      );
      _webViewOpen = false;
    }
  }

  void _startPolling() {
    if (_isPolling) return;
    setState(() => _isPolling = true);
    _pollLoop();
  }

  Future<void> _pollLoop() async {
    while (mounted && _isPolling) {
      try {
        print('DEBUG: Polling for token (interval: $_interval s)');
        final response = await _dio.post(
          'https://github.com/login/oauth/access_token',
          options: Options(
            headers: {
              'Accept': 'application/json',
            },
            contentType: Headers.formUrlEncodedContentType,
          ),
          data: 'client_id=${AppConstants.githubClientId}&device_code=$_deviceCode&grant_type=urn:ietf:params:oauth:grant-type:device_code',
        );

        print('DEBUG: Response: ${response.data}');

        // Handle response
        Map<String, dynamic> data;
        if (response.data is Map) {
          data = response.data as Map<String, dynamic>;
        } else if (response.data is String) {
          final responseStr = response.data as String;
          if (responseStr.contains('access_token=')) {
            data = Uri.splitQueryString(responseStr);
          } else {
            try {
              data = jsonDecode(responseStr) as Map<String, dynamic>;
            } catch (e) {
              print('DEBUG: Failed to parse response');
              await Future.delayed(Duration(seconds: _interval));
              continue;
            }
          }
        } else {
          await Future.delayed(Duration(seconds: _interval));
          continue;
        }

        if (data.containsKey('access_token')) {
          // Success!
          final token = data['access_token'] as String;
          print('DEBUG: Got token: ${token.substring(0, 10)}...');
          _isPolling = false;
          if (mounted) {
            // Close WebView first if it's open, then close dialog with token
            if (_webViewOpen) {
              Navigator.of(context).pop(); // Close WebView
            }
            // Small delay to ensure WebView is closed
            await Future.delayed(const Duration(milliseconds: 100));
            if (mounted) {
              Navigator.of(context).pop(token); // Close dialog with token
            }
          }
          return;
        } else if (data['error'] == 'authorization_pending') {
          print('DEBUG: Still waiting for authorization...');
        } else if (data['error'] == 'slow_down') {
          _interval = (data['interval'] as int? ?? _interval + 5);
          print('DEBUG: Slowing down to $_interval seconds');
        } else if (data['error'] == 'expired_token') {
          _isPolling = false;
          if (mounted) {
            setState(() => _error = 'Code expired. Please try again.');
          }
          return;
        } else if (data['error'] == 'access_denied') {
          _isPolling = false;
          if (mounted) {
            setState(() => _error = 'Access denied. Please try again.');
          }
          return;
        } else {
          print('DEBUG: Unknown error: ${data['error']}');
        }
      } catch (e) {
        print('DEBUG: Poll error: $e');
      }

      // Wait before next poll
      await Future.delayed(Duration(seconds: _interval));
    }
  }

  String _formatTime(int seconds) {
    final minutes = seconds ~/ 60;
    final secs = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.login, color: Color(0xFF6366F1)),
          SizedBox(width: 12),
          Text('Login with GitHub'),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: _isLoading
            ? const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Connecting to GitHub...'),
                ],
              )
            : _error != null
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.error_outline,
                        color: theme.colorScheme.error,
                        size: 48,
                      ),
                      const SizedBox(height: 16),
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _startDeviceFlow,
                        child: const Text('Try Again'),
                      ),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Instructions
                      const Text(
                        'Enter this code on GitHub:',
                        style: TextStyle(fontSize: 14),
                      ),
                      const SizedBox(height: 16),

                      // User code display
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: theme.colorScheme.primary.withOpacity(0.3),
                          ),
                        ),
                        child: Text(
                          _userCode ?? '',
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 3,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),

                      const SizedBox(height: 8),
                      Text(
                        'Code copied to clipboard',
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Open GitHub button
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _openVerificationUrl,
                          icon: const Icon(Icons.login, size: 18),
                          label: const Text('Authorize on GitHub'),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Polling indicator
                      if (_isPolling) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Waiting for authorization...',
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        // Hint about closing browser
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primaryContainer.withOpacity(0.3),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.info_outline,
                                size: 16,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'After authorizing, you can close the browser. This dialog will update automatically.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],

                      // Expiry countdown
                      Text(
                        'Code expires in ${_formatTime(_secondsRemaining)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: _secondsRemaining < 60
                              ? theme.colorScheme.error
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
