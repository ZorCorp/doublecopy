import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import '../../core/exceptions.dart';
import '../../core/logger.dart';
import '../../features/inbox/domain/capture_model.dart';

/// Service for managing local queue when offline
class LocalQueueService {
  static const String _boxName = 'local_queue';
  Box<String>? _box;

  /// Initialize the service
  Future<void> init() async {
    _box = await Hive.openBox<String>(_boxName);
    AppLogger.d('LocalQueueService initialized with ${_box?.length ?? 0} items');
  }

  /// Ensure box is initialized
  Future<void> _ensureInitialized() async {
    if (_box == null || !_box!.isOpen) {
      await init();
    }
  }

  /// Add capture to local queue
  Future<void> addCapture(CaptureModel capture) async {
    try {
      await _ensureInitialized();
      await _box!.put(capture.id, jsonEncode(capture.toJson()));
      AppLogger.d('Added capture to local queue: ${capture.id}');
    } catch (e) {
      throw StorageException.writeFailed(e);
    }
  }

  /// Get all pending captures
  Future<List<CaptureModel>> getPendingCaptures() async {
    try {
      await _ensureInitialized();
      final captures = <CaptureModel>[];

      for (final key in _box!.keys) {
        final json = _box!.get(key);
        if (json != null) {
          try {
            final capture = CaptureModel.fromJson(jsonDecode(json));
            captures.add(capture);
          } catch (e) {
            AppLogger.w('Failed to parse capture: $key', error: e);
          }
        }
      }

      // Sort by creation date, newest first
      captures.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return captures;
    } catch (e) {
      throw StorageException.readFailed(e);
    }
  }

  /// Update capture status
  Future<void> updateCapture(CaptureModel capture) async {
    try {
      await _ensureInitialized();
      await _box!.put(capture.id, jsonEncode(capture.toJson()));
      AppLogger.d('Updated capture in local queue: ${capture.id}');
    } catch (e) {
      throw StorageException.writeFailed(e);
    }
  }

  /// Remove capture from local queue
  Future<void> removeCapture(String id) async {
    try {
      await _ensureInitialized();
      print('DEBUG LocalQueue.removeCapture: Removing id=$id');
      print('DEBUG LocalQueue.removeCapture: Keys before: ${_box!.keys.toList()}');
      final existed = _box!.containsKey(id);
      print('DEBUG LocalQueue.removeCapture: Key existed: $existed');
      await _box!.delete(id);
      print('DEBUG LocalQueue.removeCapture: Keys after: ${_box!.keys.toList()}');
      AppLogger.d('Removed capture from local queue: $id');
    } catch (e) {
      print('DEBUG LocalQueue.removeCapture: Error: $e');
      throw StorageException.writeFailed(e);
    }
  }

  /// Get pending count
  Future<int> getPendingCount() async {
    await _ensureInitialized();
    return _box?.length ?? 0;
  }

  /// Clear all pending captures
  Future<void> clearAll() async {
    try {
      await _ensureInitialized();
      await _box!.clear();
      AppLogger.d('Cleared local queue');
    } catch (e) {
      throw StorageException.writeFailed(e);
    }
  }

  /// Close the box
  Future<void> close() async {
    await _box?.close();
  }
}

/// Provider for LocalQueueService
final localQueueServiceProvider = Provider<LocalQueueService>((ref) {
  final service = LocalQueueService();
  ref.onDispose(() => service.close());
  return service;
});

/// Provider for pending captures count
final pendingCapturesCountProvider = FutureProvider<int>((ref) async {
  final service = ref.watch(localQueueServiceProvider);
  return service.getPendingCount();
});
