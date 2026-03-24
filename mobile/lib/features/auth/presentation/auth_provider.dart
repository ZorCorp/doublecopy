import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/constants.dart';
import '../../../core/exceptions.dart';
import '../../../core/logger.dart';
import '../../../shared/services/github_service.dart';
import '../domain/user_model.dart';

/// Auth state provider
final authStateProvider = StateNotifierProvider<AuthNotifier, AsyncValue<AuthState>>((ref) {
  return AuthNotifier(ref);
});

/// Auth notifier for managing authentication state
class AuthNotifier extends StateNotifier<AsyncValue<AuthState>> {
  final Ref _ref;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  AuthNotifier(this._ref) : super(const AsyncValue.loading()) {
    _loadStoredAuth();
  }

  /// Auto-login for testing (called from main.dart in debug mode)
  static bool autoDebugLogin = false;

  /// Load stored authentication
  Future<void> _loadStoredAuth() async {
    try {
      // Auto-login for testing in debug mode
      if (autoDebugLogin) {
        await debugLogin();
        return;
      }

      final storedJson = await _storage.read(key: AppConstants.authTokenKey);
      if (storedJson != null) {
        final authState = AuthState.fromJson(jsonDecode(storedJson));
        if (authState.isAuthenticated) {
          // First, set state with stored data immediately
          // This prevents showing login screen while verifying
          state = AsyncValue.data(authState);
          AppLogger.i('Loaded stored auth for ${authState.user?.login}, verifying...');

          // Then verify token is still valid in background
          try {
            // Create a fresh Dio instance to avoid circular dependency
            // (githubServiceProvider depends on authStateProvider)
            final github = GitHubService(
              dio: Dio(BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 10),
              )),
              accessToken: authState.accessToken,
            );
            final user = await github.getCurrentUser();
            // Update with fresh user data
            state = AsyncValue.data(authState.copyWith(
              user: UserModel.fromJson(user),
            ));
            AppLogger.i('Token verified for ${authState.user?.login}');
            return;
          } on DioException catch (e) {
            // Only clear auth for authentication errors (401)
            // Network errors should NOT clear auth
            if (e.response?.statusCode == 401) {
              AppLogger.w('Stored token expired (401), clearing auth');
              await _clearAuth();
              state = AsyncValue.data(AuthState.initial());
            } else {
              // Network error - keep the stored auth, user can retry
              AppLogger.w('Network error verifying token, keeping stored auth', error: e);
              // State already set with stored auth above
            }
            return;
          } catch (e) {
            // Unknown error - keep stored auth to be safe
            AppLogger.w('Error verifying token, keeping stored auth', error: e);
            return;
          }
        }
      }
      state = AsyncValue.data(AuthState.initial());
    } catch (e, st) {
      AppLogger.e('Failed to load stored auth', error: e, stackTrace: st);
      state = AsyncValue.data(AuthState.initial());
    }
  }

  /// Login with GitHub OAuth
  Future<void> loginWithGitHub(String accessToken) async {
    try {
      print('DEBUG AuthNotifier: loginWithGitHub called with token: ${accessToken.substring(0, 10)}...');
      state = const AsyncValue.loading();

      // Create a fresh Dio instance to avoid circular dependency
      // (githubServiceProvider depends on authStateProvider)
      final github = GitHubService(
        dio: Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
        )),
        accessToken: accessToken,
      );

      print('DEBUG AuthNotifier: Fetching user data from GitHub API');
      final userData = await github.getCurrentUser();
      print('DEBUG AuthNotifier: Got user data: ${userData['login']}');
      final user = UserModel.fromJson(userData);

      // Check if onboarding was completed before
      final onboardingComplete = await _storage.read(
        key: AppConstants.onboardingCompleteKey,
      );

      final authState = AuthState(
        user: user,
        accessToken: accessToken,
        hasCompletedOnboarding: onboardingComplete == 'true',
      );

      // Store auth
      await _storage.write(
        key: AppConstants.authTokenKey,
        value: jsonEncode(authState.toJson()),
      );

      state = AsyncValue.data(authState);
      print('DEBUG AuthNotifier: Auth state set, user: ${user.login}');
      AppLogger.i('Logged in as ${user.login}');
    } catch (e, st) {
      print('DEBUG AuthNotifier: Login failed with error: $e');
      AppLogger.e('Login failed', error: e, stackTrace: st);
      state = AsyncValue.error(
        AuthException.oauthFailed(e),
        st,
      );
    }
  }

  /// Complete onboarding
  Future<void> completeOnboarding() async {
    final currentState = state.valueOrNull;
    if (currentState == null) return;

    await _storage.write(
      key: AppConstants.onboardingCompleteKey,
      value: 'true',
    );

    final newState = currentState.copyWith(hasCompletedOnboarding: true);

    await _storage.write(
      key: AppConstants.authTokenKey,
      value: jsonEncode(newState.toJson()),
    );

    state = AsyncValue.data(newState);
    AppLogger.i('Onboarding completed');
  }

  /// Logout
  Future<void> logout() async {
    await _clearAuth();
    state = AsyncValue.data(AuthState.initial());
    AppLogger.i('Logged out');
  }

  /// Clear stored auth
  Future<void> _clearAuth() async {
    await _storage.delete(key: AppConstants.authTokenKey);
  }

  /// Refresh user data
  Future<void> refreshUser() async {
    final currentState = state.valueOrNull;
    if (currentState == null || !currentState.isAuthenticated) return;

    try {
      final github = _ref.read(githubServiceProvider);
      final userData = await github.getCurrentUser();
      final user = UserModel.fromJson(userData);

      state = AsyncValue.data(currentState.copyWith(user: user));
    } catch (e) {
      AppLogger.w('Failed to refresh user', error: e);
    }
  }

  /// Debug login for testing UI without real authentication
  /// Only use in debug/development mode
  Future<void> debugLogin() async {
    const mockUser = UserModel(
      id: 'debug-user-123',
      login: 'debug_tester',
      name: 'Debug Tester',
      email: 'debug@test.local',
      avatarUrl: 'https://avatars.githubusercontent.com/u/0?v=4',
      bio: 'Test user for UI development',
    );

    final authState = const AuthState(
      user: mockUser,
      accessToken: 'debug-token-for-testing',
      hasCompletedOnboarding: true, // Skip onboarding in test mode
    );

    state = AsyncValue.data(authState);
    AppLogger.i('Debug login activated');
  }
}

/// Provider to check if user is logged in
final isLoggedInProvider = Provider<bool>((ref) {
  return ref.watch(authStateProvider).valueOrNull?.isAuthenticated ?? false;
});

/// Provider for current user
final currentUserProvider = Provider<UserModel?>((ref) {
  return ref.watch(authStateProvider).valueOrNull?.user;
});
