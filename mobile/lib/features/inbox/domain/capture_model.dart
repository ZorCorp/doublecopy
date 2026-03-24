import 'package:equatable/equatable.dart';

import '../../../core/constants.dart';

/// Capture model representing a user capture
class CaptureModel extends Equatable {
  final String id;
  final String content;
  final String? title;
  final CaptureType type;
  final CaptureIntent intent;
  final CaptureStatus status;
  final DateTime createdAt;
  final DateTime? syncedAt;
  final String? errorMessage;
  final Map<String, dynamic>? metadata;

  const CaptureModel({
    required this.id,
    required this.content,
    this.title,
    required this.type,
    required this.intent,
    required this.status,
    required this.createdAt,
    this.syncedAt,
    this.errorMessage,
    this.metadata,
  });

  /// Create a new pending capture
  factory CaptureModel.create({
    required String content,
    String? title,
    required CaptureType type,
    CaptureIntent intent = CaptureIntent.capture,
  }) {
    return CaptureModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      content: content,
      title: title,
      type: type,
      intent: intent,
      status: CaptureStatus.pending,
      createdAt: DateTime.now(),
    );
  }

  /// Create from a GitHub PR (for cross-device sync)
  factory CaptureModel.fromGitHubPR(Map<String, dynamic> pr) {
    final prNumber = pr['number'] as int;
    final title = pr['title'] as String? ?? 'Untitled';
    final body = pr['body'] as String? ?? '';
    final createdAt = DateTime.parse(pr['created_at'] as String);
    final headRef = pr['head']?['ref'] as String? ?? '';

    // Parse intent and type from PR body frontmatter
    CaptureType type = CaptureType.idea;
    CaptureIntent intent = CaptureIntent.capture;
    String content = body;

    // Try to parse frontmatter
    if (body.startsWith('---')) {
      final parts = body.split('---');
      if (parts.length >= 3) {
        final frontmatter = parts[1];
        content = parts.sublist(2).join('---').trim();

        // Parse type
        final typeMatch = RegExp(r'content_type:\s*(\w+)').firstMatch(frontmatter);
        if (typeMatch != null) {
          type = CaptureType.values.firstWhere(
            (e) => e.name == typeMatch.group(1),
            orElse: () => CaptureType.idea,
          );
        }

        // Parse intent
        final intentMatch = RegExp(r'intent:\s*(\w+)').firstMatch(frontmatter);
        if (intentMatch != null) {
          intent = CaptureIntent.values.firstWhere(
            (e) => e.name == intentMatch.group(1),
            orElse: () => CaptureIntent.capture,
          );
        }
      }
    }

    return CaptureModel(
      id: 'pr_$prNumber',
      content: content,
      title: title,
      type: type,
      intent: intent,
      status: CaptureStatus.synced,
      createdAt: createdAt,
      syncedAt: createdAt,
      metadata: {
        'pr_number': prNumber,
        'pr_branch': headRef,
        'is_remote': true,
      },
    );
  }

  factory CaptureModel.fromJson(Map<String, dynamic> json) {
    return CaptureModel(
      id: json['id'] as String,
      content: json['content'] as String,
      title: json['title'] as String?,
      type: CaptureType.values.firstWhere(
        (e) => e.name == json['type'],
        orElse: () => CaptureType.idea,
      ),
      intent: CaptureIntent.values.firstWhere(
        (e) => e.name == json['intent'],
        orElse: () => CaptureIntent.capture,
      ),
      status: CaptureStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => CaptureStatus.pending,
      ),
      createdAt: DateTime.parse(json['created_at'] as String),
      syncedAt: json['synced_at'] != null
          ? DateTime.parse(json['synced_at'] as String)
          : null,
      errorMessage: json['error_message'] as String?,
      metadata: json['metadata'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'content': content,
      'title': title,
      'type': type.name,
      'intent': intent.name,
      'status': status.name,
      'created_at': createdAt.toIso8601String(),
      'synced_at': syncedAt?.toIso8601String(),
      'error_message': errorMessage,
      'metadata': metadata,
    };
  }

  /// Convert to PR body format for GitHub
  String toPRBody() {
    return '''---
intent: ${intent.name}
content_type: ${type.name}
created_at: ${createdAt.toIso8601String()}
---

$content
''';
  }

  /// Get PR title
  String get prTitle {
    if (title != null && title!.isNotEmpty) {
      return title!;
    }
    // Generate title from content
    final firstLine = content.split('\n').first;
    if (firstLine.length > 80) {
      return '${firstLine.substring(0, 77)}...';
    }
    return firstLine.isEmpty ? 'New ${type.displayName}' : firstLine;
  }

  /// Get PR labels
  List<String> get prLabels {
    return [
      'doublecopy-inbox',
      'intent:${intent.name}',
      'type:${type.name}',
    ];
  }

  /// Preview text for cards
  /// Skips content that matches the title to avoid repetition
  String get previewText {
    final lines = content.split('\n').where((line) => line.trim().isNotEmpty).toList();

    // Skip lines that match or are contained in the title
    final titleLower = (title ?? '').toLowerCase().trim();
    final filteredLines = lines.where((line) {
      final lineLower = line.toLowerCase().trim();
      // Skip if line matches title or title contains the line
      return lineLower != titleLower && !titleLower.contains(lineLower) && !lineLower.contains(titleLower);
    }).toList();

    // If all lines were filtered out, show original content
    final previewLines = filteredLines.isEmpty ? lines : filteredLines;
    final preview = previewLines.take(3).join(' ').trim();

    if (preview.length > 150) {
      return '${preview.substring(0, 147)}...';
    }
    return preview;
  }

  /// Check if this capture is from another device (remote)
  bool get isRemote => metadata?['is_remote'] == true;

  /// Time ago string
  String get timeAgo {
    final now = DateTime.now();
    final diff = now.difference(createdAt);

    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${(diff.inDays / 7).floor()}w ago';
  }

  CaptureModel copyWith({
    String? id,
    String? content,
    String? title,
    CaptureType? type,
    CaptureIntent? intent,
    CaptureStatus? status,
    DateTime? createdAt,
    DateTime? syncedAt,
    String? errorMessage,
    Map<String, dynamic>? metadata,
  }) {
    return CaptureModel(
      id: id ?? this.id,
      content: content ?? this.content,
      title: title ?? this.title,
      type: type ?? this.type,
      intent: intent ?? this.intent,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      syncedAt: syncedAt ?? this.syncedAt,
      errorMessage: errorMessage ?? this.errorMessage,
      metadata: metadata ?? this.metadata,
    );
  }

  @override
  List<Object?> get props => [
        id,
        content,
        title,
        type,
        intent,
        status,
        createdAt,
        syncedAt,
        errorMessage,
        metadata,
      ];
}
