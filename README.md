# DoubleCopy

**Copy twice to capture** - AI-powered clipboard capture for Obsidian via Claude Code.

Available for **macOS** (desktop) and **Android** (mobile).

![Menu Bar](./doublecopy.jpg)

## How It Works

### macOS Desktop
1. **Copy any text** (Cmd+C)
2. **Copy again within 1.5 seconds** (Cmd+C)
3. **Done!** Content is sent to Claude Code's `/capture` command and saved to your Obsidian vault

No accessibility permissions required.

### Android Mobile
1. **Share from any app** → Select DoubleCopy
2. **Or select text** → Tap ⋮ menu → DoubleCopy
3. **Done!** Content is queued and synced to your Obsidian vault via GitHub

## Download

### Latest Release: [v1.1.1](https://github.com/ZorroCheng-MC/doublecopy/releases/tag/v1.1.1)

| Platform | Download |
|----------|----------|
| **macOS** | [DoubleCopy-1.1.1.dmg](https://github.com/ZorroCheng-MC/doublecopy/releases/download/v1.1.1/DoubleCopy-1.1.1.dmg) |
| **Android** | [DoubleCopy-Android-1.0.4.apk](https://github.com/ZorroCheng-MC/doublecopy/releases/download/v1.1.1/DoubleCopy-Android-1.0.4.apk) |

Or go to [Releases](https://github.com/ZorroCheng-MC/doublecopy/releases) to download.

## Prerequisites

DoubleCopy requires:

| Requirement | Description |
|-------------|-------------|
| **Claude Code CLI** | [Install Guide](https://docs.anthropic.com/en/docs/claude-code) |
| **Obsidian** | [Download](https://obsidian.md/download) |
| **Obsidian Local REST API** | [Install Plugin](obsidian://show-plugin?id=obsidian-local-rest-api) |
| **Vault Manager Skill** | [GitHub](https://github.com/ZorroCheng-MC/obsidian-vault-manager) |

The app will check these prerequisites on first launch and guide you through setup.

## Install (macOS)

1. Download `DoubleCopy-1.1.1.dmg` from [Releases](https://github.com/ZorroCheng-MC/doublecopy/releases/tag/v1.1.1)
2. Open the DMG and drag `DoubleCopy.app` to Applications
3. Launch from Applications
4. Complete the prerequisites check
5. Set your Obsidian vault path in Preferences
6. App appears in menu bar ✓

## Install (Android APK Testing)

Since the app is not on the Play Store, you need to enable APK installation from unknown sources.

### Step 1: Download the APK

**Option A: Direct download on phone**
1. Open [Releases](https://github.com/ZorroCheng-MC/doublecopy/releases/tag/v1.1.1) in your phone's browser
2. Tap `DoubleCopy-Android-1.0.4.apk` to download
3. When download completes, tap the notification to install

**Option B: Transfer from computer**
1. Download the APK to your computer
2. Connect phone via USB cable
3. Copy APK to phone's Downloads folder
4. Open Files app on phone and tap the APK

### Step 2: Enable Unknown Sources

When you tap the APK, Android will prompt you to allow installation. The steps vary by Android version:

**Android 8.0+ (Oreo and newer)**
1. Tap "Settings" when prompted
2. Enable "Allow from this source" for your browser/file manager
3. Go back and tap "Install"

**Android 7.x and earlier**
1. Go to Settings → Security
2. Enable "Unknown sources"
3. Return to the APK and tap "Install"

### Step 3: First Launch Setup

1. Open DoubleCopy app
2. Tap "Login with GitHub" and authorize the app
3. The app will auto-detect your Obsidian vault repository
4. Grant any requested permissions

### Using the App

**Share from any app:**
- Tap Share → DoubleCopy

**Select text and capture:**
1. Long-press to select text in any app
2. Tap the ⋮ (three dots) overflow menu
3. Tap "DoubleCopy"

### Troubleshooting Android Installation

| Issue | Solution |
|-------|----------|
| "App not installed" | Check if an older version exists and uninstall it first |
| "Parse error" | Re-download the APK, file may be corrupted |
| "Blocked by Play Protect" | Tap "More details" → "Install anyway" |
| Can't find overflow menu | Some apps hide it - try a different app like Chrome |

## Why DoubleCopy?

Most clipboard managers require Accessibility permissions. DoubleCopy doesn't.

| Feature | DoubleCopy | Others |
|---------|------------|--------|
| Accessibility Permission | ❌ Not needed | ✅ Required |
| Full Disk Access | ❌ Not needed | Often required |
| Keyboard Monitoring | ❌ None | ✅ Required |

**The trick:** macOS clipboard has a `changeCount` that increments on every Cmd+C - even for identical content. We detect two increments with same content = double copy.

## Menu Bar Options

| Option | Description |
|--------|-------------|
| **Status** | Shows Active, Paused, or ⚠️ Setup Incomplete |
| **Pause/Resume** | Toggle clipboard watching |
| **Check Prerequisites** | Verify all requirements are met |
| **Preferences** | Set vault path and AI agent |
| **View Logs** | See activity log |
| **Quit** | Exit the app |

## Supported Content

| Content Type | Status |
|--------------|--------|
| Text | ✅ Supported |
| URLs | ✅ Supported (auto-detected) |
| Images | 🔜 Coming soon |
| Files | 🔜 Coming soon |

## File Locations

```
~/.doublecopy/
├── config.json        # Settings (vault path, agent, etc.)
├── watcher.log        # Activity log
└── capture.sh         # Capture script
```

## Build from Source

```bash
./build-app.sh   # Compile the Swift app
./build-dmg.sh   # Create distributable DMG
```

Requires: macOS 11+, Xcode Command Line Tools

## Troubleshooting

### "Claude Authentication Required"
Run `claude` in Terminal to log in to your Anthropic account.

### "Cannot Connect to Obsidian"
Make sure Obsidian is running and the Local REST API plugin is enabled.

### "/capture Command Not Available"
Install the Vault Manager Skill from the GitHub repository.

## License

MIT
