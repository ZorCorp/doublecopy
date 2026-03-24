/// Application constants
class AppConstants {
  // GitHub API
  static const String githubApiBase = 'https://api.github.com';
  static const String githubOAuthEndpoint = 'https://github.com/login/oauth';

  // OAuth Configuration
  static const String githubClientId = 'Ov23lib2deKUz5yhqP2j';
  static const String githubRedirectUri = 'doublecopy://oauth/callback';
  static const List<String> githubScopes = ['repo', 'workflow'];

  // Repository Configuration
  static const String defaultOwner = 'ZorroCheng-MC';
  static const String defaultRepo = 'mymatrix';

  // Queue paths
  static const String queueBasePath = '.github/data/queue';
  static const String youtubeQueuePrefix = 'yt-';
  static const String prQueuePrefix = 'pr-';
  static const String outputQueuePrefix = 'out-';

  // Local storage keys
  static const String authTokenKey = 'github_auth_token';
  static const String userDataKey = 'user_data';
  static const String onboardingCompleteKey = 'onboarding_complete';
  static const String debugModeKey = 'debug_mode';

  // API limits
  static const int searchDebounceMs = 300;
  static const int maxRecentCaptures = 10;
  static const int searchResultsLimit = 30;

  // UI Configuration
  static const double doubleCopyThreshold = 0.8; // Default sensitivity

  // Content type patterns
  static const String youtubePattern =
      r'(youtube\.com\/watch\?v=|youtu\.be\/|youtube\.com\/shorts\/)';
  static const String githubPattern = r'github\.com\/[\w-]+\/[\w-]+';
  static const String urlPattern = r'https?:\/\/[^\s]+';
}

/// Capture types for content detection
enum CaptureType {
  youtube('YouTube Video'),
  github('GitHub Repository'),
  article('Web Article'),
  idea('Quick Idea');

  final String displayName;
  const CaptureType(this.displayName);
}

/// Capture intent - determines which command to invoke
enum CaptureIntent {
  capture('Capture', 'Quick capture for AI processing'),
  plan('Plan', 'Detailed planning with structured output');

  final String displayName;
  final String description;
  const CaptureIntent(this.displayName, this.description);
}

/// Status of a capture item
enum CaptureStatus {
  pending('Pending', 'Waiting to sync'),
  synced('Synced', 'In queue for processing'),
  processing('Processing', 'Being processed by AI'),
  completed('Completed', 'Processing complete'),
  failed('Failed', 'Processing failed');

  final String displayName;
  final String description;
  const CaptureStatus(this.displayName, this.description);
}

/// Output command types
enum OutputCommand {
  publish('Publish to Web', 'Publish note to GitHub Pages'),
  share('Generate Share Link', 'Create shareable URL'),
  slides('Create Slides', 'Generate presentation slides');

  final String displayName;
  final String description;
  const OutputCommand(this.displayName, this.description);

  bool get isAvailable => this != OutputCommand.slides; // v1.0: slides disabled
}
