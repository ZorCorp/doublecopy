import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'app/app.dart';
import 'core/logger.dart';
import 'features/auth/presentation/auth_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Hive for local storage
  await Hive.initFlutter();

  // Initialize logger
  AppLogger.init();

  // Auto-login in debug mode for testing (disabled to test real OAuth)
  // if (kDebugMode) {
  //   AuthNotifier.autoDebugLogin = true;
  // }

  runApp(
    const ProviderScope(
      child: DoubleCopyApp(),
    ),
  );
}
