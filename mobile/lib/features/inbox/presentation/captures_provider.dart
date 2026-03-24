import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants.dart';
import '../../../core/logger.dart';
import '../../../shared/services/connectivity_service.dart';
import '../../../shared/services/github_service.dart';
import '../../../shared/services/local_queue_service.dart';
import '../../../shared/services/vault_detector.dart';
import '../../settings/data/vault_settings_provider.dart';
import '../domain/capture_model.dart';

/// Provider for tracking newly created capture ID (for highlighting in inbox)
final newlyCapturedIdProvider = StateProvider<String?>((ref) => null);

/// Provider for recent captures (merged local + remote)
final recentCapturesProvider = FutureProvider<List<CaptureModel>>((ref) async {
  print('DEBUG recentCapturesProvider: Starting fetch...');
  final localQueue = ref.watch(localQueueServiceProvider);
  await localQueue.init();

  // Get local captures
  final localCaptures = await localQueue.getPendingCaptures();
  print('DEBUG recentCapturesProvider: Got ${localCaptures.length} local captures');
  for (var c in localCaptures) {
    print('DEBUG recentCapturesProvider: Local: id=${c.id}, title=${c.title}');
  }

  // Get vault config (dynamic)
  final vault = await ref.read(effectiveVaultProvider.future);
  if (vault == null) {
    print('DEBUG recentCapturesProvider: No vault configured, returning local only');
    return localCaptures;
  }
  print('DEBUG recentCapturesProvider: Using vault ${vault.owner}/${vault.repo}');

  // Try to fetch remote captures from GitHub PRs
  List<CaptureModel> remoteCaptures = [];
  try {
    final isConnected = await ref.read(connectivityServiceProvider).isConnected();
    if (isConnected) {
      final github = ref.read(githubServiceProvider);
      final prs = await github.listOpenCapturePRs(
        owner: vault.owner,
        repo: vault.repo,
      );

      // Convert PRs to CaptureModels
      remoteCaptures = prs.map((pr) => CaptureModel.fromGitHubPR(pr)).toList();
      print('DEBUG recentCapturesProvider: Got ${remoteCaptures.length} remote captures from GitHub');
      for (var c in remoteCaptures) {
        print('DEBUG recentCapturesProvider: Remote: id=${c.id}, title=${c.title}, pr=${c.metadata?['pr_number']}');
      }
      AppLogger.d('Fetched ${remoteCaptures.length} remote captures from GitHub');
    }
  } catch (e) {
    AppLogger.w('Failed to fetch remote captures', error: e);
    // Continue with local captures only
  }

  // Merge: local captures take precedence, add remote captures that aren't duplicates
  final localPrNumbers = localCaptures
      .where((c) => c.metadata?['pr_number'] != null)
      .map((c) => c.metadata!['pr_number'] as int)
      .toSet();

  final uniqueRemoteCaptures = remoteCaptures
      .where((c) => !localPrNumbers.contains(c.metadata?['pr_number']))
      .toList();

  // Combine and sort by creation date (newest first)
  final allCaptures = [...localCaptures, ...uniqueRemoteCaptures];
  allCaptures.sort((a, b) => b.createdAt.compareTo(a.createdAt));

  return allCaptures;
});

/// Notifier for managing captures
class CapturesNotifier extends StateNotifier<AsyncValue<List<CaptureModel>>> {
  final Ref _ref;

  CapturesNotifier(this._ref) : super(const AsyncValue.loading()) {
    loadCaptures();
  }

  /// Get the effective vault config, throws if not configured
  Future<VaultConfig> _getVault() async {
    final vault = await _ref.read(effectiveVaultProvider.future);
    if (vault == null) {
      throw Exception('No vault configured. Please select a vault in Settings.');
    }
    return vault;
  }

  Future<void> loadCaptures() async {
    state = const AsyncValue.loading();
    try {
      final localQueue = _ref.read(localQueueServiceProvider);
      await localQueue.init();
      final captures = await localQueue.getPendingCaptures();
      state = AsyncValue.data(captures);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Create a new capture
  Future<CaptureModel> createCapture({
    required String content,
    String? title,
    required CaptureType type,
    CaptureIntent intent = CaptureIntent.capture,
  }) async {
    final capture = CaptureModel.create(
      content: content,
      title: title,
      type: type,
      intent: intent,
    );

    // Save locally first
    final localQueue = _ref.read(localQueueServiceProvider);
    await localQueue.addCapture(capture);
    AppLogger.i('Created capture: ${capture.id}');

    // Try to sync if online
    final isConnected = await _ref.read(connectivityServiceProvider).isConnected();
    if (isConnected) {
      await _syncCapture(capture);
    }

    // Refresh list
    await loadCaptures();
    return capture;
  }

  /// Sync a capture to GitHub
  Future<void> _syncCapture(CaptureModel capture) async {
    try {
      final vault = await _getVault();
      final github = _ref.read(githubServiceProvider);

      // Create PR for capture
      final prData = await github.createPullRequest(
        owner: vault.owner,
        repo: vault.repo,
        title: capture.prTitle,
        body: capture.toPRBody(),
        labels: capture.prLabels,
      );

      // Extract PR info
      final prNumber = prData['number'] as int;
      final headRef = prData['head']?['ref'] as String?;

      // Update capture with PR info and synced status (keep in local for display)
      final localQueue = _ref.read(localQueueServiceProvider);
      final syncedCapture = capture.copyWith(
        status: CaptureStatus.synced,
        metadata: {
          ...?capture.metadata,
          'pr_number': prNumber,
          'pr_branch': headRef,
        },
      );
      await localQueue.updateCapture(syncedCapture);

      AppLogger.i('Synced capture to GitHub: ${capture.id} (PR #$prNumber) - kept in local with synced status');

      // Create/update marker file to signal desktop app
      await _updatePendingMarker();
    } catch (e) {
      AppLogger.e('Failed to sync capture', error: e);
      // Keep as pending for retry later
    }
  }

  /// Create/update marker file to signal desktop that PRs are pending
  Future<void> _updatePendingMarker() async {
    try {
      final vault = await _getVault();
      final github = _ref.read(githubServiceProvider);
      final timestamp = DateTime.now().toIso8601String();
      final content = 'pending_since: $timestamp\n';

      await github.createOrUpdateFile(
        owner: vault.owner,
        repo: vault.repo,
        path: '.doublecopy-pending',
        content: content,
        message: 'DoubleCopy: Mobile capture pending',
        branch: 'main',
      );

      AppLogger.i('Updated pending marker file');
    } catch (e) {
      AppLogger.w('Failed to update pending marker', error: e);
      // Non-critical - desktop can still poll manually
    }
  }

  /// Sync all pending captures
  Future<void> syncPendingCaptures() async {
    final localQueue = _ref.read(localQueueServiceProvider);
    final captures = await localQueue.getPendingCaptures();

    for (final capture in captures) {
      if (capture.status == CaptureStatus.pending) {
        await _syncCapture(capture);
      }
    }

    await loadCaptures();
  }

  /// Sync capture statuses with GitHub
  /// - Retry syncing pending captures that failed earlier
  /// - Check synced captures and remove those with closed/merged PRs
  /// Returns count of processed captures (synced + removed)
  Future<int> syncCaptureStatuses() async {
    final vault = await _getVault();
    final localQueue = _ref.read(localQueueServiceProvider);
    final github = _ref.read(githubServiceProvider);
    final captures = await localQueue.getPendingCaptures();

    if (captures.isEmpty) return 0;

    int processedCount = 0;

    for (final capture in captures) {
      if (capture.status == CaptureStatus.pending) {
        // Try to sync pending captures
        await _syncCapture(capture);
        processedCount++;
      } else if (capture.status == CaptureStatus.synced) {
        // Check if PR is still open - if closed/merged, remove from local
        final prNumber = capture.metadata?['pr_number'] as int?;
        if (prNumber != null) {
          try {
            final prData = await github.getPullRequest(
              owner: vault.owner,
              repo: vault.repo,
              prNumber: prNumber,
            );

            // PR doesn't exist or is closed/merged - remove from local
            if (prData == null || prData['state'] != 'open') {
              await localQueue.removeCapture(capture.id);
              AppLogger.i('Removed processed capture: ${capture.id} (PR #$prNumber was ${prData?['state'] ?? 'deleted'})');
              processedCount++;
            }
          } catch (e) {
            AppLogger.w('Failed to check PR status for ${capture.id}', error: e);
          }
        }
      }
    }

    if (processedCount > 0) {
      AppLogger.i('Processed $processedCount capture(s)');
    }

    await loadCaptures();
    return processedCount;
  }

  /// Delete a capture (and close PR on GitHub if synced)
  /// Pass prNumber directly if the capture is from remote (not in local queue)
  Future<void> deleteCapture(String id, {bool deleteFromGitHub = true, int? prNumber, String? prBranch}) async {
    print('DEBUG deleteCapture: Starting delete for id=$id, prNumber=$prNumber, prBranch=$prBranch');
    final localQueue = _ref.read(localQueueServiceProvider);

    // Get capture first to check if it has a PR (for local captures)
    final captures = await localQueue.getPendingCaptures();
    print('DEBUG deleteCapture: Found ${captures.length} captures in local queue');
    final capture = captures.where((c) => c.id == id).firstOrNull;
    print('DEBUG deleteCapture: Matching capture found in local: ${capture != null}');

    // Use passed PR info if capture not in local queue
    final effectivePrNumber = prNumber ?? capture?.metadata?['pr_number'] as int?;
    final effectivePrBranch = prBranch ?? capture?.metadata?['pr_branch'] as String?;
    print('DEBUG deleteCapture: Effective PR number=$effectivePrNumber, branch=$effectivePrBranch');

    // If has PR, close it on GitHub (works for both local and remote captures)
    if (deleteFromGitHub && effectivePrNumber != null) {
      try {
        final vault = await _getVault();
        final github = _ref.read(githubServiceProvider);

        // Close the PR
        print('DEBUG deleteCapture: Closing PR #$effectivePrNumber...');
        await github.closePullRequest(
          owner: vault.owner,
          repo: vault.repo,
          prNumber: effectivePrNumber,
        );
        print('DEBUG deleteCapture: PR closed successfully');

        // Delete the branch
        if (effectivePrBranch != null) {
          print('DEBUG deleteCapture: Deleting branch $effectivePrBranch...');
          await github.deleteBranch(
            owner: vault.owner,
            repo: vault.repo,
            branch: effectivePrBranch,
          );
          print('DEBUG deleteCapture: Branch deleted successfully');
        }

        AppLogger.i('Closed PR #$effectivePrNumber and deleted branch $effectivePrBranch');
      } catch (e) {
        print('DEBUG deleteCapture: GitHub error: $e');
        AppLogger.e('Failed to close PR on GitHub', error: e);
        // Continue with local deletion even if GitHub deletion fails
      }
    } else {
      print('DEBUG deleteCapture: No PR to close (effectivePrNumber=$effectivePrNumber)');
    }

    print('DEBUG deleteCapture: Removing from local queue...');
    await localQueue.removeCapture(id);
    print('DEBUG deleteCapture: Removed from local queue');

    print('DEBUG deleteCapture: Reloading captures...');
    await loadCaptures();
    print('DEBUG deleteCapture: Delete complete');
    AppLogger.i('Deleted capture: $id');
  }
}

/// Provider for captures notifier
final capturesNotifierProvider =
    StateNotifierProvider<CapturesNotifier, AsyncValue<List<CaptureModel>>>((ref) {
  return CapturesNotifier(ref);
});
