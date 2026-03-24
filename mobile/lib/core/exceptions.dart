/// Base exception for app-specific errors
abstract class AppException implements Exception {
  final String message;
  final String? code;
  final dynamic originalError;

  const AppException({
    required this.message,
    this.code,
    this.originalError,
  });

  @override
  String toString() => 'AppException: $message (code: $code)';
}

/// Authentication related exceptions
class AuthException extends AppException {
  const AuthException({
    required super.message,
    super.code,
    super.originalError,
  });

  factory AuthException.tokenExpired() => const AuthException(
        message: 'Your session has expired. Please log in again.',
        code: 'TOKEN_EXPIRED',
      );

  factory AuthException.invalidCredentials() => const AuthException(
        message: 'Invalid credentials. Please try again.',
        code: 'INVALID_CREDENTIALS',
      );

  factory AuthException.oauthFailed(dynamic error) => AuthException(
        message: 'GitHub authentication failed.',
        code: 'OAUTH_FAILED',
        originalError: error,
      );
}

/// Network related exceptions
class NetworkException extends AppException {
  const NetworkException({
    required super.message,
    super.code,
    super.originalError,
  });

  factory NetworkException.noConnection() => const NetworkException(
        message: 'No internet connection. Your capture will be saved locally.',
        code: 'NO_CONNECTION',
      );

  factory NetworkException.timeout() => const NetworkException(
        message: 'Request timed out. Please try again.',
        code: 'TIMEOUT',
      );

  factory NetworkException.serverError(int? statusCode) => NetworkException(
        message: 'Server error. Please try again later.',
        code: 'SERVER_ERROR_$statusCode',
      );
}

/// GitHub API exceptions
class GitHubException extends AppException {
  final int? statusCode;

  const GitHubException({
    required super.message,
    super.code,
    super.originalError,
    this.statusCode,
  });

  factory GitHubException.notFound(String resource) => GitHubException(
        message: '$resource not found.',
        code: 'NOT_FOUND',
        statusCode: 404,
      );

  factory GitHubException.rateLimited() => const GitHubException(
        message: 'GitHub API rate limit exceeded. Please wait a moment.',
        code: 'RATE_LIMITED',
        statusCode: 429,
      );

  factory GitHubException.forbidden() => const GitHubException(
        message: 'Access denied. Check your permissions.',
        code: 'FORBIDDEN',
        statusCode: 403,
      );

  factory GitHubException.fromStatusCode(int statusCode, [String? body]) {
    switch (statusCode) {
      case 401:
        return const GitHubException(
          message: 'Authentication required.',
          code: 'UNAUTHORIZED',
          statusCode: 401,
        );
      case 403:
        return GitHubException.forbidden();
      case 404:
        return GitHubException.notFound('Resource');
      case 429:
        return GitHubException.rateLimited();
      default:
        return GitHubException(
          message: 'GitHub API error: $body',
          code: 'API_ERROR',
          statusCode: statusCode,
        );
    }
  }
}

/// Capture related exceptions
class CaptureException extends AppException {
  const CaptureException({
    required super.message,
    super.code,
    super.originalError,
  });

  factory CaptureException.emptyContent() => const CaptureException(
        message: 'Please enter some content to capture.',
        code: 'EMPTY_CONTENT',
      );

  factory CaptureException.syncFailed(dynamic error) => CaptureException(
        message: 'Failed to sync capture. It will be saved locally.',
        code: 'SYNC_FAILED',
        originalError: error,
      );
}

/// Storage related exceptions
class StorageException extends AppException {
  const StorageException({
    required super.message,
    super.code,
    super.originalError,
  });

  factory StorageException.readFailed(dynamic error) => StorageException(
        message: 'Failed to read local data.',
        code: 'READ_FAILED',
        originalError: error,
      );

  factory StorageException.writeFailed(dynamic error) => StorageException(
        message: 'Failed to save data locally.',
        code: 'WRITE_FAILED',
        originalError: error,
      );
}
