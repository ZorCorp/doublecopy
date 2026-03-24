import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

/// Method channel for receiving PROCESS_TEXT intents (text selection menu)
const _processTextChannel = MethodChannel('com.knowledgefactory.doublecopy/process_text');

/// Service for handling shared content from other apps
class ShareIntentService {
  StreamSubscription<List<SharedMediaFile>>? _mediaSubscription;
  final _shareController = StreamController<String>.broadcast();

  /// Stream of shared text (for when app receives share while running)
  Stream<String> get shareStream => _shareController.stream;

  /// Start listening to share events
  void startListening() {
    if (kIsWeb) return;

    debugPrint('ShareIntentService: Starting to listen for share events');

    // Listen for shared media/text while app is running
    _mediaSubscription = ReceiveSharingIntent.instance.getMediaStream().listen(
      (List<SharedMediaFile> files) {
        debugPrint('ShareIntentService: Received ${files.length} shared files via stream');
        _processSharedFiles(files);
      },
      onError: (error) {
        debugPrint('ShareIntentService: Media stream error: $error');
      },
    );
  }

  /// Process shared files and extract text content
  void _processSharedFiles(List<SharedMediaFile> files) {
    for (final file in files) {
      debugPrint('ShareIntentService: Processing file - type: ${file.type}, path: ${file.path}, mimeType: ${file.mimeType}');

      // For text and URL types, the path contains the actual content
      if (file.type == SharedMediaType.text || file.type == SharedMediaType.url) {
        final content = file.path;
        if (content.isNotEmpty) {
          debugPrint('ShareIntentService: Found text content: $content');
          _shareController.add(content);
          return; // Only process first text item
        }
      }

      // Also check the message field (used on iOS)
      if (file.message?.isNotEmpty == true) {
        debugPrint('ShareIntentService: Found text in message: ${file.message}');
        _shareController.add(file.message!);
        return;
      }
    }
  }

  /// Stop listening to share events
  void stopListening() {
    _mediaSubscription?.cancel();
    _mediaSubscription = null;
  }

  /// Get shared text from initial intent (when app was opened via share)
  /// Returns null if no text was shared or on unsupported platforms
  Future<String?> getSharedText() async {
    if (kIsWeb) return null;

    try {
      // First check for PROCESS_TEXT intent (text selection menu)
      final processText = await _getProcessText();
      if (processText != null && processText.isNotEmpty) {
        debugPrint('ShareIntentService: Found PROCESS_TEXT content: $processText');
        return processText;
      }

      // Then check for regular share intent
      final initialMedia = await ReceiveSharingIntent.instance.getInitialMedia();
      debugPrint('ShareIntentService: getInitialMedia returned ${initialMedia.length} items');

      for (final file in initialMedia) {
        debugPrint('ShareIntentService: Initial file - type: ${file.type}, path: ${file.path}, mimeType: ${file.mimeType}');

        // For text and URL types, the path contains the actual content
        if (file.type == SharedMediaType.text || file.type == SharedMediaType.url) {
          final content = file.path;
          if (content.isNotEmpty) {
            debugPrint('ShareIntentService: Found initial text content: $content');
            // Reset so we don't process it again
            ReceiveSharingIntent.instance.reset();
            return content;
          }
        }

        // Also check the message field
        if (file.message?.isNotEmpty == true) {
          debugPrint('ShareIntentService: Found text in initial message: ${file.message}');
          ReceiveSharingIntent.instance.reset();
          return file.message;
        }
      }

      debugPrint('ShareIntentService: No initial shared text found');
      return null;
    } catch (e) {
      debugPrint('ShareIntentService: Error getting shared text: $e');
      return null;
    }
  }

  /// Get text from PROCESS_TEXT intent (text selection floating menu)
  Future<String?> _getProcessText() async {
    try {
      final result = await _processTextChannel.invokeMethod<String>('getProcessText');
      return result;
    } catch (e) {
      debugPrint('ShareIntentService: Error getting PROCESS_TEXT: $e');
      return null;
    }
  }

  void dispose() {
    stopListening();
    _shareController.close();
  }
}

/// Provider for ShareIntentService
final shareIntentServiceProvider = Provider<ShareIntentService>((ref) {
  final service = ShareIntentService();
  service.startListening();
  ref.onDispose(() => service.dispose());
  return service;
});

/// Provider that checks for shared text on app start/resume
final sharedTextProvider = FutureProvider.autoDispose<String?>((ref) async {
  final service = ref.read(shareIntentServiceProvider);
  return service.getSharedText();
});

/// Stream provider for share events (when app receives share while running)
final shareEventProvider = StreamProvider<String>((ref) {
  final service = ref.watch(shareIntentServiceProvider);
  return service.shareStream;
});
