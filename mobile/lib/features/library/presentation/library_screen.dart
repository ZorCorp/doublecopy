import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme.dart';
import '../../../core/constants.dart';
import '../../../shared/services/github_service.dart';
import '../../../shared/services/vault_detector.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/note_card.dart';
import '../../../shared/widgets/offline_banner.dart';
import '../../../features/auth/presentation/auth_provider.dart';
import '../../../features/settings/data/vault_settings_provider.dart';
import '../data/library_repository.dart';
import '../domain/note_model.dart';

/// Cached library notes - returns cache immediately, refreshes in background
final libraryCacheProvider = StateProvider<List<NoteModel>?>((ref) => null);

/// Pagination state for library
class LibraryPaginationState {
  final List<NoteModel> notes;
  final bool hasMore;
  final bool isLoadingMore;
  final int totalCount;

  const LibraryPaginationState({
    this.notes = const [],
    this.hasMore = true,
    this.isLoadingMore = false,
    this.totalCount = 0,
  });

  LibraryPaginationState copyWith({
    List<NoteModel>? notes,
    bool? hasMore,
    bool? isLoadingMore,
    int? totalCount,
  }) {
    return LibraryPaginationState(
      notes: notes ?? this.notes,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      totalCount: totalCount ?? this.totalCount,
    );
  }
}

/// Provider for pagination state
final libraryPaginationProvider = StateProvider<LibraryPaginationState>((ref) => const LibraryPaginationState());

/// Provider for library notes - uses cache-first strategy
final libraryNotesProvider = FutureProvider<List<NoteModel>>((ref) async {
  print('DEBUG Library: libraryNotesProvider called');
  final authAsync = ref.watch(authStateProvider);

  // Handle loading state
  if (authAsync.isLoading) {
    print('DEBUG Library: Auth state is loading, waiting...');
    return [];
  }

  // Handle error state
  if (authAsync.hasError) {
    print('DEBUG Library: Auth state has error: ${authAsync.error}');
    return [];
  }

  final authState = authAsync.valueOrNull;

  // Return empty if not authenticated
  if (authState == null || !authState.isAuthenticated) {
    print('DEBUG Library: Not authenticated (authState: $authState, isAuth: ${authState?.isAuthenticated})');
    return [];
  }

  print('DEBUG Library: Authenticated as ${authState.user?.login}, token: ${authState.accessToken?.substring(0, 10)}...');

  // Skip API calls for debug token (it won't work with GitHub API)
  if (authState.accessToken == 'debug-token-for-testing') {
    print('DEBUG Library: Debug token, returning mock data');
    return _getMockNotes();
  }

  // Get effective vault (manual selection or auto-detected)
  print('DEBUG Library: Getting effective vault...');
  final vaultConfigAsync = ref.watch(effectiveVaultProvider);
  final vaultConfig = vaultConfigAsync.valueOrNull;

  if (vaultConfig == null) {
    print('DEBUG Library: No vault configured, returning empty');
    return [];
  }

  final repository = LibraryRepository(
    github: ref.read(githubServiceProvider),
    owner: vaultConfig.owner,
    repo: vaultConfig.repo,
  );

  // Try to return cached data first
  final cachedNotes = await repository.getCachedNotes();
  if (cachedNotes != null && cachedNotes.isNotEmpty) {
    print('DEBUG Library: Returning ${cachedNotes.length} cached notes, will refresh in background');

    // Update cache provider for immediate UI
    ref.read(libraryCacheProvider.notifier).state = cachedNotes;

    // Refresh in background (don't await)
    _refreshInBackground(ref, repository);

    return cachedNotes;
  }

  // No cache, fetch fresh (use lazy loading for speed)
  print('DEBUG Library: No cache, fetching fresh with lazy loading...');
  try {
    // Fetch initial page (20 items)
    final notes = await repository.fetchNotesLazy(offset: 0, limit: 20);
    final totalCount = repository.totalNotesCount;
    print('DEBUG Library: Fetched ${notes.length} notes (lazy), total available: $totalCount');

    // Update pagination state
    ref.read(libraryPaginationProvider.notifier).state = LibraryPaginationState(
      notes: notes,
      hasMore: notes.length < totalCount,
      isLoadingMore: false,
      totalCount: totalCount,
    );

    // If we got metadata, now fetch full content for first 10 in background
    if (notes.isNotEmpty) {
      _loadContentInBackground(ref, repository, notes);
    }

    return notes;
  } catch (e, st) {
    print('DEBUG Library: Error fetching notes: $e');
    print('DEBUG Library: Stack trace: $st');
    rethrow;
  }
});

/// Load more notes for infinite scroll
Future<void> loadMoreNotes(WidgetRef ref) async {
  final paginationState = ref.read(libraryPaginationProvider);

  // Don't load if already loading or no more items
  if (paginationState.isLoadingMore || !paginationState.hasMore) {
    print('DEBUG Library: Skip loadMore (isLoading=${paginationState.isLoadingMore}, hasMore=${paginationState.hasMore})');
    return;
  }

  final authAsync = ref.read(authStateProvider);
  final authState = authAsync.valueOrNull;
  if (authState == null || !authState.isAuthenticated) return;

  final vaultConfigAsync = ref.read(effectiveVaultProvider);
  final vaultConfig = vaultConfigAsync.valueOrNull;
  if (vaultConfig == null) return;

  // Mark as loading
  ref.read(libraryPaginationProvider.notifier).state = paginationState.copyWith(isLoadingMore: true);

  try {
    final repository = LibraryRepository(
      github: ref.read(githubServiceProvider),
      owner: vaultConfig.owner,
      repo: vaultConfig.repo,
    );

    final currentCount = paginationState.notes.length;
    print('DEBUG Library: Loading more notes from offset $currentCount');

    final moreNotes = await repository.fetchNotesLazy(offset: currentCount, limit: 20);
    final totalCount = repository.totalNotesCount;

    // Combine with existing notes
    final allNotes = [...paginationState.notes, ...moreNotes];

    ref.read(libraryPaginationProvider.notifier).state = LibraryPaginationState(
      notes: allNotes,
      hasMore: allNotes.length < totalCount,
      isLoadingMore: false,
      totalCount: totalCount,
    );

    // Update cache provider for filtered view
    ref.read(libraryCacheProvider.notifier).state = allNotes;

    print('DEBUG Library: Loaded ${moreNotes.length} more notes, total now: ${allNotes.length}/$totalCount');
  } catch (e) {
    print('DEBUG Library: Error loading more: $e');
    ref.read(libraryPaginationProvider.notifier).state = paginationState.copyWith(isLoadingMore: false);
  }
}

/// Refresh notes in background (uses lazy loading for speed)
void _refreshInBackground(Ref ref, LibraryRepository repository) async {
  try {
    print('DEBUG Library: Background refresh started (lazy)');
    final freshNotes = await repository.fetchNotesLazy();

    // Already sorted by fetchNotesLazy, but ensure consistency
    freshNotes.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    print('DEBUG Library: Background refresh got ${freshNotes.length} notes in ~2s');
    if (freshNotes.isNotEmpty) {
      print('DEBUG Library: First note: ${freshNotes.first.title} (${freshNotes.first.createdAt})');
    }
    ref.read(libraryCacheProvider.notifier).state = freshNotes;
  } catch (e) {
    print('DEBUG Library: Background refresh failed: $e');
  }
}

/// Load full content for notes in background
void _loadContentInBackground(Ref ref, LibraryRepository repository, List<NoteModel> notes) async {
  try {
    print('DEBUG Library: Loading content for first 10 notes in background');
    final notesWithContent = <NoteModel>[];
    for (final note in notes.take(10)) {
      try {
        final fullNote = await repository.fetchNoteContent(note);
        notesWithContent.add(fullNote);
      } catch (e) {
        notesWithContent.add(note); // Keep metadata-only note
      }
    }
    // Add remaining notes without content
    notesWithContent.addAll(notes.skip(10));

    // Sort by createdAt (newest first) to ensure consistent ordering
    notesWithContent.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    await repository.cacheNotes(notesWithContent);
    ref.read(libraryCacheProvider.notifier).state = notesWithContent;
    print('DEBUG Library: Background content load complete (${notesWithContent.length} notes, sorted)');
  } catch (e) {
    print('DEBUG Library: Background content load failed: $e');
  }
}

/// Mock notes for debug/testing mode
List<NoteModel> _getMockNotes() {
  return [
    NoteModel(
      path: '2025-01-15-claude-code-features.md',
      title: 'Claude Code Features Overview',
      content: 'A comprehensive guide to Claude Code CLI features...',
      tags: ['AI', 'Claude', 'productivity', 'video'],
      type: NoteType.video,
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
      modifiedAt: DateTime.now().subtract(const Duration(hours: 2)),
      thumbnailUrl: 'https://img.youtube.com/vi/dQw4w9WgXcQ/maxresdefault.jpg',
      description: 'Learn about the powerful features of Claude Code CLI including MCP servers, slash commands, and more.',
    ),
    NoteModel(
      path: '2025-01-14-flutter-architecture.md',
      title: 'Flutter Clean Architecture',
      content: 'Best practices for structuring Flutter applications...',
      tags: ['Flutter', 'architecture', 'article'],
      type: NoteType.article,
      createdAt: DateTime.now().subtract(const Duration(days: 2)),
      modifiedAt: DateTime.now().subtract(const Duration(days: 1)),
      description: 'A deep dive into clean architecture patterns for Flutter mobile development.',
    ),
    NoteModel(
      path: '2025-01-13-doublecopy-idea.md',
      title: 'DoubleCopy Mobile App Concept',
      content: 'Initial idea for DoubleCopy mobile capture app...',
      tags: ['idea', 'projects', 'mobile'],
      type: NoteType.idea,
      createdAt: DateTime.now().subtract(const Duration(days: 3)),
      modifiedAt: DateTime.now().subtract(const Duration(days: 2)),
      description: 'Brainstorming ideas for mobile capture workflow using GitHub PRs.',
    ),
    NoteModel(
      path: '2025-01-12-riverpod-study-guide.md',
      title: 'Riverpod State Management Study Guide',
      content: 'Complete study guide for Riverpod...',
      tags: ['Flutter', 'Riverpod', 'study-guide'],
      type: NoteType.studyGuide,
      createdAt: DateTime.now().subtract(const Duration(days: 4)),
      modifiedAt: DateTime.now().subtract(const Duration(days: 3)),
      description: 'Comprehensive study guide covering Riverpod providers, notifiers, and best practices.',
    ),
    NoteModel(
      path: '2025-01-11-mcp-servers-repo.md',
      title: 'MCP Servers Repository Analysis',
      content: 'Analysis of the official MCP servers repo...',
      tags: ['repository', 'MCP', 'AI'],
      type: NoteType.repository,
      createdAt: DateTime.now().subtract(const Duration(days: 5)),
      modifiedAt: DateTime.now().subtract(const Duration(days: 4)),
      description: 'Deep dive into the Model Context Protocol servers implementation.',
    ),
  ];
}

/// Provider for search query
final searchQueryProvider = StateProvider<String>((ref) => '');

/// Provider for GitHub search results (searches actual content in repo)
final githubSearchProvider = FutureProvider.autoDispose<List<NoteModel>>((ref) async {
  final query = ref.watch(searchQueryProvider);
  if (query.isEmpty || query.length < 2) return [];

  final authAsync = ref.watch(authStateProvider);
  final authState = authAsync.valueOrNull;
  if (authState == null || !authState.isAuthenticated) return [];
  if (authState.accessToken == 'debug-token-for-testing') return [];

  final vaultConfigAsync = ref.watch(effectiveVaultProvider);
  final vaultConfig = vaultConfigAsync.valueOrNull;
  if (vaultConfig == null) return [];

  final repository = LibraryRepository(
    github: ref.read(githubServiceProvider),
    owner: vaultConfig.owner,
    repo: vaultConfig.repo,
  );

  print('DEBUG Search: Searching GitHub for "$query"');
  final startTime = DateTime.now();
  final results = await repository.searchNotes(query);
  final elapsed = DateTime.now().difference(startTime).inMilliseconds;
  print('DEBUG Search: Found ${results.length} results in ${elapsed}ms');
  return results;
});

/// Provider for selected filter tags
final selectedTagsProvider = StateProvider<List<String>>((ref) => []);

/// Sort options for library notes
enum LibrarySortOption {
  dateDesc('Date (Newest)', Icons.arrow_downward),
  dateAsc('Date (Oldest)', Icons.arrow_upward),
  titleAsc('Title (A-Z)', Icons.sort_by_alpha),
  titleDesc('Title (Z-A)', Icons.sort_by_alpha);

  final String label;
  final IconData icon;

  const LibrarySortOption(this.label, this.icon);
}

/// Provider for sort selection
final librarySortProvider = StateProvider<LibrarySortOption>((ref) => LibrarySortOption.dateDesc);

/// View mode for library
enum LibraryViewMode { grid, list }

/// Provider for view mode selection
final libraryViewModeProvider = StateProvider<LibraryViewMode>((ref) => LibraryViewMode.grid);

/// Filtered notes provider - watches both libraryNotesProvider and libraryCacheProvider
/// This ensures UI updates when background refresh completes
/// For text search, uses GitHub search API to search actual content in repo
final filteredNotesProvider = Provider<AsyncValue<List<NoteModel>>>((ref) {
  final notesAsync = ref.watch(libraryNotesProvider);
  final cachedNotes = ref.watch(libraryCacheProvider);
  final query = ref.watch(searchQueryProvider);
  final selectedTags = ref.watch(selectedTagsProvider);
  final sortOption = ref.watch(librarySortProvider);

  // If there's a search query, use GitHub search API
  if (query.isNotEmpty && query.length >= 2) {
    final searchAsync = ref.watch(githubSearchProvider);
    return searchAsync.whenData((searchResults) {
      var filtered = searchResults.toList();

      // Apply tag filter to search results
      if (selectedTags.isNotEmpty) {
        filtered = filtered.where((note) {
          final matchesTags = selectedTags.any((tag) =>
              note.tags.any((noteTag) => noteTag.toLowerCase() == tag.toLowerCase()));
          final matchesType = selectedTags.any((tag) {
            final tagLower = tag.toLowerCase();
            switch (tagLower) {
              case 'video': return note.type == NoteType.video;
              case 'article': return note.type == NoteType.article;
              case 'idea': return note.type == NoteType.idea;
              case 'study-guide': return note.type == NoteType.studyGuide;
              case 'repository': return note.type == NoteType.repository;
              default: return false;
            }
          });
          return matchesTags || matchesType;
        }).toList();
      }

      // Apply sorting
      switch (sortOption) {
        case LibrarySortOption.dateDesc:
          filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          break;
        case LibrarySortOption.dateAsc:
          filtered.sort((a, b) => a.createdAt.compareTo(b.createdAt));
          break;
        case LibrarySortOption.titleAsc:
          filtered.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
          break;
        case LibrarySortOption.titleDesc:
          filtered.sort((a, b) => b.title.toLowerCase().compareTo(a.title.toLowerCase()));
          break;
      }

      print('DEBUG filteredNotes: GitHub search returned ${filtered.length} results for "$query"');
      return filtered;
    });
  }

  // No search query - use cached notes with local filtering
  return notesAsync.whenData((providerNotes) {
    // Use cached notes if available (updated by background refresh)
    // Otherwise fall back to the provider data
    final notes = cachedNotes ?? providerNotes;
    var filtered = notes.toList(); // Create mutable copy

    // Filter by search query (local - only for title/tags since lazy loaded)
    if (query.isNotEmpty) {
      final lowerQuery = query.toLowerCase();
      filtered = filtered.where((note) {
        return note.title.toLowerCase().contains(lowerQuery) ||
            note.tags.any((tag) => tag.toLowerCase().contains(lowerQuery));
      }).toList();
    }

    // Filter by tags (OR logic - matches any selected tag)
    // Also matches note type for type-based tags (video, article, idea, etc.)
    if (selectedTags.isNotEmpty) {
      filtered = filtered.where((note) {
        // Check if any selected tag matches note tags
        final matchesTags = selectedTags.any((tag) =>
            note.tags.any((noteTag) => noteTag.toLowerCase() == tag.toLowerCase()));

        // Also check if selected tag matches note type
        final matchesType = selectedTags.any((tag) {
          final tagLower = tag.toLowerCase();
          switch (tagLower) {
            case 'video':
              return note.type == NoteType.video;
            case 'article':
              return note.type == NoteType.article;
            case 'idea':
              return note.type == NoteType.idea;
            case 'study-guide':
              return note.type == NoteType.studyGuide;
            case 'repository':
              return note.type == NoteType.repository;
            default:
              return false;
          }
        });

        return matchesTags || matchesType;
      }).toList();
    }

    // Apply sorting
    switch (sortOption) {
      case LibrarySortOption.dateDesc:
        filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
      case LibrarySortOption.dateAsc:
        filtered.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        break;
      case LibrarySortOption.titleAsc:
        filtered.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        break;
      case LibrarySortOption.titleDesc:
        filtered.sort((a, b) => b.title.toLowerCase().compareTo(a.title.toLowerCase()));
        break;
    }

    // Debug: Print first few notes after sorting
    if (filtered.isNotEmpty) {
      print('DEBUG filteredNotes: After sorting (${sortOption.name}):');
      for (var i = 0; i < filtered.take(5).length; i++) {
        print('DEBUG filteredNotes:   [$i] ${filtered[i].title} -> ${filtered[i].createdAt}');
      }
    }

    return filtered;
  });
});

/// Library screen showing processed notes
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen>
    with SingleTickerProviderStateMixin {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  bool _isSearching = false;
  bool _isRefreshing = false;
  late AnimationController _refreshAnimationController;

  @override
  void initState() {
    super.initState();
    _refreshAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    _refreshAnimationController.dispose();
    super.dispose();
  }

  void _onScroll() {
    // Load more when user scrolls within 200px of the bottom
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      loadMoreNotes(ref);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notesAsync = ref.watch(filteredNotesProvider);
    final selectedTags = ref.watch(selectedTagsProvider);
    final viewMode = ref.watch(libraryViewModeProvider);

    // Control animation based on loading state
    final isLoading = notesAsync.isLoading || _isRefreshing;
    if (isLoading) {
      _refreshAnimationController.repeat();
    } else {
      _refreshAnimationController.stop();
    }

    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchController,
                decoration: const InputDecoration(
                  hintText: 'Search notes...',
                  border: InputBorder.none,
                ),
                autofocus: true,
                onChanged: (value) {
                  ref.read(searchQueryProvider.notifier).state = value;
                },
              )
            : const Text('Library'),
        actions: [
          // When searching: only show close button
          if (_isSearching)
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () {
                setState(() {
                  _isSearching = false;
                  _searchController.clear();
                  ref.read(searchQueryProvider.notifier).state = '';
                });
              },
            ),

          // When not searching: show all buttons
          if (!_isSearching) ...[
            // Search button
            IconButton(
              icon: const Icon(Icons.search),
              onPressed: () {
                setState(() {
                  _isSearching = true;
                });
              },
            ),
            // View mode toggle
            IconButton(
              icon: Icon(viewMode == LibraryViewMode.grid
                  ? Icons.view_list
                  : Icons.grid_view),
              tooltip: viewMode == LibraryViewMode.grid ? 'List view' : 'Grid view',
              onPressed: () {
                ref.read(libraryViewModeProvider.notifier).state =
                    viewMode == LibraryViewMode.grid
                        ? LibraryViewMode.list
                        : LibraryViewMode.grid;
              },
            ),
            // Sort button
            PopupMenuButton<LibrarySortOption>(
              icon: const Icon(Icons.sort),
              tooltip: 'Sort',
              onSelected: (option) {
                ref.read(librarySortProvider.notifier).state = option;
              },
              itemBuilder: (context) => LibrarySortOption.values.map((option) {
                final isSelected = ref.read(librarySortProvider) == option;
                return PopupMenuItem(
                  value: option,
                  child: Row(
                    children: [
                      Icon(
                        option.icon,
                        size: 20,
                        color: isSelected
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        option.label,
                        style: TextStyle(
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          color: isSelected ? Theme.of(context).colorScheme.primary : null,
                        ),
                      ),
                      if (isSelected) ...[
                        const Spacer(),
                        Icon(
                          Icons.check,
                          size: 18,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ],
                    ],
                  ),
                );
              }).toList(),
            ),
            // Animated refresh button that clears cache
            AnimatedBuilder(
              animation: _refreshAnimationController,
              builder: (context, child) {
                return IconButton(
                  icon: Transform.rotate(
                    angle: _refreshAnimationController.value * 2 * 3.14159,
                    child: const Icon(Icons.refresh),
                  ),
                  onPressed: isLoading ? null : () async {
                    setState(() => _isRefreshing = true);
                    try {
                      // Get vault config for cache key
                      final vaultConfig = ref.read(effectiveVaultProvider).valueOrNull;
                      if (vaultConfig != null) {
                        // Clear cache to force fresh fetch
                        final repository = LibraryRepository(
                          github: ref.read(githubServiceProvider),
                          owner: vaultConfig.owner,
                          repo: vaultConfig.repo,
                        );
                        await repository.clearCache();
                        repository.clearFileCache(); // Clear file list cache for pagination
                        print('DEBUG Library: Cache cleared, fetching fresh data');
                      }
                      // Clear in-memory cache too so UI shows fresh data
                      ref.read(libraryCacheProvider.notifier).state = null;
                      // Reset pagination state
                      ref.read(libraryPaginationProvider.notifier).state = const LibraryPaginationState();
                      // Now invalidate to trigger fresh fetch
                      ref.invalidate(libraryNotesProvider);
                    } finally {
                      if (mounted) setState(() => _isRefreshing = false);
                    }
                  },
                );
              },
            ),
            // Settings button
            IconButton(
              icon: const Icon(Icons.settings),
              onPressed: () => context.go(AppRoutes.settings),
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          const OfflineBanner(),

          // Filter chips
          if (!_isSearching)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.spacingMd,
                vertical: AppTheme.spacingSm,
              ),
              child: Row(
                children: [
                  _FilterChip(
                    label: 'All',
                    isSelected: selectedTags.isEmpty,
                    onSelected: () {
                      ref.read(selectedTagsProvider.notifier).state = [];
                    },
                  ),
                  ..._commonTags.map((tag) => _FilterChip(
                        label: tag,
                        isSelected: selectedTags.contains(tag),
                        onSelected: () {
                          final current = ref.read(selectedTagsProvider);
                          // Type filters (first 5) are exclusive - clicking one deselects others
                          final typeFilters = ['video', 'article', 'idea', 'study-guide', 'repository'];
                          final isTypeFilter = typeFilters.contains(tag);

                          if (current.contains(tag)) {
                            // Deselect - remove the tag
                            ref.read(selectedTagsProvider.notifier).state =
                                current.where((t) => t != tag).toList();
                          } else if (isTypeFilter) {
                            // Type filter: replace other type filters, keep non-type filters
                            final nonTypeFilters = current.where((t) => !typeFilters.contains(t)).toList();
                            ref.read(selectedTagsProvider.notifier).state = [...nonTypeFilters, tag];
                          } else {
                            // Non-type filter: just add to list
                            ref.read(selectedTagsProvider.notifier).state = [...current, tag];
                          }
                        },
                      )),
                ],
              ),
            ),

          // Notes grid with progressive loading
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                // Clear cache to force fresh fetch
                final vaultConfig = ref.read(effectiveVaultProvider).valueOrNull;
                if (vaultConfig != null) {
                  final repository = LibraryRepository(
                    github: ref.read(githubServiceProvider),
                    owner: vaultConfig.owner,
                    repo: vaultConfig.repo,
                  );
                  await repository.clearCache();
                  repository.clearFileCache(); // Clear file list cache for pagination
                }
                // Clear in-memory cache too
                ref.read(libraryCacheProvider.notifier).state = null;
                // Reset pagination state
                ref.read(libraryPaginationProvider.notifier).state = const LibraryPaginationState();
                ref.invalidate(libraryNotesProvider);
              },
              child: notesAsync.when(
                data: (notes) => _buildContent(context, notes),
                loading: () => _buildSkeletonGrid(),
                error: (error, _) => _buildError(context, ref, error),
                // Show previous data while loading new data
                skipLoadingOnRefresh: true,
                skipLoadingOnReload: true,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Build skeleton loading grid for progressive UX
  Widget _buildSkeletonGrid() {
    return MasonryGridView.count(
      crossAxisCount: 2,
      mainAxisSpacing: AppTheme.spacingMd,
      crossAxisSpacing: AppTheme.spacingMd,
      padding: const EdgeInsets.all(AppTheme.spacingMd),
      itemCount: 6, // Show 6 skeleton cards
      itemBuilder: (context, index) {
        return _SkeletonNoteCard(
          height: index.isEven ? 180.0 : 220.0, // Varying heights
        );
      },
    );
  }

  Widget _buildContent(BuildContext context, List<NoteModel> notes) {
    if (notes.isEmpty) {
      final query = ref.read(searchQueryProvider);
      if (query.isNotEmpty) {
        return EmptyState.searchResults();
      }
      return EmptyState.library(
        onCapture: () => context.push('/compose'),
      );
    }

    final viewMode = ref.watch(libraryViewModeProvider);

    if (viewMode == LibraryViewMode.list) {
      return _buildListView(context, notes);
    }

    final paginationState = ref.watch(libraryPaginationProvider);
    final showLoadingMore = paginationState.isLoadingMore;
    final hasMore = paginationState.hasMore;
    // Add 1 for loading indicator at the end if there's more to load
    final itemCount = notes.length + (hasMore ? 1 : 0);

    return MasonryGridView.count(
      controller: _scrollController,
      crossAxisCount: 2,
      mainAxisSpacing: AppTheme.spacingMd,
      crossAxisSpacing: AppTheme.spacingMd,
      padding: const EdgeInsets.all(AppTheme.spacingMd),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        // Show loading indicator at the end
        if (index >= notes.length) {
          return Padding(
            padding: const EdgeInsets.all(AppTheme.spacingMd),
            child: Center(
              child: showLoadingMore
                  ? const CircularProgressIndicator(strokeWidth: 2)
                  : TextButton(
                      onPressed: () => loadMoreNotes(ref),
                      child: const Text('Load more'),
                    ),
            ),
          );
        }

        final note = notes[index];
        return NoteCard(
          note: note,
          onTap: () {
            context.push('/reading/${Uri.encodeComponent(note.path)}');
          },
          onMenuTap: () => _showNoteMenu(context, note),
        );
      },
    );
  }

  Widget _buildListView(BuildContext context, List<NoteModel> notes) {
    final paginationState = ref.watch(libraryPaginationProvider);
    final showLoadingMore = paginationState.isLoadingMore;
    final hasMore = paginationState.hasMore;
    // Add 1 for loading indicator at the end if there's more to load
    final itemCount = notes.length + (hasMore ? 1 : 0);

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(AppTheme.spacingMd),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        // Show loading indicator at the end
        if (index >= notes.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: AppTheme.spacingMd),
            child: Center(
              child: showLoadingMore
                  ? const CircularProgressIndicator(strokeWidth: 2)
                  : TextButton(
                      onPressed: () => loadMoreNotes(ref),
                      child: const Text('Load more'),
                    ),
            ),
          );
        }

        final note = notes[index];
        return _NoteListItem(
          note: note,
          onTap: () {
            context.push('/reading/${Uri.encodeComponent(note.path)}');
          },
          onMenuTap: () => _showNoteMenu(context, note),
        );
      },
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
            onPressed: () => ref.invalidate(libraryNotesProvider),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  void _showNoteMenu(BuildContext context, NoteModel note) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.share),
              title: const Text('Share'),
              onTap: () {
                Navigator.pop(context);
                // TODO: Native share
              },
            ),
            ListTile(
              leading: const Icon(Icons.upload),
              title: const Text('Output'),
              subtitle: const Text('Publish, Share Link, etc.'),
              onTap: () {
                Navigator.pop(context);
                _showOutputMenu(context, note);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showOutputMenu(BuildContext context, NoteModel note) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.public),
              title: const Text('Publish to Web'),
              onTap: () {
                Navigator.pop(context);
                // TODO: Queue publish command
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Queued for publishing')),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('Generate Share Link'),
              onTap: () {
                Navigator.pop(context);
                // TODO: Queue share command
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Queued for share link')),
                );
              },
            ),
            ListTile(
              leading: Icon(Icons.slideshow, color: Colors.grey.withOpacity(0.5)),
              title: Text(
                'Create Slides',
                style: TextStyle(color: Colors.grey.withOpacity(0.5)),
              ),
              subtitle: Text(
                'Coming Soon',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              onTap: null,
            ),
          ],
        ),
      ),
    );
  }

  static const _commonTags = [
    'video',
    'article',
    'idea',
    'study-guide',
    'repository',
    'AI',
    'productivity',
  ];
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onSelected;

  const _FilterChip({
    required this.label,
    required this.isSelected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: AppTheme.spacingSm),
      child: FilterChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (_) => onSelected(),
      ),
    );
  }
}

/// Skeleton loading card for progressive loading UX
class _SkeletonNoteCard extends StatelessWidget {
  final double height;

  const _SkeletonNoteCard({required this.height});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark ? Colors.grey.shade800 : Colors.grey.shade300;
    final highlightColor = isDark ? Colors.grey.shade700 : Colors.grey.shade100;

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: baseColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title skeleton
            Container(
              height: 16,
              width: double.infinity,
              decoration: BoxDecoration(
                color: highlightColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: AppTheme.spacingSm),
            // Subtitle skeleton
            Container(
              height: 12,
              width: 100,
              decoration: BoxDecoration(
                color: highlightColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const Spacer(),
            // Tags skeleton
            Row(
              children: [
                Container(
                  height: 20,
                  width: 50,
                  decoration: BoxDecoration(
                    color: highlightColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(width: AppTheme.spacingSm),
                Container(
                  height: 20,
                  width: 40,
                  decoration: BoxDecoration(
                    color: highlightColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// List view item for notes - compact single-line design
class _NoteListItem extends StatelessWidget {
  final NoteModel note;
  final VoidCallback onTap;
  final VoidCallback onMenuTap;

  const _NoteListItem({
    required this.note,
    required this.onTap,
    required this.onMenuTap,
  });

  IconData _getTypeIcon() {
    switch (note.type) {
      case NoteType.video:
        return Icons.play_circle_outline;
      case NoteType.article:
        return Icons.article_outlined;
      case NoteType.idea:
        return Icons.lightbulb_outline;
      case NoteType.studyGuide:
        return Icons.school_outlined;
      case NoteType.repository:
        return Icons.code;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              // Type icon - smaller
              Icon(
                _getTypeIcon(),
                size: 20,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 12),

              // Title - single line
              Expanded(
                child: Text(
                  note.title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              // Date - compact
              Text(
                note.timeAgo,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),

              // Menu button - smaller
              IconButton(
                icon: const Icon(Icons.more_vert, size: 18),
                onPressed: onMenuTap,
                padding: const EdgeInsets.only(left: 8),
                constraints: const BoxConstraints(minWidth: 32),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
