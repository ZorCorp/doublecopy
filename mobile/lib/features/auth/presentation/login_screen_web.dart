import 'package:flutter/material.dart';

/// Web-specific GitHub authentication
/// On web, we handle authentication directly in the login screen
/// using a token input dialog since flutter_appauth doesn't support web
Future<String?> authenticateWithGitHub() async {
  // Web authentication is handled in LoginScreen._showWebLoginDialog()
  // This function is not called on web (kIsWeb check in login_screen.dart)
  return null;
}

/// Stub for showDeviceFlowDialog - not used on web but needed for compilation
/// Web uses _startWebOAuthFlow() instead via kIsWeb check
Future<String?> showDeviceFlowDialog(BuildContext context) async {
  // This should never be called on web (kIsWeb check prevents it)
  throw UnsupportedError('Device Flow is not supported on web');
}
