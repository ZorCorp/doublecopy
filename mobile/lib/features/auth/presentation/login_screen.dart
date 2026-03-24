import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme.dart';
import '../../../core/constants.dart';
import '../../../core/logger.dart';
import 'auth_provider.dart';

// Conditional import for device flow (mobile) or web OAuth
import 'login_screen_mobile.dart' if (dart.library.html) 'login_screen_web.dart'
    as platform_auth;

/// Login screen with GitHub OAuth
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _loginWithGitHub() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (kIsWeb) {
        // Web: Use PAT-based flow
        await _startWebOAuthFlow();
      } else {
        // Mobile: Use GitHub Device Flow (no client_secret needed)
        print('DEBUG LoginScreen: Opening device flow dialog');
        final token = await platform_auth.showDeviceFlowDialog(context);
        print('DEBUG LoginScreen: Dialog returned token: ${token != null ? "${token.substring(0, 10)}..." : "null"}');
        if (token != null) {
          print('DEBUG LoginScreen: Calling loginWithGitHub');
          await ref.read(authStateProvider.notifier).loginWithGitHub(token);
          print('DEBUG LoginScreen: loginWithGitHub completed');
        } else {
          print('DEBUG LoginScreen: Token was null (cancelled)');
          setState(() {
            _errorMessage = null; // User cancelled, no error
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      AppLogger.e('OAuth error', error: e, tag: 'LoginScreen');
      setState(() {
        _errorMessage = 'Authentication failed: ${e.toString()}';
        _isLoading = false;
      });
    }
  }

  /// Start GitHub OAuth flow for web
  /// Opens GitHub authorization page, user enters token manually after authorization
  Future<void> _startWebOAuthFlow() async {
    final tokenController = TextEditingController();

    // Build OAuth URL
    final authUrl = Uri.parse(
      '${AppConstants.githubOAuthEndpoint}/authorize'
      '?client_id=${AppConstants.githubClientId}'
      '&scope=${AppConstants.githubScopes.join('%20')}'
      '&redirect_uri=${Uri.encodeComponent(AppConstants.githubRedirectUri)}',
    );

    final token = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.login, color: Color(0xFF6366F1)),
            SizedBox(width: 12),
            Text('GitHub Login'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Web OAuth requires a Personal Access Token (Classic).\n',
                style: TextStyle(fontSize: 14),
              ),

              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade900,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Steps:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    const Text('1. Click "Create Token" below'),
                    const Text('2. Name: DoubleCopy Mobile'),
                    const Text('3. Expiration: 90 days (recommended)'),
                    const Text('4. Select scopes: repo, workflow'),
                    const Text('5. Click "Generate token"'),
                    const Text('6. Copy and paste the token here'),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    final url = Uri.parse(
                      'https://github.com/settings/tokens/new?description=DoubleCopy%20Mobile&scopes=repo,workflow',
                    );
                    if (await canLaunchUrl(url)) {
                      await launchUrl(url, mode: LaunchMode.externalApplication);
                    }
                  },
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('Create Token on GitHub'),
                ),
              ),

              const SizedBox(height: 16),

              TextField(
                controller: tokenController,
                decoration: const InputDecoration(
                  labelText: 'Personal Access Token',
                  hintText: 'ghp_xxxxxxxxxxxx',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.key),
                ),
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
              ),

              const SizedBox(height: 8),

              Text(
                'Your token is stored securely on your device only.',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade500,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final token = tokenController.text.trim();
              if (token.isNotEmpty) {
                Navigator.pop(context, token);
              }
            },
            child: const Text('Login'),
          ),
        ],
      ),
    );

    tokenController.dispose();

    if (token != null && token.isNotEmpty) {
      await ref.read(authStateProvider.notifier).loginWithGitHub(token);
    } else {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingLg),
          child: Column(
            children: [
              const Spacer(flex: 2),

              // Logo
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  Icons.content_copy,
                  size: 40,
                  color: Colors.white,
                ),
              ),

              const SizedBox(height: AppTheme.spacingLg),

              // App name
              Text(
                'DoubleCopy',
                style: theme.textTheme.displayLarge,
              ),

              const SizedBox(height: AppTheme.spacingSm),

              // Tagline
              Text(
                'Capture anywhere, knowledge everywhere',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),

              const Spacer(flex: 3),

              // Error message
              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(AppTheme.spacingMd),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(width: AppTheme.spacingSm),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppTheme.spacingMd),
              ],

              // Login button
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _loginWithGitHub,
                  icon: _isLoading
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: theme.colorScheme.onPrimary,
                          ),
                        )
                      : const Icon(Icons.code),
                  label: Text(_isLoading ? 'Connecting...' : 'Login with GitHub'),
                ),
              ),

              // Debug login button (only in debug mode)
              if (kDebugMode) ...[
                const SizedBox(height: AppTheme.spacingSm),
                TextButton(
                  onPressed: _isLoading
                      ? null
                      : () async {
                          setState(() => _isLoading = true);
                          await ref.read(authStateProvider.notifier).debugLogin();
                          setState(() => _isLoading = false);
                        },
                  child: Text(
                    'Debug Login (Test Mode)',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.primary.withOpacity(0.7),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: AppTheme.spacingXl),

              // Legal links
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton(
                    onPressed: () {
                      // TODO: Open terms of service
                    },
                    child: Text(
                      'Terms of Service',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Text(
                    ' • ',
                    style: TextStyle(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      // TODO: Open privacy policy
                    },
                    child: Text(
                      'Privacy Policy',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: AppTheme.spacingMd),
            ],
          ),
        ),
      ),
    );
  }
}
