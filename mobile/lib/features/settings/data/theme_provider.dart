import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const String _themeModeKey = 'theme_mode';

/// Theme mode options
enum AppThemeMode {
  system,
  light,
  dark;

  String get displayName {
    switch (this) {
      case AppThemeMode.system:
        return 'System default';
      case AppThemeMode.light:
        return 'Light';
      case AppThemeMode.dark:
        return 'Dark';
    }
  }

  ThemeMode get themeMode {
    switch (this) {
      case AppThemeMode.system:
        return ThemeMode.system;
      case AppThemeMode.light:
        return ThemeMode.light;
      case AppThemeMode.dark:
        return ThemeMode.dark;
    }
  }

  static AppThemeMode fromString(String? value) {
    switch (value) {
      case 'light':
        return AppThemeMode.light;
      case 'dark':
        return AppThemeMode.dark;
      case 'system':
      default:
        return AppThemeMode.system;
    }
  }
}

/// Notifier for managing theme mode state
class ThemeModeNotifier extends StateNotifier<AppThemeMode> {
  final FlutterSecureStorage _storage;

  ThemeModeNotifier(this._storage) : super(AppThemeMode.dark) {
    _loadThemeMode();
  }

  Future<void> _loadThemeMode() async {
    try {
      final stored = await _storage.read(key: _themeModeKey);
      if (stored != null) {
        state = AppThemeMode.fromString(stored);
      }
    } catch (e) {
      // Use default on error
    }
  }

  Future<void> setThemeMode(AppThemeMode mode) async {
    state = mode;
    try {
      await _storage.write(key: _themeModeKey, value: mode.name);
    } catch (e) {
      // Ignore storage errors
    }
  }

  /// Toggle between light and dark (skipping system for simple toggle)
  Future<void> toggleDarkMode() async {
    final newMode = state == AppThemeMode.dark ? AppThemeMode.light : AppThemeMode.dark;
    await setThemeMode(newMode);
  }

  /// Check if dark mode is enabled (or system default which we treat as dark)
  bool get isDarkMode => state == AppThemeMode.dark || state == AppThemeMode.system;
}

/// Provider for theme mode
final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, AppThemeMode>((ref) {
  return ThemeModeNotifier(const FlutterSecureStorage());
});

/// Convenience provider for getting the actual ThemeMode
final themeModeMaterialProvider = Provider<ThemeMode>((ref) {
  final appThemeMode = ref.watch(themeModeProvider);
  return appThemeMode.themeMode;
});
