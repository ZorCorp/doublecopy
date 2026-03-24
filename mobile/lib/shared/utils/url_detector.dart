import '../../core/constants.dart';

/// Utility for detecting and classifying URLs
class UrlDetector {
  static final _youtubeRegex = RegExp(AppConstants.youtubePattern, caseSensitive: false);
  static final _githubRegex = RegExp(AppConstants.githubPattern, caseSensitive: false);
  static final _urlRegex = RegExp(AppConstants.urlPattern, caseSensitive: false);

  /// Detect content type from text
  static CaptureType detectType(String content) {
    final trimmed = content.trim();

    // Check for YouTube
    if (_youtubeRegex.hasMatch(trimmed)) {
      return CaptureType.youtube;
    }

    // Check for GitHub
    if (_githubRegex.hasMatch(trimmed)) {
      return CaptureType.github;
    }

    // Check for any URL
    if (_urlRegex.hasMatch(trimmed)) {
      return CaptureType.article;
    }

    // Default to idea
    return CaptureType.idea;
  }

  /// Check if content contains a URL
  static bool containsUrl(String content) {
    return _urlRegex.hasMatch(content);
  }

  /// Extract URL from content
  static String? extractUrl(String content) {
    final match = _urlRegex.firstMatch(content);
    return match?.group(0);
  }

  /// Extract YouTube video ID
  static String? extractYoutubeId(String url) {
    // youtube.com/watch?v=ID
    final watchMatch = RegExp(r'youtube\.com/watch\?v=([a-zA-Z0-9_-]+)').firstMatch(url);
    if (watchMatch != null) return watchMatch.group(1);

    // youtu.be/ID
    final shortMatch = RegExp(r'youtu\.be/([a-zA-Z0-9_-]+)').firstMatch(url);
    if (shortMatch != null) return shortMatch.group(1);

    // youtube.com/shorts/ID
    final shortsMatch = RegExp(r'youtube\.com/shorts/([a-zA-Z0-9_-]+)').firstMatch(url);
    if (shortsMatch != null) return shortsMatch.group(1);

    return null;
  }

  /// Extract GitHub owner and repo
  static ({String owner, String repo})? extractGitHubRepo(String url) {
    final match = RegExp(r'github\.com/([a-zA-Z0-9_-]+)/([a-zA-Z0-9_.-]+)').firstMatch(url);
    if (match != null) {
      return (owner: match.group(1)!, repo: match.group(2)!.replaceAll('.git', ''));
    }
    return null;
  }

  /// Get YouTube thumbnail URL
  static String? getYoutubeThumbnail(String videoId, {YoutubeThumbnailQuality quality = YoutubeThumbnailQuality.high}) {
    return 'https://img.youtube.com/vi/$videoId/${quality.filename}';
  }

  /// Validate URL format
  static bool isValidUrl(String url) {
    try {
      final uri = Uri.parse(url);
      return uri.hasScheme && (uri.scheme == 'http' || uri.scheme == 'https');
    } catch (_) {
      return false;
    }
  }
}

/// YouTube thumbnail quality options
enum YoutubeThumbnailQuality {
  default_('default.jpg'),
  medium('mqdefault.jpg'),
  high('hqdefault.jpg'),
  standard('sddefault.jpg'),
  maxRes('maxresdefault.jpg');

  final String filename;
  const YoutubeThumbnailQuality(this.filename);
}
