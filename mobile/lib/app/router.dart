import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/presentation/auth_provider.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/inbox/presentation/inbox_screen.dart';
import '../features/inbox/presentation/compose_screen.dart';
import '../features/inbox/presentation/capture_success_screen.dart';
import '../features/queue/presentation/queue_screen.dart';
import '../features/library/presentation/library_screen.dart';
import '../features/library/presentation/reading_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../shared/widgets/bottom_nav.dart';

// Route names
class AppRoutes {
  static const login = '/login';
  static const onboarding = '/onboarding';
  static const home = '/';
  static const inbox = '/inbox';
  static const queue = '/queue';
  static const library = '/library';
  static const settings = '/settings';
  static const compose = '/compose';
  static const captureSuccess = '/capture-success';
  static const reading = '/reading/:noteId';
}

/// Listenable that notifies when auth state changes (for router refresh)
class AuthChangeNotifier extends ChangeNotifier {
  AuthChangeNotifier(Ref ref) {
    ref.listen(authStateProvider, (_, __) {
      notifyListeners();
    });
  }
}

/// Provider for the auth change notifier
final _authChangeNotifierProvider = Provider<AuthChangeNotifier>((ref) {
  return AuthChangeNotifier(ref);
});

final routerProvider = Provider<GoRouter>((ref) {
  // Use refreshListenable instead of ref.watch to prevent router recreation
  final authNotifier = ref.watch(_authChangeNotifierProvider);

  return GoRouter(
    initialLocation: AppRoutes.login,
    debugLogDiagnostics: true,
    refreshListenable: authNotifier,
    redirect: (context, state) {
      // Read auth state inside redirect (not watch - prevents recreation)
      final authState = ref.read(authStateProvider);
      final isLoggedIn = authState.valueOrNull?.isAuthenticated ?? false;
      final isOnLoginPage = state.matchedLocation == AppRoutes.login;
      final isOnOnboarding = state.matchedLocation == AppRoutes.onboarding;

      // Not logged in - redirect to login
      if (!isLoggedIn && !isOnLoginPage) {
        return AppRoutes.login;
      }

      // Logged in but on login page - check onboarding
      if (isLoggedIn && isOnLoginPage) {
        final hasCompletedOnboarding =
            authState.valueOrNull?.hasCompletedOnboarding ?? false;
        if (!hasCompletedOnboarding) {
          return AppRoutes.onboarding;
        }
        return AppRoutes.inbox;
      }

      return null;
    },
    routes: [
      // Login
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),

      // Onboarding
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),

      // Main app with bottom navigation
      ShellRoute(
        builder: (context, state, child) => MainShell(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.inbox,
            pageBuilder: (context, state) => const NoTransitionPage(
              child: InboxScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.queue,
            pageBuilder: (context, state) => const NoTransitionPage(
              child: QueueScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.library,
            pageBuilder: (context, state) => const NoTransitionPage(
              child: LibraryScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.settings,
            pageBuilder: (context, state) => const NoTransitionPage(
              child: SettingsScreen(),
            ),
          ),
        ],
      ),

      // Modal routes
      GoRoute(
        path: AppRoutes.compose,
        pageBuilder: (context, state) {
          final initialContent = state.extra as String?;
          return MaterialPage(
            fullscreenDialog: true,
            child: ComposeScreen(initialContent: initialContent),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.captureSuccess,
        builder: (context, state) {
          final captureId = state.extra as String?;
          return CaptureSuccessScreen(captureId: captureId);
        },
      ),

      // Reading screen
      GoRoute(
        path: AppRoutes.reading,
        builder: (context, state) {
          final noteId = state.pathParameters['noteId']!;
          return ReadingScreen(noteId: noteId);
        },
      ),
    ],
  );
});

/// Main shell with bottom navigation
class MainShell extends StatelessWidget {
  final Widget child;

  const MainShell({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: child,
      bottomNavigationBar: const AppBottomNav(),
    );
  }
}
