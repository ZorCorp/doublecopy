import 'package:equatable/equatable.dart';

/// Note model representing a processed note from the vault
class NoteModel extends Equatable {
  final String path;
  final String title;
  final String content;
  final List<String> tags;
  final NoteType type;
  final DateTime createdAt;
  final DateTime modifiedAt;
  final String? thumbnailUrl;
  final String? description;
  final Map<String, dynamic>? frontmatter;

  const NoteModel({
    required this.path,
    required this.title,
    required this.content,
    required this.tags,
    required this.type,
    required this.createdAt,
    required this.modifiedAt,
    this.thumbnailUrl,
    this.description,
    this.frontmatter,
  });

  factory NoteModel.fromJson(Map<String, dynamic> json) {
    return NoteModel(
      path: json['path'] as String,
      title: json['title'] as String,
      content: json['content'] as String,
      tags: (json['tags'] as List<dynamic>?)?.cast<String>() ?? [],
      type: NoteType.values.firstWhere(
        (e) => e.name == json['type'],
        orElse: () => NoteType.idea,
      ),
      createdAt: DateTime.parse(json['created_at'] as String),
      modifiedAt: DateTime.parse(json['modified_at'] as String),
      thumbnailUrl: json['thumbnail_url'] as String?,
      description: json['description'] as String?,
      frontmatter: json['frontmatter'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'path': path,
      'title': title,
      'content': content,
      'tags': tags,
      'type': type.name,
      'created_at': createdAt.toIso8601String(),
      'modified_at': modifiedAt.toIso8601String(),
      'thumbnail_url': thumbnailUrl,
      'description': description,
      'frontmatter': frontmatter,
    };
  }

  /// Create note from file metadata only (for lazy loading)
  /// Content will be loaded on demand
  factory NoteModel.fromFileMetadata({
    required String path,
    required String name,
  }) {
    // Parse title from filename
    String title = name.replaceAll('.md', '');

    // Parse date from filename (YYYY-MM-DD-title.md)
    DateTime createdAt = DateTime.now();
    final dateMatch = RegExp(r'^(\d{4}-\d{2}-\d{2})-(.+)$').firstMatch(title);
    if (dateMatch != null) {
      try {
        createdAt = DateTime.parse(dateMatch.group(1)!);
        print('DEBUG NoteModel: Parsed date ${dateMatch.group(1)} -> $createdAt from $name');
        title = dateMatch.group(2)!.replaceAll('-', ' ');
        // Capitalize first letter of each word
        title = title.split(' ').map((word) {
          if (word.isEmpty) return word;
          return word[0].toUpperCase() + word.substring(1);
        }).join(' ');
      } catch (e) {
        print('DEBUG NoteModel: Failed to parse date from $name: $e');
      }
    } else {
      print('DEBUG NoteModel: No date match for $name, using now()');
    }

    // Try to detect type from filename - check specific types FIRST before YouTube ID fallback
    NoteType type = NoteType.idea;

    // Check explicit type keywords first (highest priority)
    if (name.contains('study-guide')) {
      type = NoteType.studyGuide;
    } else if (name.contains('repository') || name.contains('repo-')) {
      type = NoteType.repository;
    } else if (name.contains('article')) {
      type = NoteType.article;
    } else if (name.contains('youtube') || name.contains('video')) {
      type = NoteType.video;
    } else {
      // Check for YouTube video ID pattern at end of filename (11 chars: alphanumeric, dash, underscore)
      // Examples: -5M-UdF16q-4.md, -62XRkJD0kRI.md, -CJjSwyNLTNI.md
      // YouTube IDs typically have mixed case letters and numbers, not just lowercase words
      final youtubeIdPattern = RegExp(r'-([a-zA-Z0-9_-]{11})\.md$');
      final match = youtubeIdPattern.firstMatch(name);
      if (match != null) {
        final potentialId = match.group(1)!;
        // YouTube IDs usually have uppercase letters or digits, exclude pure lowercase words
        final hasUpperOrDigit = RegExp(r'[A-Z0-9]').hasMatch(potentialId);
        if (hasUpperOrDigit) {
          type = NoteType.video;
        }
      }
    }

    return NoteModel(
      path: path,
      title: title,
      content: '', // Empty - will be loaded on demand
      tags: [],
      type: type,
      createdAt: createdAt,
      modifiedAt: createdAt,
      thumbnailUrl: null,
      description: 'Tap to load...',
      frontmatter: null,
    );
  }

  /// Parse note from GitHub file content
  factory NoteModel.fromGitHubContent({
    required String path,
    required String content,
    required DateTime modifiedAt,
  }) {
    // Parse YAML frontmatter
    Map<String, dynamic>? frontmatter;
    String bodyContent = content;
    String title = path.split('/').last.replaceAll('.md', '');

    if (content.startsWith('---')) {
      final endIndex = content.indexOf('---', 3);
      if (endIndex != -1) {
        final yamlContent = content.substring(3, endIndex).trim();
        frontmatter = _parseYaml(yamlContent);
        bodyContent = content.substring(endIndex + 3).trim();

        // Extract title from frontmatter
        if (frontmatter['title'] != null) {
          title = frontmatter['title'] as String;
        }
      }
    }

    // Extract tags
    List<String> tags = [];
    if (frontmatter != null && frontmatter['tags'] != null) {
      final tagValue = frontmatter['tags'];
      if (tagValue is List) {
        tags = tagValue.cast<String>();
      } else if (tagValue is String) {
        tags = tagValue.split(',').map((t) => t.trim()).toList();
      }
    }

    // Determine type from tags or frontmatter
    NoteType type = NoteType.idea;
    if (frontmatter?['type'] != null) {
      type = NoteType.values.firstWhere(
        (e) => e.name == frontmatter!['type'],
        orElse: () => NoteType.idea,
      );
    } else if (tags.contains('video')) {
      type = NoteType.video;
    } else if (tags.contains('article')) {
      type = NoteType.article;
    } else if (tags.contains('repository')) {
      type = NoteType.repository;
    } else if (tags.contains('study-guide')) {
      type = NoteType.studyGuide;
    }

    // Extract thumbnail
    String? thumbnailUrl;
    if (frontmatter?['thumbnail'] != null) {
      thumbnailUrl = frontmatter!['thumbnail'] as String;
    }

    // Extract description (first paragraph)
    String? description;
    final paragraphs = bodyContent.split('\n\n');
    if (paragraphs.isNotEmpty) {
      description = paragraphs.first.replaceAll(RegExp(r'^#+\s*'), '').trim();
      if (description.length > 200) {
        description = '${description.substring(0, 197)}...';
      }
    }

    // Parse date from filename if possible (YYYY-MM-DD-title.md)
    DateTime createdAt = modifiedAt;
    final dateMatch = RegExp(r'^(\d{4}-\d{2}-\d{2})').firstMatch(path.split('/').last);
    if (dateMatch != null) {
      try {
        createdAt = DateTime.parse(dateMatch.group(1)!);
      } catch (_) {}
    } else if (frontmatter?['date'] != null) {
      try {
        createdAt = DateTime.parse(frontmatter!['date'] as String);
      } catch (_) {}
    }

    return NoteModel(
      path: path,
      title: title,
      content: bodyContent,
      tags: tags,
      type: type,
      createdAt: createdAt,
      modifiedAt: modifiedAt,
      thumbnailUrl: thumbnailUrl,
      description: description,
      frontmatter: frontmatter,
    );
  }

  /// Simple YAML parser for frontmatter
  static Map<String, dynamic> _parseYaml(String yaml) {
    final result = <String, dynamic>{};
    final lines = yaml.split('\n');

    for (final line in lines) {
      final colonIndex = line.indexOf(':');
      if (colonIndex == -1) continue;

      final key = line.substring(0, colonIndex).trim();
      var value = line.substring(colonIndex + 1).trim();

      // Handle arrays in brackets
      if (value.startsWith('[') && value.endsWith(']')) {
        value = value.substring(1, value.length - 1);
        result[key] = value.split(',').map((s) => s.trim()).toList();
      }
      // Handle quoted strings
      else if ((value.startsWith('"') && value.endsWith('"')) ||
          (value.startsWith("'") && value.endsWith("'"))) {
        result[key] = value.substring(1, value.length - 1);
      }
      // Handle plain values
      else {
        result[key] = value;
      }
    }

    return result;
  }

  /// Get filename from path
  String get filename => path.split('/').last;

  /// Time ago string
  String get timeAgo {
    final now = DateTime.now();
    final diff = now.difference(modifiedAt);

    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${(diff.inDays / 7).floor()}w ago';
  }

  /// Get formatted date string
  String get formattedDate {
    return '${modifiedAt.year}-${modifiedAt.month.toString().padLeft(2, '0')}-${modifiedAt.day.toString().padLeft(2, '0')}';
  }

  NoteModel copyWith({
    String? path,
    String? title,
    String? content,
    List<String>? tags,
    NoteType? type,
    DateTime? createdAt,
    DateTime? modifiedAt,
    String? thumbnailUrl,
    String? description,
    Map<String, dynamic>? frontmatter,
  }) {
    return NoteModel(
      path: path ?? this.path,
      title: title ?? this.title,
      content: content ?? this.content,
      tags: tags ?? this.tags,
      type: type ?? this.type,
      createdAt: createdAt ?? this.createdAt,
      modifiedAt: modifiedAt ?? this.modifiedAt,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      description: description ?? this.description,
      frontmatter: frontmatter ?? this.frontmatter,
    );
  }

  @override
  List<Object?> get props => [
        path,
        title,
        content,
        tags,
        type,
        createdAt,
        modifiedAt,
        thumbnailUrl,
        description,
        frontmatter,
      ];
}

/// Type of note
enum NoteType {
  video('Video', 'YouTube video note'),
  article('Article', 'Web article summary'),
  idea('Idea', 'Quick idea capture'),
  repository('Repository', 'GitHub repository analysis'),
  studyGuide('Study Guide', 'Comprehensive study guide');

  final String displayName;
  final String description;
  const NoteType(this.displayName, this.description);
}
