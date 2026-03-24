import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Application logger with debug mode support
class AppLogger {
  static bool _debugMode = false;
  static final List<LogEntry> _logHistory = [];
  static const int _maxHistorySize = 500;

  static void init() {
    _debugMode = kDebugMode;
  }

  static void enableDebugMode() {
    _debugMode = true;
  }

  static void disableDebugMode() {
    _debugMode = false;
  }

  static bool get isDebugMode => _debugMode;

  static List<LogEntry> get logHistory => List.unmodifiable(_logHistory);

  static void clearHistory() {
    _logHistory.clear();
  }

  static void _addToHistory(LogEntry entry) {
    _logHistory.add(entry);
    if (_logHistory.length > _maxHistorySize) {
      _logHistory.removeAt(0);
    }
  }

  /// Log debug message
  static void d(String message, {String? tag}) {
    final entry = LogEntry(
      level: LogLevel.debug,
      message: message,
      tag: tag,
      timestamp: DateTime.now(),
    );
    _addToHistory(entry);

    if (_debugMode) {
      developer.log(
        message,
        name: tag ?? 'DoubleCopy',
        level: 500,
      );
    }
  }

  /// Log info message
  static void i(String message, {String? tag}) {
    final entry = LogEntry(
      level: LogLevel.info,
      message: message,
      tag: tag,
      timestamp: DateTime.now(),
    );
    _addToHistory(entry);

    if (_debugMode || kDebugMode) {
      developer.log(
        message,
        name: tag ?? 'DoubleCopy',
        level: 800,
      );
    }
  }

  /// Log warning message
  static void w(String message, {String? tag, Object? error}) {
    final entry = LogEntry(
      level: LogLevel.warning,
      message: message,
      tag: tag,
      timestamp: DateTime.now(),
      error: error?.toString(),
    );
    _addToHistory(entry);

    developer.log(
      message,
      name: tag ?? 'DoubleCopy',
      level: 900,
      error: error,
    );
  }

  /// Log error message
  static void e(String message, {String? tag, Object? error, StackTrace? stackTrace}) {
    final entry = LogEntry(
      level: LogLevel.error,
      message: message,
      tag: tag,
      timestamp: DateTime.now(),
      error: error?.toString(),
      stackTrace: stackTrace?.toString(),
    );
    _addToHistory(entry);

    developer.log(
      message,
      name: tag ?? 'DoubleCopy',
      level: 1000,
      error: error,
      stackTrace: stackTrace,
    );
  }

  /// Log API request (for debug mode)
  static void api(String method, String url, {int? statusCode, String? body}) {
    if (!_debugMode) return;

    final message = '$method $url${statusCode != null ? ' -> $statusCode' : ''}';
    final entry = LogEntry(
      level: LogLevel.api,
      message: message,
      tag: 'API',
      timestamp: DateTime.now(),
      extra: body,
    );
    _addToHistory(entry);

    developer.log(
      message,
      name: 'API',
      level: 500,
    );
  }

  /// Export logs as string for sharing
  static String exportLogs() {
    final buffer = StringBuffer();
    buffer.writeln('=== DoubleCopy Debug Logs ===');
    buffer.writeln('Exported: ${DateTime.now().toIso8601String()}');
    buffer.writeln('Total entries: ${_logHistory.length}');
    buffer.writeln('');

    for (final entry in _logHistory) {
      buffer.writeln(entry.toString());
    }

    return buffer.toString();
  }
}

enum LogLevel {
  debug('DEBUG'),
  info('INFO'),
  warning('WARN'),
  error('ERROR'),
  api('API');

  final String label;
  const LogLevel(this.label);
}

class LogEntry {
  final LogLevel level;
  final String message;
  final String? tag;
  final DateTime timestamp;
  final String? error;
  final String? stackTrace;
  final String? extra;

  const LogEntry({
    required this.level,
    required this.message,
    this.tag,
    required this.timestamp,
    this.error,
    this.stackTrace,
    this.extra,
  });

  @override
  String toString() {
    final buffer = StringBuffer();
    buffer.write('[${timestamp.toIso8601String()}]');
    buffer.write(' [${level.label}]');
    if (tag != null) buffer.write(' [$tag]');
    buffer.write(' $message');
    if (error != null) buffer.write('\n  Error: $error');
    if (stackTrace != null) buffer.write('\n  Stack: $stackTrace');
    if (extra != null) buffer.write('\n  Extra: $extra');
    return buffer.toString();
  }
}
