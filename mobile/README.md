# DoubleCopy Mobile

Flutter-based mobile companion app for DoubleCopy. Capture ideas anywhere, read processed notes on the go.

## Features

- **Quick Capture**: Capture text, URLs, YouTube videos, and GitHub repos
- **Smart Detection**: Automatic content type detection (Magic Detect)
- **Intent Toggle**: Capture (quick) vs Plan (detailed) modes
- **Queue Sync**: Sync captures to GitHub for desktop processing
- **Library**: Browse and read processed notes with markdown rendering
- **Output Commands**: Queue publish, share, and slide commands
- **Offline Support**: Capture offline, sync when connected

## Getting Started

### Prerequisites

- Flutter 3.16+
- Dart 3.2+
- GitHub OAuth App credentials

### Installation

```bash
# Install dependencies
flutter pub get

# Generate code (Riverpod, Freezed, etc.)
flutter pub run build_runner build --delete-conflicting-outputs

# Run the app
flutter run
```

### Configuration

1. Create a GitHub OAuth App:
   - Go to GitHub Settings > Developer settings > OAuth Apps
   - Set callback URL to `doublecopy://oauth/callback`
   - Note the Client ID

2. Update `lib/core/constants.dart`:
   ```dart
   static const String githubClientId = 'YOUR_CLIENT_ID';
   static const String defaultOwner = 'YOUR_GITHUB_USERNAME';
   static const String defaultRepo = 'YOUR_VAULT_REPO';
   ```

## Project Structure

```
lib/
├── main.dart                 # App entry point
├── app/
│   ├── app.dart              # Root widget
│   ├── router.dart           # Navigation (GoRouter)
│   └── theme.dart            # Theme configuration
│
├── features/
│   ├── auth/                 # Authentication
│   │   ├── data/             # Auth repository
│   │   ├── domain/           # User model
│   │   └── presentation/     # Login screen, providers
│   │
│   ├── onboarding/           # First-time user experience
│   ├── inbox/                # Home screen, captures
│   ├── queue/                # Processing queue
│   ├── library/              # Notes browser
│   └── settings/             # App settings
│
├── shared/
│   ├── widgets/              # Reusable UI components
│   ├── services/             # GitHub, connectivity, storage
│   └── utils/                # Helpers (URL detection, etc.)
│
└── core/
    ├── constants.dart        # App constants
    ├── exceptions.dart       # Custom exceptions
    └── logger.dart           # Debug logging
```

## Architecture

- **State Management**: Riverpod 2.x with code generation
- **Navigation**: GoRouter with shell routes
- **HTTP**: Dio with GitHub API
- **Local Storage**: Hive for offline queue
- **Auth**: flutter_appauth for GitHub OAuth

## Screens

| Screen | Description |
|--------|-------------|
| Login | GitHub OAuth authentication |
| Onboarding | First-time user tutorial |
| Inbox | Recent captures, quick capture |
| Compose | New capture with intent toggle |
| Queue | Processing queue (active/history) |
| Library | Notes grid with search/filter |
| Reading | Note detail with markdown |
| Settings | Account, preferences, debug |

## Data Flow

```
Mobile Capture
     ↓
GitHub PR (doublecopy-inbox label)
     ↓
Desktop Processing (DoubleCopy v1.1)
     ↓
Processed Note in Vault
     ↓
Mobile Library (read-only)
```

## Testing

```bash
# Unit tests
flutter test test/unit/

# Widget tests
flutter test test/widget/

# Integration tests
flutter test integration_test/
```

## Building

```bash
# iOS
flutter build ios

# Android
flutter build apk
flutter build appbundle
```

## Related Projects

- **DoubleCopy Desktop**: macOS menu bar app for clipboard capture
- **DoubleCopy v1.1 Workflow**: GitHub Actions for queue processing
- **Obsidian Vault Manager**: Skills and templates

## Version

v1.0.0 - Initial release

## License

Proprietary - KnowledgeFactory
