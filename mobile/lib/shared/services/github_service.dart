import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants.dart';
import '../../core/exceptions.dart';
import '../../core/logger.dart';
import '../../features/auth/presentation/auth_provider.dart';

/// GitHub API service for all GitHub operations
class GitHubService {
  final Dio _dio;
  final String? _accessToken;

  GitHubService({
    required Dio dio,
    String? accessToken,
  })  : _dio = dio,
        _accessToken = accessToken;

  /// Public getter for Dio instance (for creating new service instances)
  Dio get dio => _dio;

  /// Get authenticated headers
  Map<String, String> get _headers => {
        'Accept': 'application/vnd.github.v3+json',
        if (_accessToken != null) 'Authorization': 'Bearer $_accessToken',
      };

  /// Get current user
  Future<Map<String, dynamic>> getCurrentUser() async {
    try {
      final response = await _dio.get(
        '${AppConstants.githubApiBase}/user',
        options: Options(headers: _headers),
      );
      AppLogger.api('GET', '/user', statusCode: response.statusCode);
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// Create a pull request (for captures)
  Future<Map<String, dynamic>> createPullRequest({
    required String owner,
    required String repo,
    required String title,
    required String body,
    required List<String> labels,
    String base = 'main',
  }) async {
    try {
      // First, create a new branch
      final branchName = 'doublecopy/${DateTime.now().millisecondsSinceEpoch}';
      await _createBranch(owner, repo, branchName, base);

      // Create a placeholder file to make the branch valid
      await _createFile(
        owner: owner,
        repo: repo,
        path: '.github/data/captures/${DateTime.now().millisecondsSinceEpoch}.md',
        content: body,
        message: 'Mobile capture: $title',
        branch: branchName,
      );

      // Create the PR
      final response = await _dio.post(
        '${AppConstants.githubApiBase}/repos/$owner/$repo/pulls',
        options: Options(headers: _headers),
        data: {
          'title': title,
          'body': body,
          'head': branchName,
          'base': base,
        },
      );

      final prNumber = response.data['number'];
      AppLogger.api('POST', '/repos/$owner/$repo/pulls', statusCode: response.statusCode);

      // Add labels
      if (labels.isNotEmpty) {
        await addLabels(owner, repo, prNumber, labels);
      }

      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// Create a branch
  Future<void> _createBranch(String owner, String repo, String branch, String base) async {
    // Get the base branch SHA
    final baseRef = await _dio.get(
      '${AppConstants.githubApiBase}/repos/$owner/$repo/git/ref/heads/$base',
      options: Options(headers: _headers),
    );
    final sha = baseRef.data['object']['sha'] as String;

    // Create new branch
    await _dio.post(
      '${AppConstants.githubApiBase}/repos/$owner/$repo/git/refs',
      options: Options(headers: _headers),
      data: {
        'ref': 'refs/heads/$branch',
        'sha': sha,
      },
    );
    AppLogger.d('Created branch: $branch');
  }

  /// Create or update a file
  Future<Map<String, dynamic>> _createFile({
    required String owner,
    required String repo,
    required String path,
    required String content,
    required String message,
    required String branch,
    String? sha,
  }) async {
    final response = await _dio.put(
      '${AppConstants.githubApiBase}/repos/$owner/$repo/contents/$path',
      options: Options(headers: _headers),
      data: {
        'message': message,
        'content': base64Encode(utf8.encode(content)),
        'branch': branch,
        if (sha != null) 'sha': sha,
      },
    );
    AppLogger.api('PUT', '/repos/$owner/$repo/contents/$path', statusCode: response.statusCode);
    return response.data as Map<String, dynamic>;
  }

  /// Add labels to an issue/PR
  Future<void> addLabels(String owner, String repo, int number, List<String> labels) async {
    await _dio.post(
      '${AppConstants.githubApiBase}/repos/$owner/$repo/issues/$number/labels',
      options: Options(headers: _headers),
      data: {'labels': labels},
    );
    AppLogger.d('Added labels to #$number: $labels');
  }

  /// Create a queue file (for output commands)
  Future<void> createQueueFile({
    required String owner,
    required String repo,
    required String filename,
    required Map<String, dynamic> content,
  }) async {
    final path = '${AppConstants.queueBasePath}/$filename';
    await _createFile(
      owner: owner,
      repo: repo,
      path: path,
      content: jsonEncode(content),
      message: 'Queue: $filename',
      branch: 'main',
    );
    AppLogger.i('Created queue file: $filename');
  }

  /// List queue files
  Future<List<Map<String, dynamic>>> listQueueFiles({
    required String owner,
    required String repo,
  }) async {
    try {
      final response = await _dio.get(
        '${AppConstants.githubApiBase}/repos/$owner/$repo/contents/${AppConstants.queueBasePath}',
        options: Options(headers: _headers),
      );
      AppLogger.api('GET', '/repos/$owner/$repo/contents/${AppConstants.queueBasePath}',
          statusCode: response.statusCode);

      if (response.data is List) {
        return (response.data as List)
            .where((file) => (file['name'] as String).endsWith('.json'))
            .map((file) => file as Map<String, dynamic>)
            .toList();
      }
      return [];
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        // Queue directory doesn't exist yet
        return [];
      }
      throw _handleDioError(e);
    }
  }

  /// Get file content
  Future<String> getFileContent({
    required String owner,
    required String repo,
    required String path,
  }) async {
    try {
      final response = await _dio.get(
        '${AppConstants.githubApiBase}/repos/$owner/$repo/contents/$path',
        options: Options(headers: _headers),
      );
      AppLogger.api('GET', '/repos/$owner/$repo/contents/$path', statusCode: response.statusCode);

      final content = response.data['content'] as String;
      return utf8.decode(base64Decode(content.replaceAll('\n', '')));
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// Search code (for notes search)
  Future<List<Map<String, dynamic>>> searchCode({
    required String owner,
    required String repo,
    required String query,
    int perPage = 30,
    int page = 1,
  }) async {
    try {
      final searchQuery = '$query+repo:$owner/$repo+extension:md';
      final response = await _dio.get(
        '${AppConstants.githubApiBase}/search/code',
        options: Options(headers: _headers),
        queryParameters: {
          'q': searchQuery,
          'per_page': perPage,
          'page': page,
        },
      );
      AppLogger.api('GET', '/search/code?q=$searchQuery', statusCode: response.statusCode);

      final items = response.data['items'] as List?;
      return items?.cast<Map<String, dynamic>>() ?? [];
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// List repository contents (for library)
  Future<List<Map<String, dynamic>>> listContents({
    required String owner,
    required String repo,
    String path = '',
  }) async {
    try {
      final response = await _dio.get(
        '${AppConstants.githubApiBase}/repos/$owner/$repo/contents/$path',
        options: Options(headers: _headers),
      );
      AppLogger.api('GET', '/repos/$owner/$repo/contents/$path', statusCode: response.statusCode);

      if (response.data is List) {
        return (response.data as List).cast<Map<String, dynamic>>();
      }
      return [response.data as Map<String, dynamic>];
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// List ALL files in repository recursively using Git Trees API
  /// Returns [{path, type, sha, size}] for every file in the repo
  Future<List<Map<String, dynamic>>> listAllFiles({
    required String owner,
    required String repo,
    String branch = 'main',
  }) async {
    try {
      final response = await _dio.get(
        '${AppConstants.githubApiBase}/repos/$owner/$repo/git/trees/$branch',
        options: Options(headers: _headers),
        queryParameters: {'recursive': '1'},
      );
      AppLogger.api('GET', '/repos/$owner/$repo/git/trees/$branch?recursive=1',
          statusCode: response.statusCode);

      final tree = response.data['tree'] as List?;
      if (tree == null) return [];

      return tree.cast<Map<String, dynamic>>();
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// Trigger workflow dispatch
  Future<void> triggerWorkflow({
    required String owner,
    required String repo,
    required String workflowId,
    String ref = 'main',
    Map<String, dynamic>? inputs,
  }) async {
    try {
      await _dio.post(
        '${AppConstants.githubApiBase}/repos/$owner/$repo/actions/workflows/$workflowId/dispatches',
        options: Options(headers: _headers),
        data: {
          'ref': ref,
          if (inputs != null) 'inputs': inputs,
        },
      );
      AppLogger.i('Triggered workflow: $workflowId');
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// Close a pull request
  Future<void> closePullRequest({
    required String owner,
    required String repo,
    required int prNumber,
  }) async {
    try {
      await _dio.patch(
        '${AppConstants.githubApiBase}/repos/$owner/$repo/pulls/$prNumber',
        options: Options(headers: _headers),
        data: {
          'state': 'closed',
        },
      );
      AppLogger.api('PATCH', '/repos/$owner/$repo/pulls/$prNumber', statusCode: 200);
      AppLogger.i('Closed PR #$prNumber');
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// Delete a branch
  Future<void> deleteBranch({
    required String owner,
    required String repo,
    required String branch,
  }) async {
    try {
      await _dio.delete(
        '${AppConstants.githubApiBase}/repos/$owner/$repo/git/refs/heads/$branch',
        options: Options(headers: _headers),
      );
      AppLogger.i('Deleted branch: $branch');
    } on DioException catch (e) {
      // Ignore 404 - branch may already be deleted
      if (e.response?.statusCode != 404) {
        throw _handleDioError(e);
      }
    }
  }

  /// Create or update a file on main branch (public wrapper)
  Future<Map<String, dynamic>> createOrUpdateFile({
    required String owner,
    required String repo,
    required String path,
    required String content,
    required String message,
    required String branch,
  }) async {
    try {
      // First try to get existing file SHA (for updates)
      String? existingSha;
      try {
        final response = await _dio.get(
          '${AppConstants.githubApiBase}/repos/$owner/$repo/contents/$path',
          options: Options(headers: _headers),
          queryParameters: {'ref': branch},
        );
        existingSha = response.data['sha'] as String?;
      } on DioException catch (e) {
        // 404 is fine - file doesn't exist yet
        if (e.response?.statusCode != 404) {
          rethrow;
        }
      }

      return await _createFile(
        owner: owner,
        repo: repo,
        path: path,
        content: content,
        message: message,
        branch: branch,
        sha: existingSha,
      );
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// Delete a file from repository
  Future<void> deleteFile({
    required String owner,
    required String repo,
    required String path,
    required String message,
    required String branch,
  }) async {
    try {
      // First get the file SHA
      final response = await _dio.get(
        '${AppConstants.githubApiBase}/repos/$owner/$repo/contents/$path',
        options: Options(headers: _headers),
        queryParameters: {'ref': branch},
      );
      final sha = response.data['sha'] as String;

      // Delete the file
      await _dio.delete(
        '${AppConstants.githubApiBase}/repos/$owner/$repo/contents/$path',
        options: Options(headers: _headers),
        data: {
          'message': message,
          'sha': sha,
          'branch': branch,
        },
      );
      AppLogger.api('DELETE', '/repos/$owner/$repo/contents/$path', statusCode: 200);
    } on DioException catch (e) {
      // 404 is fine - file already deleted
      if (e.response?.statusCode != 404) {
        throw _handleDioError(e);
      }
    }
  }

  /// List open capture PRs (for cross-device sync)
  Future<List<Map<String, dynamic>>> listOpenCapturePRs({
    required String owner,
    required String repo,
  }) async {
    try {
      final response = await _dio.get(
        '${AppConstants.githubApiBase}/repos/$owner/$repo/pulls',
        options: Options(headers: _headers),
        queryParameters: {
          'state': 'open',
          'per_page': 50,
          'sort': 'created',
          'direction': 'desc',
        },
      );
      AppLogger.api('GET', '/repos/$owner/$repo/pulls?state=open', statusCode: response.statusCode);

      if (response.data is List) {
        // Filter for DoubleCopy PRs (branches starting with 'doublecopy/')
        return (response.data as List)
            .cast<Map<String, dynamic>>()
            .where((pr) {
              final headRef = pr['head']?['ref'] as String? ?? '';
              return headRef.startsWith('doublecopy/');
            })
            .toList();
      }
      return [];
    } on DioException catch (e) {
      AppLogger.w('Failed to list capture PRs', error: e);
      return []; // Return empty on error, don't block local captures
    }
  }

  /// Get pull request details
  Future<Map<String, dynamic>?> getPullRequest({
    required String owner,
    required String repo,
    required int prNumber,
  }) async {
    try {
      final response = await _dio.get(
        '${AppConstants.githubApiBase}/repos/$owner/$repo/pulls/$prNumber',
        options: Options(headers: _headers),
      );
      AppLogger.api('GET', '/repos/$owner/$repo/pulls/$prNumber', statusCode: response.statusCode);
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        return null; // PR not found
      }
      throw _handleDioError(e);
    }
  }

  /// Handle Dio errors
  AppException _handleDioError(DioException e) {
    AppLogger.e('GitHub API error', error: e, tag: 'GitHubService');

    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return NetworkException.timeout();
    }

    if (e.type == DioExceptionType.connectionError) {
      return NetworkException.noConnection();
    }

    final statusCode = e.response?.statusCode;
    if (statusCode != null) {
      return GitHubException.fromStatusCode(statusCode, e.response?.data?.toString());
    }

    return NetworkException(
      message: 'Network error: ${e.message}',
      originalError: e,
    );
  }
}

/// Provider for GitHubService
final githubServiceProvider = Provider<GitHubService>((ref) {
  final authState = ref.watch(authStateProvider);
  final accessToken = authState.valueOrNull?.accessToken;

  return GitHubService(
    dio: Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
    )),
    accessToken: accessToken,
  );
});
