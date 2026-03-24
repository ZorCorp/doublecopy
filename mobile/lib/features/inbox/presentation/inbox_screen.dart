import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/note_card.dart';
import '../../../shared/widgets/offline_banner.dart';
import '../domain/capture_model.dart';
import 'captures_provider.dart';

/// Inbox screen - home tab showing recent captures
class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _syncAnimationController;
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    _syncAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );
    // Auto-sync capture statuses when inbox is shown
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoSyncCaptureStatuses();

      final newId = ref.read(newlyCapturedIdProvider);
      if (newId != null) {
        // Show snackbar for new capture
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.check_circle, color: Colors.white),
                SizedBox(width: 8),
                Text('Capture saved successfully!'),
              ],
            ),
            backgroundColor: Theme.of(context).colorScheme.primary,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
        // Clear highlight after 5 seconds
        Future.delayed(const Duration(seconds: 5), () {
          if (mounted) {
            ref.read(newlyCapturedIdProvider.notifier).state = null;
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _syncAnimationController.dispose();
    super.dispose();
  }

  /// Auto-sync capture statuses from GitHub (silent, no snackbar)
  Future<void> _autoSyncCaptureStatuses() async {
    try {
      final removedCount = await ref.read(capturesNotifierProvider.notifier).syncCaptureStatuses();
      if (removedCount > 0) {
        ref.invalidate(recentCapturesProvider);
      }
    } catch (e) {
      // Silent fail - user can manually sync if needed
    }
  }

  @override
  Widget build(BuildContext context) {
    final capturesAsync = ref.watch(recentCapturesProvider);
    final newlyCapturedId = ref.watch(newlyCapturedIdProvider);

    // Start/stop animation based on loading state
    final isLoading = capturesAsync.isLoading || _isSyncing;
    if (isLoading) {
      _syncAnimationController.repeat();
    } else {
      _syncAnimationController.stop();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Inbox'),
        actions: [
          // Sync status indicator with animation
          AnimatedBuilder(
            animation: _syncAnimationController,
            builder: (context, child) {
              return IconButton(
                icon: Transform.rotate(
                  angle: _syncAnimationController.value * 2 * 3.14159,
                  child: const Icon(Icons.sync),
                ),
                onPressed: isLoading ? null : () async {
                  setState(() => _isSyncing = true);
                  try {
                    // Check GitHub for processed captures and remove them
                    final removedCount = await ref.read(capturesNotifierProvider.notifier).syncCaptureStatuses();
                    if (removedCount > 0 && mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('$removedCount capture(s) processed and removed'),
                          backgroundColor: Theme.of(context).colorScheme.primary,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                    ref.invalidate(recentCapturesProvider);
                  } finally {
                    if (mounted) setState(() => _isSyncing = false);
                  }
                },
              );
            },
          ),
          // Settings
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(AppRoutes.settings),
          ),
        ],
      ),
      body: Column(
        children: [
          const OfflineBanner(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                // Check GitHub for processed captures and remove them
                await ref.read(capturesNotifierProvider.notifier).syncCaptureStatuses();
                ref.invalidate(recentCapturesProvider);
              },
              child: capturesAsync.when(
                data: (captures) => _buildContent(context, captures, newlyCapturedId),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => _buildError(context, error),
              ),
            ),
          ),
        ],
      ),
      // FAB removed - using center capture button in bottom nav instead
    );
  }

  Widget _buildContent(BuildContext context, List<CaptureModel> captures, String? newlyCapturedId) {
    if (captures.isEmpty) {
      return EmptyState.inbox(
        onCapture: () => context.push(AppRoutes.compose),
      );
    }

    // Sort captures to put newly captured one first
    final sortedCaptures = List<CaptureModel>.from(captures);
    if (newlyCapturedId != null) {
      sortedCaptures.sort((a, b) {
        if (a.id == newlyCapturedId) return -1;
        if (b.id == newlyCapturedId) return 1;
        return b.createdAt.compareTo(a.createdAt);
      });
    }

    return CustomScrollView(
      slivers: [
        // Section header with count badge
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacingMd),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                Text(
                  'Recent Captures',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (newlyCapturedId != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'NEW',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        // Captures grid (masonry layout)
        SliverPadding(
          padding: const EdgeInsets.all(AppTheme.spacingMd),
          sliver: SliverMasonryGrid.count(
            crossAxisCount: 2,
            mainAxisSpacing: AppTheme.spacingMd,
            crossAxisSpacing: AppTheme.spacingMd,
            childCount: sortedCaptures.length,
            itemBuilder: (context, index) {
              final capture = sortedCaptures[index];
              final isNew = capture.id == newlyCapturedId;
              return CaptureCard(
                capture: capture,
                isHighlighted: isNew,
                onTap: () {
                  // TODO: Navigate to capture detail
                },
                onMenuTap: () {
                  _showCaptureMenu(context, capture);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildError(BuildContext context, Object error) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 48),
          const SizedBox(height: AppTheme.spacingMd),
          Text('Error: $error'),
          const SizedBox(height: AppTheme.spacingMd),
          ElevatedButton(
            onPressed: () => ref.invalidate(recentCapturesProvider),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  void _showCaptureMenu(BuildContext context, CaptureModel capture) {
    final hasPR = capture.metadata?['pr_number'] != null;

    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header with capture info
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      capture.prTitle,
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (hasPR)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'PR #${capture.metadata!['pr_number']}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text('Delete', style: TextStyle(color: Colors.red)),
              subtitle: hasPR
                  ? const Text('Will also close the PR on GitHub',
                      style: TextStyle(fontSize: 12))
                  : null,
              onTap: () {
                Navigator.pop(context);
                _showDeleteConfirmation(context, capture);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteConfirmation(BuildContext context, CaptureModel capture) {
    final hasPR = capture.metadata?['pr_number'] != null;
    final prNumber = capture.metadata?['pr_number'];

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Capture?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Are you sure you want to delete "${capture.prTitle}"?'),
            if (hasPR) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: Theme.of(context).colorScheme.onErrorContainer,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'This will also close PR #$prNumber on GitHub',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onErrorContainer,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(context);
              await _deleteCapture(capture);
            },
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteCapture(CaptureModel capture) async {
    try {
      // Show loading indicator
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
              Text(capture.metadata?['pr_number'] != null
                  ? 'Deleting capture and closing PR...'
                  : 'Deleting capture...'),
            ],
          ),
          duration: const Duration(seconds: 10),
        ),
      );

      await ref.read(capturesNotifierProvider.notifier).deleteCapture(
        capture.id,
        prNumber: capture.metadata?['pr_number'] as int?,
        prBranch: capture.metadata?['pr_branch'] as String?,
      );

      // Clear the snackbar and show success
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.white),
                const SizedBox(width: 8),
                Text(capture.metadata?['pr_number'] != null
                    ? 'Capture deleted and PR closed'
                    : 'Capture deleted'),
              ],
            ),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );

        // Refresh the list
        ref.invalidate(recentCapturesProvider);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    }
  }
}

