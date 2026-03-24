import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/offline_banner.dart';
import '../domain/queue_item_model.dart';

/// Provider for queue items
final queueItemsProvider = FutureProvider<List<QueueItemModel>>((ref) async {
  // TODO: Fetch from GitHub queue directory
  return [];
});

/// Queue screen showing pending items
class QueueScreen extends ConsumerWidget {
  const QueueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queueAsync = ref.watch(queueItemsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Queue'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(queueItemsProvider),
          ),
        ],
      ),
      body: Column(
        children: [
          const OfflineBanner(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(queueItemsProvider);
              },
              child: queueAsync.when(
                data: (items) => _buildContent(context, items),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => _buildError(context, ref, error),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context, List<QueueItemModel> items) {
    if (items.isEmpty) {
      return EmptyState.queue();
    }

    // Separate active and history
    final activeItems = items.where((i) =>
        i.status == QueueItemStatus.pending || i.status == QueueItemStatus.processing);
    final historyItems = items.where((i) =>
        i.status == QueueItemStatus.completed || i.status == QueueItemStatus.failed);

    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacingMd),
      children: [
        // Active section
        if (activeItems.isNotEmpty) ...[
          _SectionHeader(
            title: 'Active',
            count: activeItems.length,
          ),
          const SizedBox(height: AppTheme.spacingSm),
          ...activeItems.map((item) => _QueueItemCard(item: item)),
        ],

        // History section
        if (historyItems.isNotEmpty) ...[
          const SizedBox(height: AppTheme.spacingLg),
          _SectionHeader(
            title: 'History',
            count: historyItems.length,
          ),
          const SizedBox(height: AppTheme.spacingSm),
          ...historyItems.map((item) => _QueueItemCard(item: item)),
        ],
      ],
    );
  }

  Widget _buildError(BuildContext context, WidgetRef ref, Object error) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 48),
          const SizedBox(height: AppTheme.spacingMd),
          Text('Error: $error'),
          const SizedBox(height: AppTheme.spacingMd),
          ElevatedButton(
            onPressed: () => ref.invalidate(queueItemsProvider),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final int count;

  const _SectionHeader({required this.title, required this.count});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        Text(title, style: theme.textTheme.titleLarge),
        const SizedBox(width: AppTheme.spacingSm),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceVariant,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            count.toString(),
            style: theme.textTheme.labelSmall,
          ),
        ),
      ],
    );
  }
}

class _QueueItemCard extends StatelessWidget {
  final QueueItemModel item;

  const _QueueItemCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: AppTheme.spacingSm),
      child: ListTile(
        leading: _getLeadingIcon(),
        title: Text(
          item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          item.subtitle ?? item.type.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: _StatusBadge(status: item.status),
      ),
    );
  }

  Widget _getLeadingIcon() {
    IconData icon;
    Color color;

    switch (item.type) {
      case QueueItemType.youtube:
        icon = Icons.play_circle_outline;
        color = Colors.red;
        break;
      case QueueItemType.capture:
        icon = Icons.note_add_outlined;
        color = Colors.blue;
        break;
      case QueueItemType.output:
        icon = Icons.upload_outlined;
        color = Colors.green;
        break;
    }

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final QueueItemStatus status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    Color color;
    String label;

    switch (status) {
      case QueueItemStatus.pending:
        color = AppTheme.pendingStatus;
        label = 'Pending';
        break;
      case QueueItemStatus.processing:
        color = AppTheme.processingStatus;
        label = 'Processing';
        break;
      case QueueItemStatus.completed:
        color = AppTheme.completedStatus;
        label = 'Done';
        break;
      case QueueItemStatus.failed:
        color = AppTheme.failedStatus;
        label = 'Failed';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.2),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}
