# YouTube OAuth Plugin

A Claude Code plugin that automates YouTube API credential retrieval.

## Features

- **One-command setup**: Just run `/youtube-oauth`
- **Automatic browser handling**: Opens browser, captures OAuth callback
- **Pre-configured credentials**: Uses shared Client ID/Secret (beta)
- **Multiple output formats**: .env and JSON formats

## Installation

### Option 1: Via Plugin Command (Recommended)

```bash
# Add the marketplace (if not already added)
/plugin marketplace add zorrocheng-mc https://github.com/ZorroCheng-MC/obsidian-vault-manager-plugin

# Install the plugin
/plugin install youtube-oauth@zorrocheng-mc
```

### Option 2: Manual Installation

1. Clone or download this plugin folder
2. Copy to your Claude Code plugins directory:
   ```bash
   cp -r youtube-oauth-plugin ~/.claude/plugins/youtube-oauth
   ```

## Prerequisites

Before using, ensure you have:

1. **Python 3.7+** installed
2. **Google OAuth dependencies**:
   ```bash
   pip install google-auth-oauthlib google-api-python-client
   ```

## Usage

```bash
# Basic usage - runs OAuth flow with default settings
/youtube-oauth

# Custom port (if 8080 is busy)
/youtube-oauth --port 9000

# Save credentials to file
/youtube-oauth --output my_credentials.json
```

## What Happens

```
┌─────────────────────────────────────────────────────────┐
│  1. Claude checks Python and dependencies               │
│         ↓                                               │
│  2. Claude runs youtube_oauth_setup.py                  │
│         ↓                                               │
│  3. Browser opens → YOU log in + consent                │
│         ↓                                               │
│  4. Script captures callback automatically              │
│         ↓                                               │
│  5. Claude formats and displays credentials             │
└─────────────────────────────────────────────────────────┘
```

**User effort**: Just Google login + consent click
**Claude handles**: Everything else

## Output

After successful OAuth flow:

```
╔══════════════════════════════════════════════════════════╗
║  YouTube API Credentials - Ready to Use                  ║
╠══════════════════════════════════════════════════════════╣
║                                                          ║
║  📋 Environment Variables (.env)                         ║
║  YOUTUBE_CLIENT_ID=...                                   ║
║  YOUTUBE_CLIENT_SECRET=...                               ║
║  YOUTUBE_REFRESH_TOKEN=...                               ║
║                                                          ║
║  📋 JSON Format                                          ║
║  { "youtube": { ... } }                                  ║
║                                                          ║
╚══════════════════════════════════════════════════════════╝
```

## Configuration

The plugin includes pre-configured OAuth credentials in `scripts/config.json`.

### For Beta Users (Default)
Uses shared credentials - no GCP setup needed.

### For Self-Service (Advanced)
Create your own GCP project and update `scripts/config.json`:

```json
{
    "client_id": "YOUR_CLIENT_ID.apps.googleusercontent.com",
    "client_secret": "GOCSPX-YOUR_SECRET",
    "app_name": "Your App Name"
}
```

## Troubleshooting

| Issue | Solution |
|-------|----------|
| Port 8080 in use | Use `--port 8888` |
| No refresh token | Revoke access at https://myaccount.google.com/permissions |
| `access_denied` | Ask app owner to add you as test user |
| Dependencies missing | `pip install google-auth-oauthlib google-api-python-client` |

## Plugin Structure

```
youtube-oauth-plugin/
├── .claude-plugin/
│   └── plugin.json          # Plugin metadata
├── commands/
│   └── youtube-oauth.md     # Slash command definition
├── scripts/
│   ├── youtube_oauth_setup.py  # OAuth automation script
│   └── config.json          # OAuth client credentials
└── README.md
```

## Security

- **Client ID/Secret**: Shared for beta (identifies the app)
- **Refresh Token**: User-specific (grants access to YOUR data only)
- Keep your refresh token secure and never commit to public repos

## Version

- **Plugin Version**: 1.1.0
- **Config Version**: 1.1.0-beta

## Author

[ZorroCheng-MC](https://github.com/ZorroCheng-MC)

## License

MIT
