import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/constants.dart';
import '../../../core/exceptions.dart';
import '../../../core/logger.dart';
import '../../../shared/services/github_service.dart';
import '../../settings/data/vault_settings_provider.dart';
import '../domain/note_model.dart';

/// Cache keys for library data
const String _libraryCacheKey = 'library_notes_cache';
const String _libraryCacheTimestampKey = 'library_notes_cache_timestamp';
const Duration _cacheMaxAge = Duration(minutes: 30);

/// Repository for fetching library notes from GitHub
class LibraryRepository {
  final GitHubService _github;
  final String _owner;
  final String _repo;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  LibraryRepository({
    required GitHubService github,
    String? owner,
    String? repo,
  })  : _github = github,
        _owner = owner ?? AppConstants.defaultOwner,
        _repo = repo ?? AppConstants.defaultRepo;

  /// Get cached notes if available and not expired
  Future<List<NoteModel>?> getCachedNotes() async {
    try {
      final timestampStr = await _storage.read(key: '${_libraryCacheTimestampKey}_$_owner$_repo');
      if (timestampStr == null) return null;

      final timestamp = DateTime.tryParse(timestampStr);
      if (timestamp == null) return null;

      // Check if cache is still valid
      if (DateTime.now().difference(timestamp) > _cacheMaxAge) {
        print('DEBUG LibraryRepo: Cache expired');
        return null;
      }

      final cachedJson = await _storage.read(key: '${_libraryCacheKey}_$_owner$_repo');
      if (cachedJson == null) return null;

      final List<dynamic> decoded = jsonDecode(cachedJson);
      final notes = decoded.map((json) => NoteModel.fromJson(json)).toList();
      print('DEBUG LibraryRepo: Loaded ${notes.length} notes from cache');
      return notes;
    } catch (e) {
      print('DEBUG LibraryRepo: Failed to load cache: $e');
      return null;
    }
  }

  /// Save notes to cache
  Future<void> cacheNotes(List<NoteModel> notes) async {
    try {
      final json = jsonEncode(notes.map((n) => n.toJson()).toList());
      await _storage.write(key: '${_libraryCacheKey}_$_owner$_repo', value: json);
      await _storage.write(
        key: '${_libraryCacheTimestampKey}_$_owner$_repo',
        value: DateTime.now().toIso8601String(),
      );
      print('DEBUG LibraryRepo: Cached ${notes.length} notes');
    } catch (e) {
      print('DEBUG LibraryRepo: Failed to cache notes: $e');
    }
  }

  /// Clear cache
  Future<void> clearCache() async {
    await _storage.delete(key: '${_libraryCacheKey}_$_owner$_repo');
    await _storage.delete(key: '${_libraryCacheTimestampKey}_$_owner$_repo');
  }

  // Cache of all markdown files for pagination
  List<Map<String, dynamic>>? _cachedMdFiles;

  /// Total count of available notes (for pagination info)
  int get totalNotesCount => _cachedMdFiles?.length ?? 0;

  /// Fetch notes with lazy loading - only metadata first, content on demand
  /// This is MUCH faster as it only makes 1 API call for the file list
  /// Supports pagination with offset and limit parameters
  Future<List<NoteModel>> fetchNotesLazy({int offset = 0, int limit = 20}) async {
    print('DEBUG LibraryRepo: fetchNotesLazy(offset=$offset, limit=$limit) called for $_owner/$_repo');
    try {
      // Fetch and cache file list if not already cached
      if (_cachedMdFiles == null) {
        final allFiles = await _github.listAllFiles(
          owner: _owner,
          repo: _repo,
        );

        print('DEBUG LibraryRepo: Got ${allFiles.length} items from Git Trees API (recursive)');

        // Filter for markdown files only, excluding system directories
        _cachedMdFiles = allFiles.where((file) {
          final path = file['path'] as String? ?? '';
          final type = file['type'] as String? ?? '';
          final name = path.split('/').last;
          return type == 'blob' &&
                 path.endsWith('.md') &&
                 !name.startsWith('.') &&
                 name != 'README.md' &&
                 name != 'CLAUDE.md' &&
                 !path.startsWith('.obsidian/') &&
                 !path.startsWith('.github/') &&
                 !path.contains('/node_modules/') &&
                 !path.contains('/build/');
        }).toList();

        print('DEBUG LibraryRepo: Found ${_cachedMdFiles!.length} markdown files');

        // Sort files by date prefix (descending) to get newest files first
        // Files are named like: YYYY-MM-DD-title.md (extract filename from path)
        final datePattern = RegExp(r'^(\d{4}-\d{2}-\d{2})');
        _cachedMdFiles!.sort((a, b) {
          final nameA = (a['path'] as String? ?? '').split('/').last;
          final nameB = (b['path'] as String? ?? '').split('/').last;
          final matchA = datePattern.firstMatch(nameA);
          final matchB = datePattern.firstMatch(nameB);

          // Files with dates come first, sorted descending (newest first)
          if (matchA != null && matchB != null) {
            return matchB.group(1)!.compareTo(matchA.group(1)!);
          }
          // Files with dates come before files without dates
          if (matchA != null) return -1;
          if (matchB != null) return 1;
          // For files without dates, sort alphabetically
          return nameA.compareTo(nameB);
        });

        print('DEBUG LibraryRepo: After sorting by date prefix, first 10 files:');
        for (var i = 0; i < _cachedMdFiles!.take(10).length; i++) {
          print('DEBUG LibraryRepo:   [$i] ${_cachedMdFiles![i]['path']}');
        }
      }

      // Get paginated slice of files
      final endIndex = (offset + limit).clamp(0, _cachedMdFiles!.length);
      final paginatedFiles = _cachedMdFiles!.skip(offset).take(endIndex - offset).toList();

      print('DEBUG LibraryRepo: Returning ${paginatedFiles.length} notes (offset=$offset, total=${_cachedMdFiles!.length})');

      // Create notes from file list WITHOUT fetching content
      final notes = paginatedFiles.map((file) {
        final path = file['path'] as String;
        final name = path.split('/').last;
        return NoteModel.fromFileMetadata(
          path: path,
          name: name,
        );
      }).toList();

      // Sort by created date (parsed from filename)
      notes.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      AppLogger.i('Loaded ${notes.length} note metadata (lazy, offset=$offset)');
      return notes;
    } catch (e) {
      AppLogger.e('Failed to fetch notes', error: e);
      if (e is AppException) rethrow;
      throw GitHubException(message: 'Failed to fetch notes: $e');
    }
  }

  /// Clear the cached file list (call on refresh)
  void clearFileCache() {
    _cachedMdFiles = null;
  }

  /// Fetch full content for a specific note
  Future<NoteModel> fetchNoteContent(NoteModel note) async {
    try {
      final content = await _github.getFileContent(
        owner: _owner,
        repo: _repo,
        path: note.path,
      );
      return NoteModel.fromGitHubContent(
        path: note.path,
        content: content,
        modifiedAt: DateTime.now(),
      );
    } catch (e) {
      AppLogger.e('Failed to fetch note content: ${note.path}', error: e);
      rethrow;
    }
  }

  /// Fetch all markdown notes from repository root (full content - slower)
  Future<List<NoteModel>> fetchNotes() async {
    print('DEBUG LibraryRepo: fetchNotes() called for $_owner/$_repo');
    try {
      // Get all files recursively using Git Trees API
      print('DEBUG LibraryRepo: Calling listAllFiles (Git Trees API)...');
      final allFiles = await _github.listAllFiles(
        owner: _owner,
        repo: _repo,
      );

      print('DEBUG LibraryRepo: Got ${allFiles.length} items from Git Trees API');

      // Filter for markdown files only, excluding system directories
      final mdFiles = allFiles.where((file) {
        final path = file['path'] as String? ?? '';
        final type = file['type'] as String? ?? '';
        final name = path.split('/').last;
        return type == 'blob' &&
               path.endsWith('.md') &&
               !name.startsWith('.') &&
               name != 'README.md' &&
               name != 'CLAUDE.md' &&
               !path.startsWith('.obsidian/') &&
               !path.startsWith('.github/') &&
               !path.contains('/node_modules/') &&
               !path.contains('/build/');
      }).toList();

      print('DEBUG LibraryRepo: Found ${mdFiles.length} markdown files after filtering');
      AppLogger.i('Found ${mdFiles.length} markdown files in repository');

      // Sort files by date prefix (descending) to get newest files first
      // Files are named like: YYYY-MM-DD-title.md
      final datePattern = RegExp(r'^(\d{4}-\d{2}-\d{2})');
      mdFiles.sort((a, b) {
        final nameA = (a['path'] as String? ?? '').split('/').last;
        final nameB = (b['path'] as String? ?? '').split('/').last;
        final matchA = datePattern.firstMatch(nameA);
        final matchB = datePattern.firstMatch(nameB);

        // Files with dates come first, sorted descending (newest first)
        if (matchA != null && matchB != null) {
          return matchB.group(1)!.compareTo(matchA.group(1)!);
        }
        // Files with dates come before files without dates
        if (matchA != null) return -1;
        if (matchB != null) return 1;
        // For files without dates, sort alphabetically
        return nameA.compareTo(nameB);
      });

      print('DEBUG LibraryRepo: After sorting by date prefix, first 10 files:');
      for (var i = 0; i < mdFiles.take(10).length; i++) {
        print('DEBUG LibraryRepo:   [$i] ${mdFiles[i]['path']}');
      }

      // Fetch content for first 20 files only (reduced from 50 for speed)
      final notes = <NoteModel>[];
      final filesToFetch = mdFiles.take(20).toList();

      for (final file in filesToFetch) {
        try {
          final path = file['path'] as String;
          final content = await _github.getFileContent(
            owner: _owner,
            repo: _repo,
            path: path,
          );

          // Parse modified date from GitHub API
          DateTime modifiedAt = DateTime.now();
          if (file['sha'] != null) {
            // Use current time as fallback - we'd need commits API for actual date
            modifiedAt = DateTime.now();
          }

          final note = NoteModel.fromGitHubContent(
            path: path,
            content: content,
            modifiedAt: modifiedAt,
          );
          notes.add(note);
        } catch (e) {
          AppLogger.w('Failed to fetch content for ${file['path']}: $e');
        }
      }

      // Sort by creation date (newest first)
      notes.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      // Cache the results
      await cacheNotes(notes);

      AppLogger.i('Successfully loaded ${notes.length} notes');
      return notes;
    } catch (e) {
      AppLogger.e('Failed to fetch notes', error: e);
      if (e is AppException) rethrow;
      throw GitHubException(message: 'Failed to fetch notes: $e');
    }
  }

  /// Fetch a single note by path
  Future<NoteModel> fetchNote(String path) async {
    try {
      final content = await _github.getFileContent(
        owner: _owner,
        repo: _repo,
        path: path,
      );

      return NoteModel.fromGitHubContent(
        path: path,
        content: content,
        modifiedAt: DateTime.now(),
      );
    } catch (e) {
      AppLogger.e('Failed to fetch note: $path', error: e);
      if (e is AppException) rethrow;
      throw GitHubException(message: 'Failed to fetch note: $e');
    }
  }

  /// Search notes by query using GitHub Code Search API
  /// Falls back to local filename search if GitHub search returns no results
  Future<List<NoteModel>> searchNotes(String query) async {
    try {
      print('DEBUG SearchNotes: Searching for "$query" in $_owner/$_repo');

      // First try GitHub Code Search API
      final results = await _github.searchCode(
        owner: _owner,
        repo: _repo,
        query: query,
      );

      print('DEBUG SearchNotes: GitHub API returned ${results.length} results');

      if (results.isNotEmpty) {
        final notes = <NoteModel>[];
        for (final result in results.take(20)) { // Limit to 20 for speed
          final path = result['path'] as String?;
          print('DEBUG SearchNotes: Processing result: $path');
          if (path != null && path.endsWith('.md')) {
            // Use lazy loading - only metadata, content loaded on demand
            final name = path.split('/').last;
            final note = NoteModel.fromFileMetadata(
              path: path,
              name: name,
            );
            notes.add(note);
          }
        }
        // Sort by date (newest first)
        notes.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return notes;
      }

      // Fallback: Search by filename if GitHub API returns empty
      print('DEBUG SearchNotes: GitHub API empty, falling back to filename search');
      final allFiles = await fetchNotesLazy();
      final lowerQuery = query.toLowerCase();
      return allFiles.where((note) {
        return note.title.toLowerCase().contains(lowerQuery) ||
               note.path.toLowerCase().contains(lowerQuery);
      }).toList();
    } catch (e) {
      print('DEBUG SearchNotes: Error: $e');
      AppLogger.e('Search failed', error: e);

      // On error, try local filename search as fallback
      try {
        print('DEBUG SearchNotes: Error occurred, trying filename fallback');
        final allFiles = await fetchNotesLazy();
        final lowerQuery = query.toLowerCase();
        return allFiles.where((note) {
          return note.title.toLowerCase().contains(lowerQuery) ||
                 note.path.toLowerCase().contains(lowerQuery);
        }).toList();
      } catch (_) {
        return [];
      }
    }
  }
}

/// Provider for LibraryRepository
final libraryRepositoryProvider = Provider<LibraryRepository>((ref) {
  final github = ref.watch(githubServiceProvider);
  final vaultAsync = ref.watch(effectiveVaultProvider);
  final vault = vaultAsync.valueOrNull;

  return LibraryRepository(
    github: github,
    owner: vault?.owner,
    repo: vault?.repo,
  );
});
