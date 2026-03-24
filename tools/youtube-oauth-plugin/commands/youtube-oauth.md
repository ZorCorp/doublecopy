---
description: Obtain YouTube API credentials (refresh token) via automated OAuth flow
argument-hint: [--port PORT] [--output FILE]
allowed-tools: [Bash, Read]
---

# YouTube OAuth Setup

Automates YouTube API credential retrieval using the bundled Python OAuth script.

## Arguments

$ARGUMENTS

Supported options:
- `--port PORT`: Use custom port for OAuth callback (default: 8080)
- `--output FILE`: Save credentials to JSON file

## Execution Steps

### Step 1: Check Prerequisites

First, verify Python and dependencies are available:

```bash
# Check Python
python3 --version

# Check dependencies
python3 -c "from google_auth_oauthlib.flow import InstalledAppFlow; print('Dependencies OK')"
```

If dependencies are missing, install them:
```bash
pip install google-auth-oauthlib google-api-python-client
```

### Step 2: Locate Script

The Python script is bundled with this plugin. Find it at:
```
{PLUGIN_DIR}/scripts/youtube_oauth_setup.py
```

Use `Read` tool to verify the script exists before running.

### Step 3: Run OAuth Flow

Execute the script from the plugin's scripts directory:

```bash
cd {PLUGIN_DIR}/scripts && python3 youtube_oauth_setup.py $ARGUMENTS
```

The script will:
1. Open user's browser automatically
2. Wait for Google login and consent (USER MUST COMPLETE THIS)
3. Capture OAuth callback on localhost
4. Output credentials to terminal

### Step 4: Present Results

Format the credentials nicely for the user:

```
╔══════════════════════════════════════════════════════════╗
║  YouTube API Credentials - Ready to Use                  ║
╠══════════════════════════════════════════════════════════╣
║                                                          ║
║  📋 Environment Variables (.env)                         ║
║  ─────────────────────────────────────────────────────── ║
║  YOUTUBE_CLIENT_ID=...                                   ║
║  YOUTUBE_CLIENT_SECRET=...                               ║
║  YOUTUBE_REFRESH_TOKEN=...                               ║
║                                                          ║
║  📋 JSON Format                                          ║
║  ─────────────────────────────────────────────────────── ║
║  { "youtube": { ... } }                                  ║
║                                                          ║
╚══════════════════════════════════════════════════════════╝
```

## Error Handling

| Error | Solution |
|-------|----------|
| Port 8080 in use | Run with `--port 8888` |
| No refresh token | User may need to revoke access at https://myaccount.google.com/permissions and retry |
| Dependencies missing | Run `pip install google-auth-oauthlib google-api-python-client` |
| config.json not found | Use `--interactive` flag or provide `--client-id` and `--client-secret` |

## Security Notes

- The refresh token grants access to user's YouTube data
- Never log or display full tokens in conversation history
- Remind user to keep credentials secure and not commit to public repos
