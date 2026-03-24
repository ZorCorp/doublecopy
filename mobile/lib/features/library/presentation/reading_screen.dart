import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme.dart';
import '../../../core/constants.dart';
import '../../../shared/services/github_service.dart';
import '../../../features/settings/data/vault_settings_provider.dart';
import '../data/library_repository.dart';
import '../domain/note_model.dart';

/// Provider for a single note by path
final noteProvider = FutureProvider.family<NoteModel?, String>((ref, notePath) async {
  // Decode the path (it was URL encoded for routing)
  final decodedPath = Uri.decodeComponent(notePath);

  // Get the vault config
  final vaultConfigAsync = ref.watch(effectiveVaultProvider);
  final vaultConfig = vaultConfigAsync.valueOrNull;

  if (vaultConfig == null) {
    return null;
  }

  final repository = LibraryRepository(
    github: ref.read(githubServiceProvider),
    owner: vaultConfig.owner,
    repo: vaultConfig.repo,
  );

  try {
    final note = await repository.fetchNote(decodedPath);
    return note;
  } catch (e) {
    print('DEBUG ReadingScreen: Failed to fetch note $decodedPath: $e');
    return null;
  }
});

/// Reading screen for viewing note content
class ReadingScreen extends ConsumerWidget {
  final String noteId;

  const ReadingScreen({super.key, required this.noteId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final noteAsync = ref.watch(noteProvider(noteId));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: noteAsync.maybeWhen(
        data: (note) => null, // _NoteContent has its own SliverAppBar
        orElse: () => AppBar(
          title: const Text('Loading...'),
        ),
      ),
      body: noteAsync.when(
        data: (note) {
          if (note == null) {
            return _buildNotFound(context, ref);
          }
          return _NoteContent(note: note);
        },
        loading: () => _buildLoading(context),
        error: (error, _) => _buildError(context, ref, error),
      ),
    );
  }

  Widget _buildLoading(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Loading note...'),
        ],
      ),
    );
  }

  Widget _buildNotFound(BuildContext context, WidgetRef ref) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.article_outlined,
            size: 64,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            'Note not found',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            'The note may have been moved or deleted.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => ref.invalidate(noteProvider(noteId)),
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildError(BuildContext context, WidgetRef ref, Object error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              'Failed to load note',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              error.toString(),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => ref.invalidate(noteProvider(noteId)),
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoteContent extends StatelessWidget {
  final NoteModel note;

  const _NoteContent({required this.note});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return CustomScrollView(
      slivers: [
        // App bar
        SliverAppBar(
          pinned: true,
          expandedHeight: 120,
          flexibleSpace: FlexibleSpaceBar(
            title: Text(
              note.title,
              style: const TextStyle(fontSize: 16),
            ),
            titlePadding: const EdgeInsets.only(left: 56, bottom: 16, right: 56),
          ),
          actions: [
            // Share button (native)
            IconButton(
              icon: const Icon(Icons.share),
              onPressed: () => _showShareMenu(context),
              tooltip: 'Share',
            ),
            // Output button (desktop queue)
            IconButton(
              icon: const Icon(Icons.upload),
              onPressed: () => _showOutputMenu(context),
              tooltip: 'Output',
            ),
          ],
        ),

        // Metadata
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.spacingMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Date and type
                Row(
                  children: [
                    Icon(
                      _getTypeIcon(),
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      note.type.displayName,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: AppTheme.spacingMd),
                    Icon(
                      Icons.calendar_today,
                      size: 14,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      note.formattedDate,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: AppTheme.spacingSm),

                // Tags
                if (note.tags.isNotEmpty)
                  Wrap(
                    spacing: AppTheme.spacingXs,
                    runSpacing: AppTheme.spacingXs,
                    children: note.tags.map((tag) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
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

                const SizedBox(height: AppTheme.spacingMd),
                const Divider(),
              ],
            ),
          ),
        ),

        // Content
        SliverPadding(
          padding: const EdgeInsets.all(AppTheme.spacingMd),
          sliver: SliverToBoxAdapter(
            child: MarkdownBody(
              data: note.content,
              styleSheet: MarkdownStyleSheet(
                h1: theme.textTheme.headlineLarge,
                h2: theme.textTheme.headlineMedium,
                h3: theme.textTheme.titleLarge,
                h4: theme.textTheme.titleMedium,
                p: theme.textTheme.bodyLarge,
                code: TextStyle(
                  backgroundColor: theme.colorScheme.surfaceVariant,
                  fontFamily: 'monospace',
                ),
                codeblockDecoration: BoxDecoration(
                  color: theme.colorScheme.surfaceVariant,
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                ),
                blockquoteDecoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(
                      color: theme.colorScheme.primary,
                      width: 4,
                    ),
                  ),
                ),
                blockquotePadding: const EdgeInsets.only(left: AppTheme.spacingMd),
              ),
              onTapLink: (text, href, title) {
                if (href != null) {
                  launchUrl(Uri.parse(href));
                }
              },
            ),
          ),
        ),
      ],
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

  void _showShareMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.content_copy),
              title: const Text('Copy Text'),
              onTap: () {
                Navigator.pop(context);
                // TODO: Copy to clipboard
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Copied to clipboard')),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('Copy Link'),
              onTap: () {
                Navigator.pop(context);
                // TODO: Copy vault link
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Link copied')),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.send),
              title: const Text('Send to...'),
              onTap: () {
                Navigator.pop(context);
                Share.share(
                  '${note.title}\n\n${note.content}',
                  subject: note.title,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showOutputMenu(BuildContext context) {
    final theme = Theme.of(context);

    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppTheme.spacingMd),
              child: Text(
                'Output Commands',
                style: theme.textTheme.titleMedium,
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.public),
              title: const Text('Publish to Web'),
              subtitle: const Text('Publish to GitHub Pages'),
              onTap: () {
                Navigator.pop(context);
                _queueOutputCommand(context, OutputCommand.publish);
              },
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('Generate Share Link'),
              subtitle: const Text('Create a shareable URL'),
              onTap: () {
                Navigator.pop(context);
                _queueOutputCommand(context, OutputCommand.share);
              },
            ),
            ListTile(
              leading: Icon(
                Icons.slideshow,
                color: theme.colorScheme.onSurface.withOpacity(0.4),
              ),
              title: Text(
                'Create Slides',
                style: TextStyle(
                  color: theme.colorScheme.onSurface.withOpacity(0.4),
                ),
              ),
              subtitle: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Coming Soon',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
              enabled: false,
            ),
          ],
        ),
      ),
    );
  }

  void _queueOutputCommand(BuildContext context, OutputCommand command) {
    // Show confirmation
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Queue ${command.displayName}?'),
        content: const Text(
          'This will queue the command for desktop processing. '
          'You can check the result on your sharehub later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              // TODO: Create queue file via GitHub API
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Queued: ${command.displayName}')),
              );
            },
            child: const Text('Queue'),
          ),
        ],
      ),
    );
  }
}
