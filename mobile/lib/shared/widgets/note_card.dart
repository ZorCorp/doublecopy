import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/constants.dart';
import '../../features/inbox/domain/capture_model.dart';
import '../../features/library/domain/note_model.dart';

/// Card widget for displaying a note in the library
class NoteCard extends StatelessWidget {
  final NoteModel note;
  final VoidCallback? onTap;
  final VoidCallback? onMenuTap;

  const NoteCard({
    super.key,
    required this.note,
    this.onTap,
    this.onMenuTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thumbnail
            if (note.thumbnailUrl != null)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: CachedNetworkImage(
                  imageUrl: note.thumbnailUrl!,
                  fit: BoxFit.cover,
                  placeholder: (context, url) => Container(
                    color: theme.colorScheme.surfaceVariant,
                    child: const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                  errorWidget: (context, url, error) => Container(
                    color: theme.colorScheme.surfaceVariant,
                    child: Icon(
                      _getTypeIcon(),
                      size: 32,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),

            Padding(
              padding: const EdgeInsets.all(AppTheme.spacingMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Type badge
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTheme.spacingSm,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: _getTypeColor().withOpacity(0.2),
                          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _getTypeIcon(),
                              size: 12,
                              color: _getTypeColor(),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              note.type.displayName,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: _getTypeColor(),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      if (onMenuTap != null)
                        IconButton(
                          icon: const Icon(Icons.more_horiz, size: 20),
                          onPressed: onMenuTap,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),

                  const SizedBox(height: AppTheme.spacingSm),

                  // Title
                  Text(
                    note.title,
                    style: theme.textTheme.titleMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),

                  if (note.description != null) ...[
                    const SizedBox(height: AppTheme.spacingXs),
                    Text(
                      note.description!,
                      style: theme.textTheme.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],

                  const SizedBox(height: AppTheme.spacingSm),

                  // Tags
                  if (note.tags.isNotEmpty)
                    Wrap(
                      spacing: AppTheme.spacingXs,
                      runSpacing: AppTheme.spacingXs,
                      children: note.tags.take(3).map((tag) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceVariant,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            tag,
                            style: theme.textTheme.labelSmall,
                          ),
                        );
                      }).toList(),
                    ),

                  const SizedBox(height: AppTheme.spacingSm),

                  // Time
                  Text(
                    note.timeAgo,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getTypeIcon() {
    switch (note.type) {
      case NoteType.video:
        return Icons.play_circle_outline;
      case NoteType.article:
        return Icons.article_outlined;
      case NoteType.idea:
        return Icons.lightbulb_outline;
      case NoteType.repository:
        return Icons.code;
      case NoteType.studyGuide:
        return Icons.school_outlined;
    }
  }

  Color _getTypeColor() {
    switch (note.type) {
      case NoteType.video:
        return Colors.red;
      case NoteType.article:
        return Colors.blue;
      case NoteType.idea:
        return Colors.amber;
      case NoteType.repository:
        return Colors.purple;
      case NoteType.studyGuide:
        return Colors.green;
    }
  }
}

/// Card widget for displaying a capture in the inbox
class CaptureCard extends StatelessWidget {
  final CaptureModel capture;
  final VoidCallback? onTap;
  final VoidCallback? onMenuTap;
  final bool isHighlighted;

  const CaptureCard({
    super.key,
    required this.capture,
    this.onTap,
    this.onMenuTap,
    this.isHighlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      decoration: isHighlighted
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(AppTheme.radiusMd + 2),
              boxShadow: [
                BoxShadow(
                  color: theme.colorScheme.primary.withOpacity(0.4),
                  blurRadius: 12,
                  spreadRadius: 2,
                ),
              ],
            )
          : null,
      child: Card(
        shape: isHighlighted
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                side: BorderSide(
                  color: theme.colorScheme.primary,
                  width: 2,
                ),
              )
            : null,
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            // Main tappable content
            InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              child: Padding(
                padding: const EdgeInsets.all(AppTheme.spacingMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header row
                    Row(
                      children: [
                        // Intent icon
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: _getIntentColor().withOpacity(0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            capture.intent == CaptureIntent.capture ? '⚡' : '📋',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        const SizedBox(width: AppTheme.spacingSm),

                        // Type badge - flexible to prevent overflow
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppTheme.spacingSm,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceVariant,
                              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                            ),
                            child: Text(
                              capture.type.displayName,
                              style: theme.textTheme.labelSmall,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),

                        const SizedBox(width: AppTheme.spacingSm),

                        // Status indicator
                        _StatusIndicator(status: capture.status),

                        // Remote indicator (from another device)
                        if (capture.isRemote) ...[
                          const SizedBox(width: 4),
                          Icon(
                            Icons.cloud_outlined,
                            size: 14,
                            color: theme.colorScheme.primary.withOpacity(0.7),
                          ),
                        ],

                        // Spacer for menu button
                        if (onMenuTap != null)
                          const SizedBox(width: 36),
                      ],
                    ),

                    const SizedBox(height: AppTheme.spacingSm),

                    // Title
                    if (capture.title != null && capture.title!.isNotEmpty)
                      Text(
                        capture.title!,
                        style: theme.textTheme.titleMedium,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),

                    // Preview - only show if different from title
                    if (_shouldShowPreview()) ...[
                      const SizedBox(height: AppTheme.spacingXs),
                      Text(
                        capture.previewText,
                        style: theme.textTheme.bodySmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],

                    const SizedBox(height: AppTheme.spacingSm),

                    // Time
                    Text(
                      capture.timeAgo,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Menu button positioned on top
            if (onMenuTap != null)
              Positioned(
                top: AppTheme.spacingMd,
                right: AppTheme.spacingMd,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onMenuTap,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(
                        Icons.more_horiz,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Check if preview text should be shown (not duplicate of title)
  bool _shouldShowPreview() {
    final title = capture.title?.toLowerCase().trim() ?? '';
    final preview = capture.previewText.toLowerCase().trim();

    // Don't show if preview is empty
    if (preview.isEmpty) return false;

    // ALWAYS show preview if there's no title (ensures something is displayed)
    if (title.isEmpty) return true;

    // Don't show if preview starts with title or title starts with preview
    if (preview.startsWith(title) || title.startsWith(preview)) return false;

    // Don't show if they're very similar (one contains most of the other)
    if (title.isNotEmpty && preview.isNotEmpty) {
      // Check similarity - if either contains 80%+ of the other, skip
      final titleWords = title.split(RegExp(r'\s+')).where((w) => w.length > 2).toSet();
      final previewWords = preview.split(RegExp(r'\s+')).where((w) => w.length > 2).toSet();

      if (titleWords.isNotEmpty && previewWords.isNotEmpty) {
        final commonWords = titleWords.intersection(previewWords).length;
        final similarity = commonWords / titleWords.length;
        if (similarity > 0.7) return false;
      }
    }

    return true;
  }

  Color _getIntentColor() {
    return capture.intent == CaptureIntent.capture
        ? AppTheme.captureIntent
        : AppTheme.planIntent;
  }
}

class _StatusIndicator extends StatelessWidget {
  final CaptureStatus status;

  const _StatusIndicator({required this.status});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: _getStatusColor(),
      ),
    );
  }

  Color _getStatusColor() {
    switch (status) {
      case CaptureStatus.pending:
        return AppTheme.pendingStatus;
      case CaptureStatus.synced:
        return AppTheme.pendingStatus;
      case CaptureStatus.processing:
        return AppTheme.processingStatus;
      case CaptureStatus.completed:
        return AppTheme.completedStatus;
      case CaptureStatus.failed:
        return AppTheme.failedStatus;
    }
  }
}
