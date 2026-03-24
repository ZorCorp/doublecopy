import 'package:flutter/material.dart';

class AppTheme {
  // Color tokens
  static const _primaryColor = Color(0xFF6366F1); // Indigo
  static const _secondaryColor = Color(0xFF8B5CF6); // Purple
  static const _errorColor = Color(0xFFEF4444);
  static const _successColor = Color(0xFF22C55E);
  static const _warningColor = Color(0xFFF59E0B);

  // Dark theme colors
  static const _darkBackground = Color(0xFF0F0F0F);
  static const _darkSurface = Color(0xFF1A1A1A);
  static const _darkSurfaceVariant = Color(0xFF262626);
  static const _darkOnSurface = Color(0xFFF5F5F5);
  static const _darkOnSurfaceMuted = Color(0xFF9CA3AF);

  // Light theme colors
  static const _lightBackground = Color(0xFFFAFAFA);
  static const _lightSurface = Color(0xFFFFFFFF);
  static const _lightSurfaceVariant = Color(0xFFF3F4F6);
  static const _lightOnSurface = Color(0xFF1F2937);
  static const _lightOnSurfaceMuted = Color(0xFF6B7280);

  // Spacing system (4px base)
  static const double spacingXs = 4;
  static const double spacingSm = 8;
  static const double spacingMd = 16;
  static const double spacingLg = 24;
  static const double spacingXl = 32;
  static const double spacingXxl = 48;

  // Border radius
  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusXl = 24;

  static ThemeData get dark => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: const ColorScheme.dark(
          primary: _primaryColor,
          secondary: _secondaryColor,
          error: _errorColor,
          background: _darkBackground,
          surface: _darkSurface,
          surfaceVariant: _darkSurfaceVariant,
          onSurface: _darkOnSurface,
          onSurfaceVariant: _darkOnSurfaceMuted,
        ),
        scaffoldBackgroundColor: _darkBackground,
        appBarTheme: const AppBarTheme(
          backgroundColor: _darkBackground,
          elevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: _darkOnSurface,
          ),
        ),
        cardTheme: CardThemeData(
          color: _darkSurface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: _primaryColor,
            foregroundColor: Colors.white,
            minimumSize: const Size(double.infinity, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radiusMd),
            ),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: _darkOnSurface,
            minimumSize: const Size(double.infinity, 48),
            side: const BorderSide(color: _darkSurfaceVariant),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radiusMd),
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: _darkSurfaceVariant,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(radiusMd),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: spacingMd,
            vertical: spacingMd,
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: _darkSurfaceVariant,
          labelStyle: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusSm),
          ),
        ),
        bottomNavigationBarTheme: const BottomNavigationBarThemeData(
          backgroundColor: _darkSurface,
          selectedItemColor: _primaryColor,
          unselectedItemColor: _darkOnSurfaceMuted,
          type: BottomNavigationBarType.fixed,
          elevation: 0,
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: _primaryColor,
          foregroundColor: Colors.white,
        ),
        dividerTheme: const DividerThemeData(
          color: _darkSurfaceVariant,
          thickness: 1,
        ),
        textTheme: const TextTheme(
          displayLarge: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.bold,
            color: _darkOnSurface,
          ),
          headlineLarge: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: _darkOnSurface,
          ),
          headlineMedium: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: _darkOnSurface,
          ),
          titleLarge: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: _darkOnSurface,
          ),
          titleMedium: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: _darkOnSurface,
          ),
          bodyLarge: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.normal,
            color: _darkOnSurface,
          ),
          bodyMedium: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.normal,
            color: _darkOnSurface,
          ),
          bodySmall: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.normal,
            color: _darkOnSurfaceMuted,
          ),
          labelLarge: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: _darkOnSurface,
          ),
          labelSmall: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: _darkOnSurfaceMuted,
          ),
        ),
      );

  static ThemeData get light => ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: const ColorScheme.light(
          primary: _primaryColor,
          secondary: _secondaryColor,
          error: _errorColor,
          background: _lightBackground,
          surface: _lightSurface,
          surfaceVariant: _lightSurfaceVariant,
          onSurface: _lightOnSurface,
          onSurfaceVariant: _lightOnSurfaceMuted,
        ),
        scaffoldBackgroundColor: _lightBackground,
        appBarTheme: const AppBarTheme(
          backgroundColor: _lightBackground,
          elevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: _lightOnSurface,
          ),
        ),
        cardTheme: CardThemeData(
          color: _lightSurface,
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
        ),
        bottomNavigationBarTheme: const BottomNavigationBarThemeData(
          backgroundColor: _lightSurface,
          selectedItemColor: _primaryColor,
          unselectedItemColor: _lightOnSurfaceMuted,
          type: BottomNavigationBarType.fixed,
          elevation: 8,
        ),
      );

  // Custom colors for status indicators
  static const Color captureIntent = Color(0xFFFBBF24); // Yellow/amber
  static const Color planIntent = Color(0xFF60A5FA); // Blue
  static const Color pendingStatus = Color(0xFF3B82F6); // Blue
  static const Color processingStatus = Color(0xFFF59E0B); // Amber
  static const Color completedStatus = Color(0xFF22C55E); // Green
  static const Color failedStatus = Color(0xFFEF4444); // Red
}

// Extension for easy access to custom colors
extension ThemeExtensions on BuildContext {
  Color get captureIntentColor => AppTheme.captureIntent;
  Color get planIntentColor => AppTheme.planIntent;
  Color get successColor => AppTheme.completedStatus;
  Color get warningColor => AppTheme.processingStatus;
  Color get errorColor => AppTheme.failedStatus;
}
