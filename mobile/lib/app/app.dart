import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/services/share_intent_service.dart';
import '../features/settings/data/theme_provider.dart';
import '../features/settings/data/vault_settings_provider.dart';
import 'router.dart';
import 'theme.dart';

class DoubleCopyApp extends ConsumerStatefulWidget {
  const DoubleCopyApp({super.key});

  @override
  ConsumerState<DoubleCopyApp> createState() => _DoubleCopyAppState();
}

class _DoubleCopyAppState extends ConsumerState<DoubleCopyApp> with WidgetsBindingObserver {
  StreamSubscription<String>? _shareSubscription;
  bool _isNavigatingToCompose = false;
  bool _initialCheckDone = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Check for shared content after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkForSharedContent(isInitial: true);
      _listenToShareEvents();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _shareSubscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    debugPrint('DoubleCopyApp: Lifecycle state changed to $state');
    if (state == AppLifecycleState.resumed) {
      // Skip if we're already navigating or initial check hasn't completed yet
      if (_isNavigatingToCompose || !_initialCheckDone) {
        debugPrint('DoubleCopyApp: Skipping resumed check (navigating: $_isNavigatingToCompose, initial: $_initialCheckDone)');
        return;
      }
      _checkForSharedContent(isInitial: false);
    }
  }

  /// Listen to share events from native side (for when app is already running)
  void _listenToShareEvents() {
    final service = ref.read(shareIntentServiceProvider);
    _shareSubscription = service.shareStream.listen((sharedText) {
      debugPrint('DoubleCopyApp: Received share event: $sharedText');
      if (sharedText.isNotEmpty) {
        _navigateToCompose(sharedText);
      }
    });
  }

  Future<void> _checkForSharedContent({required bool isInitial}) async {
    debugPrint('DoubleCopyApp: Checking for shared content (isInitial: $isInitial)...');
    final service = ref.read(shareIntentServiceProvider);
    final sharedText = await service.getSharedText();

    debugPrint('DoubleCopyApp: getSharedText returned: $sharedText');

    if (isInitial) {
      _initialCheckDone = true;
    }

    if (sharedText != null && sharedText.isNotEmpty) {
      _navigateToCompose(sharedText);
    }
  }

  void _navigateToCompose(String sharedText) {
    // Prevent double navigation
    if (_isNavigatingToCompose) {
      debugPrint('DoubleCopyApp: Already navigating to compose, skipping');
      return;
    }
    _isNavigatingToCompose = true;

    debugPrint('DoubleCopyApp: Navigating to compose with: $sharedText');
    // Delay navigation slightly to ensure router is fully initialized on cold start
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) {
        final router = ref.read(routerProvider);
        router.push(AppRoutes.compose, extra: sharedText);
      }
      // Reset flag after a longer delay to prevent any race conditions
      Future.delayed(const Duration(seconds: 2), () {
        _isNavigatingToCompose = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeMaterialProvider);

    // Trigger eager vault detection as soon as user is logged in
    ref.watch(eagerVaultDetectionProvider);

    return MaterialApp.router(
      title: 'DoubleCopy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
