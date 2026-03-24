import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/constants.dart';
import '../../core/logger.dart';

/// Service to auto-detect the user's Obsidian vault repository
class VaultDetector {
  final Dio _dio;
  final String _accessToken;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  static const String _vaultRepoKey = 'detected_vault_repo';
  static const String _vaultOwnerKey = 'detected_vault_owner';

  VaultDetector({
    required Dio dio,
    required String accessToken,
  })  : _dio = dio,
        _accessToken = accessToken;

  Map<String, String> get _headers => {
        'Accept': 'application/vnd.github.v3+json',
        'Authorization': 'Bearer $_accessToken',
      };

  /// Get the configured vault repo (from cache or detect)
  Future<VaultConfig?> getVaultConfig() async {
    // First check if we have a cached config
    final cachedOwner = await _storage.read(key: _vaultOwnerKey);
    final cachedRepo = await _storage.read(key: _vaultRepoKey);

    if (cachedOwner != null && cachedRepo != null) {
      AppLogger.d('Using cached vault config: $cachedOwner/$cachedRepo');
      return VaultConfig(owner: cachedOwner, repo: cachedRepo);
    }

    // Auto-detect vault repos
    final vaults = await detectVaultRepos();
    if (vaults.isEmpty) {
      AppLogger.w('No Obsidian vault repositories found');
      return null;
    }

    // If only one vault found, use it automatically
    if (vaults.length == 1) {
      final vault = vaults.first;
      await saveVaultConfig(vault);
      return vault;
    }

    // Multiple vaults found - return the first one but could show picker
    // For now, prefer repos with most recent activity
    vaults.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final vault = vaults.first;
    await saveVaultConfig(vault);
    AppLogger.i('Auto-selected vault from ${vaults.length} candidates: ${vault.repo}');
    return vault;
  }

  /// Save vault config to secure storage
  Future<void> saveVaultConfig(VaultConfig config) async {
    await _storage.write(key: _vaultOwnerKey, value: config.owner);
    await _storage.write(key: _vaultRepoKey, value: config.repo);
    AppLogger.i('Saved vault config: ${config.owner}/${config.repo}');
  }

  /// Clear cached vault config
  Future<void> clearVaultConfig() async {
    await _storage.delete(key: _vaultOwnerKey);
    await _storage.delete(key: _vaultRepoKey);
    AppLogger.d('Cleared vault config cache');
  }

  /// Detect repositories that appear to be Obsidian vaults
  /// Uses GitHub code search API for fast detection (single API call)
  Future<List<VaultConfig>> detectVaultRepos() async {
    print('DEBUG VaultDetector: Starting vault detection (fast method)...');

    try {
      // Method 1: Use GitHub code search to find repos with .obsidian (FAST)
      // Search for app.json in .obsidian folder which is a common Obsidian file
      final searchResponse = await _dio.get(
        '${AppConstants.githubApiBase}/search/code',
        options: Options(headers: _headers),
        queryParameters: {
          'q': 'filename:app.json path:.obsidian user:@me',
          'per_page': 20,
        },
      );

      final items = searchResponse.data['items'] as List? ?? [];
      print('DEBUG VaultDetector: Search found ${items.length} potential vaults');

      // Extract unique repos from search results
      final vaultMap = <String, VaultConfig>{};
      for (final item in items) {
        final repoData = item['repository'] as Map<String, dynamic>?;
        if (repoData == null) continue;

        final fullName = repoData['full_name'] as String;
        if (vaultMap.containsKey(fullName)) continue;

        final parts = fullName.split('/');
        if (parts.length != 2) continue;

        vaultMap[fullName] = VaultConfig(
          owner: parts[0],
          repo: parts[1],
          isPrivate: repoData['private'] as bool? ?? false,
        );
        print('DEBUG VaultDetector: Found vault: $fullName');
      }

      if (vaultMap.isNotEmpty) {
        print('DEBUG VaultDetector: Fast detection found ${vaultMap.length} vaults');
        return vaultMap.values.toList();
      }

      // Method 2: Fallback - check recent repos (slower but more reliable)
      print('DEBUG VaultDetector: Fallback to checking recent repos...');
      return _detectVaultReposFallback();
    } catch (e) {
      print('DEBUG VaultDetector: Search failed, using fallback: $e');
      // Fallback if search API fails (e.g., rate limit)
      return _detectVaultReposFallback();
    }
  }

  /// Fallback method - checks repos individually (slower)
  Future<List<VaultConfig>> _detectVaultReposFallback() async {
    try {
      final response = await _dio.get(
        '${AppConstants.githubApiBase}/user/repos',
        options: Options(headers: _headers),
        queryParameters: {
          'per_page': 20, // Reduced from 100
          'sort': 'updated',
          'direction': 'desc',
        },
      );

      final repos = response.data as List;
      final vaults = <VaultConfig>[];

      // Check only first 10 repos to speed up (reduced from 30)
      for (final repo in repos.take(10)) {
        final repoName = repo['name'] as String;
        final owner = repo['owner']['login'] as String;
        final isPrivate = repo['private'] as bool? ?? false;
        final updatedAt = DateTime.tryParse(repo['updated_at'] as String? ?? '') ?? DateTime.now();

        if (repo['archived'] == true) continue;

        try {
          await _dio.get(
            '${AppConstants.githubApiBase}/repos/$owner/$repoName/contents/.obsidian',
            options: Options(headers: _headers),
          );
          vaults.add(VaultConfig(
            owner: owner,
            repo: repoName,
            isPrivate: isPrivate,
            updatedAt: updatedAt,
          ));
          print('DEBUG VaultDetector: Found vault: $owner/$repoName');
        } on DioException catch (e) {
          if (e.response?.statusCode != 404) {
            print('DEBUG VaultDetector: Error checking $repoName: ${e.response?.statusCode}');
          }
        }
      }

      return vaults;
    } catch (e) {
      print('DEBUG VaultDetector: Fallback detection failed: $e');
      AppLogger.e('Failed to detect vault repos', error: e);
      return [];
    }
  }
}

/// Configuration for a vault repository
class VaultConfig {
  final String owner;
  final String repo;
  final bool isPrivate;
  final DateTime updatedAt;

  VaultConfig({
    required this.owner,
    required this.repo,
    this.isPrivate = false,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now();

  String get fullName => '$owner/$repo';

  @override
  String toString() => 'VaultConfig($fullName, private: $isPrivate)';
}

/// Provider for vault detection
final vaultDetectorProvider = Provider.family<VaultDetector, String>((ref, accessToken) {
  return VaultDetector(
    dio: Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
    )),
    accessToken: accessToken,
  );
});

/// Provider for the detected vault config
final vaultConfigProvider = FutureProvider<VaultConfig?>((ref) async {
  // This will be implemented to auto-detect or use cached vault
  // For now, return a default based on constants
  return VaultConfig(
    owner: AppConstants.defaultOwner,
    repo: AppConstants.defaultRepo,
  );
});
