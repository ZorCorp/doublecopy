import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Empty state widget for when lists have no items
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? buttonText;
  final VoidCallback? onButtonPressed;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.buttonText,
    this.onButtonPressed,
  });

  /// Empty inbox state
  factory EmptyState.inbox({VoidCallback? onCapture}) {
    return EmptyState(
      icon: Icons.inbox_outlined,
      title: 'No captures yet',
      subtitle: 'Tap + to capture your first idea',
      buttonText: 'Start Capturing',
      onButtonPressed: onCapture,
    );
  }

  /// Empty queue state
  factory EmptyState.queue() {
    return const EmptyState(
      icon: Icons.check_circle_outline,
      title: 'All caught up!',
      subtitle: 'No items waiting to be processed',
    );
  }

  /// Empty library state
  factory EmptyState.library({VoidCallback? onCapture}) {
    return EmptyState(
      icon: Icons.library_books_outlined,
      title: 'No notes yet',
      subtitle: 'Captured content will appear here after desktop processing',
      buttonText: 'Capture Something',
      onButtonPressed: onCapture,
    );
  }

  /// Empty search results
  factory EmptyState.searchResults() {
    return const EmptyState(
      icon: Icons.search_off,
      title: 'No results found',
      subtitle: 'Try a different search term',
    );
  }

  /// Offline state
  factory EmptyState.offline({VoidCallback? onRetry}) {
    return EmptyState(
      icon: Icons.cloud_off,
      title: 'You\'re offline',
      subtitle: 'Connect to the internet to sync your notes',
      buttonText: 'Retry',
      onButtonPressed: onRetry,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingXl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Icon
            Container(
              padding: const EdgeInsets.all(AppTheme.spacingLg),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceVariant,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 48,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),

            const SizedBox(height: AppTheme.spacingLg),

            // Title
            Text(
              title,
              style: theme.textTheme.headlineMedium,
              textAlign: TextAlign.center,
            ),

            const SizedBox(height: AppTheme.spacingSm),

            // Subtitle
            Text(
              subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),

            if (buttonText != null && onButtonPressed != null) ...[
              const SizedBox(height: AppTheme.spacingLg),

              // CTA Button
              ElevatedButton(
                onPressed: onButtonPressed,
                child: Text(buttonText!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
