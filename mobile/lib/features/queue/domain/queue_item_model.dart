import 'package:equatable/equatable.dart';

/// Queue item model representing an item in the processing queue
class QueueItemModel extends Equatable {
  final String id;
  final QueueItemType type;
  final String title;
  final String? subtitle;
  final QueueItemStatus status;
  final DateTime createdAt;
  final DateTime? processedAt;
  final String? resultPath;
  final String? errorMessage;
  final Map<String, dynamic>? metadata;

  const QueueItemModel({
    required this.id,
    required this.type,
    required this.title,
    this.subtitle,
    required this.status,
    required this.createdAt,
    this.processedAt,
    this.resultPath,
    this.errorMessage,
    this.metadata,
  });

  factory QueueItemModel.fromJson(Map<String, dynamic> json) {
    return QueueItemModel(
      id: json['id'] as String,
      type: QueueItemType.values.firstWhere(
        (e) => e.name == json['type'],
        orElse: () => QueueItemType.capture,
      ),
      title: json['title'] as String,
      subtitle: json['subtitle'] as String?,
      status: QueueItemStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => QueueItemStatus.pending,
      ),
      createdAt: DateTime.parse(json['created_at'] as String),
      processedAt: json['processed_at'] != null
          ? DateTime.parse(json['processed_at'] as String)
          : null,
      resultPath: json['result_path'] as String?,
      errorMessage: json['error_message'] as String?,
      metadata: json['metadata'] as Map<String, dynamic>?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type.name,
      'title': title,
      'subtitle': subtitle,
      'status': status.name,
      'created_at': createdAt.toIso8601String(),
      'processed_at': processedAt?.toIso8601String(),
      'result_path': resultPath,
      'error_message': errorMessage,
      'metadata': metadata,
    };
  }

  /// Create from GitHub queue file
  factory QueueItemModel.fromQueueFile(String filename, Map<String, dynamic> content) {
    QueueItemType type;
    if (filename.startsWith('yt-')) {
      type = QueueItemType.youtube;
    } else if (filename.startsWith('pr-')) {
      type = QueueItemType.capture;
    } else if (filename.startsWith('out-')) {
      type = QueueItemType.output;
    } else {
      type = QueueItemType.capture;
    }

    return QueueItemModel(
      id: filename.replaceAll('.json', ''),
      type: type,
      title: content['title'] as String? ?? 'Untitled',
      subtitle: content['url'] as String? ?? content['content'] as String?,
      status: QueueItemStatus.pending,
      createdAt: content['created_at'] != null
          ? DateTime.parse(content['created_at'] as String)
          : DateTime.now(),
      metadata: content,
    );
  }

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

  QueueItemModel copyWith({
    String? id,
    QueueItemType? type,
    String? title,
    String? subtitle,
    QueueItemStatus? status,
    DateTime? createdAt,
    DateTime? processedAt,
    String? resultPath,
    String? errorMessage,
    Map<String, dynamic>? metadata,
  }) {
    return QueueItemModel(
      id: id ?? this.id,
      type: type ?? this.type,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      processedAt: processedAt ?? this.processedAt,
      resultPath: resultPath ?? this.resultPath,
      errorMessage: errorMessage ?? this.errorMessage,
      metadata: metadata ?? this.metadata,
    );
  }

  @override
  List<Object?> get props => [
        id,
        type,
        title,
        subtitle,
        status,
        createdAt,
        processedAt,
        resultPath,
        errorMessage,
        metadata,
      ];
}

/// Type of queue item
enum QueueItemType {
  youtube('YouTube Video', 'Video processing'),
  capture('Capture', 'Content capture'),
  output('Output', 'Output command');

  final String displayName;
  final String description;
  const QueueItemType(this.displayName, this.description);
}

/// Status of queue item
enum QueueItemStatus {
  pending('Pending', 'Waiting in queue'),
  processing('Processing', 'Being processed'),
  completed('Completed', 'Successfully processed'),
  failed('Failed', 'Processing failed');

  final String displayName;
  final String description;
  const QueueItemStatus(this.displayName, this.description);
}
