# YouTube OAuth Setup Tools

Tools for obtaining YouTube API credentials (Client ID, Client Secret, and Refresh Token) for accessing YouTube Data API v3 (Liked Videos).

---

## 📁 Files

| File/Folder | Purpose | For Who |
|-------------|---------|---------|
| `youtube_oauth_setup.html` | User-friendly web wizard (6 steps) | Non-technical users |
| `youtube_oauth_setup.py` | Python script (3 steps, more automated) | Developers |
| `youtube-oauth-plugin/` | Claude Code plugin (1 command, fully automated) | Claude Code users |
| `config.json` | Shared configuration file | Python script & Plugin |

---

## ⚙️ Configuration

### config.json (Single Source of Truth for Python)

```json
{
    "client_id": "YOUR_CLIENT_ID.apps.googleusercontent.com",
    "client_secret": "GOCSPX-YOUR_SECRET",
    "app_name": "YouTube Liked Videos Sync",
    "_version": "1.0.0-beta",
    "_updated": "2026-01-16"
}
```

### Updating Credentials (When Changing GCP Projects)

**Update TWO places:**

1. **`config.json`** - For Python script:
   ```json
   {
       "client_id": "NEW_CLIENT_ID.apps.googleusercontent.com",
       "client_secret": "GOCSPX-NEW_SECRET",
       "_updated": "YYYY-MM-DD"
   }
   ```

2. **`youtube_oauth_setup.html`** - For HTML wizard (find CONFIG near top):
   ```javascript
   const CONFIG = {
       CLIENT_ID: "NEW_CLIENT_ID.apps.googleusercontent.com",
       CLIENT_SECRET: "GOCSPX-NEW_SECRET",
       VERSION: "1.0.1-beta",
       LAST_UPDATED: "YYYY-MM-DD"
   };
   ```

---

## 🌐 Path 1: HTML Wizard (Non-Technical Users)

### Prerequisites
- Web browser (Chrome, Firefox, Safari, Edge)
- **That's it!** No installation required.

### Steps (6 manual steps, ~2 minutes)

1. **Open** `youtube_oauth_setup.html` in browser
2. **Open** OAuth Playground (click the button)
3. **Configure** credentials in OAuth Playground settings:
   - Click ⚙️ gear icon
   - Check "Use your own OAuth credentials"
   - Paste Client ID and Client Secret (use Copy buttons)
4. **Select scope**: YouTube Data API v3 → `youtube.readonly`
5. **Authorize**: Click "Authorize APIs" → Login → Allow
6. **Exchange**: Click "Exchange authorization code for tokens" → Copy refresh_token

### Output
Paste the refresh token into the wizard to generate final credentials in `.env` and JSON formats.

---

## 🐍 Path 2: Python Script (Developers)

### Prerequisites
1. **Python 3.7+**
2. **Install dependencies:**
   ```bash
   pip install google-auth-oauthlib google-api-python-client
   ```

### Steps (3 steps, ~1 minute)

1. **Run the script:**
   ```bash
   # Option A: Use config.json (recommended)
   python youtube_oauth_setup.py

   # Option B: Pass credentials directly
   python youtube_oauth_setup.py --client-id "..." --client-secret "..."

   # Option C: Interactive mode
   python youtube_oauth_setup.py --interactive
   ```

2. **Browser opens** → Login with Google → Click "Allow"

3. **Done!** Credentials are printed to terminal.

### All Command Options

```bash
python youtube_oauth_setup.py --help

Options:
  --client-id          OAuth Client ID
  --client-secret      OAuth Client Secret
  --client-secrets-file  Path to client_secret.json from GCP
  --config             Path to config.json (default: ./config.json)
  --interactive, -i    Prompt for credentials
  --output, -o         Save credentials to JSON file
  --port, -p           Local port for callback (default: 8080)
```

### Examples

```bash
# Use config.json in same directory
python youtube_oauth_setup.py

# Use custom config location
python youtube_oauth_setup.py --config /path/to/config.json

# Pass credentials directly
python youtube_oauth_setup.py \
  --client-id "123.apps.googleusercontent.com" \
  --client-secret "GOCSPX-xxx"

# Save output to file
python youtube_oauth_setup.py --output my_credentials.json

# Use different port if 8080 is busy
python youtube_oauth_setup.py --port 9000
```

---

## 🤖 Path 3: Claude Code Plugin (Fully Automated)

For users with Claude Code installed, this is the simplest option.

### Prerequisites
1. **Claude Code CLI** installed and authenticated
2. **Python 3.7+**
3. **Dependencies installed:**
   ```bash
   pip install google-auth-oauthlib google-api-python-client
   ```

### Installation

#### Option A: Via Plugin Command (Recommended)

```bash
# Add the marketplace (if not already added)
/plugin marketplace add zorrocheng-mc https://github.com/ZorroCheng-MC/obsidian-vault-manager-plugin

# Install the plugin
/plugin install youtube-oauth@zorrocheng-mc
```

#### Option B: Manual Installation

Copy the plugin folder to your Claude Code plugins directory:

```bash
cp -r youtube-oauth-plugin ~/.claude/plugins/youtube-oauth
```

### Plugin Structure

```
youtube-oauth-plugin/
├── .claude-plugin/
│   └── plugin.json          # Plugin metadata
├── commands/
│   └── youtube-oauth.md     # Slash command
├── scripts/
│   ├── youtube_oauth_setup.py  # OAuth script (self-contained)
│   └── config.json          # OAuth credentials
└── README.md
```

### Usage (1 command!)

```bash
# In Claude Code, just run:
/youtube-oauth

# Or with custom options:
/youtube-oauth --port 9000
/youtube-oauth --output my_credentials.json
```

### What Happens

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

**User effort**: Just Google login + consent click (same as before)
**Claude handles**: Everything else automatically

### Output

Claude presents credentials in a clean format:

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

---

## 📊 Comparison: HTML vs Python vs Claude Code

| Aspect | HTML Wizard | Python Script | Claude Code Skill |
|--------|-------------|---------------|-------------------|
| **Prerequisites** | None | Python + pip | Claude Code + Python + pip |
| **Steps** | 6 (manual) | 3 (automated) | 1 (command only) |
| **User interaction** | Manual copy/paste | Login + consent | Login + consent |
| **Browser handling** | Manual in OAuth Playground | Auto-opens, auto-captures | Auto-opens, auto-captures |
| **Config source** | Embedded in HTML | config.json | config.json |
| **Error handling** | Manual troubleshooting | Script errors | Claude guides you |
| **Best for** | Non-technical users | Developers | Claude Code users |
| **Offline capable** | ✅ Yes | ✅ Yes | ✅ Yes |

---

## 📊 Distribution Approaches

### Current: Approach A - Shared Credentials (Beta)

```
┌─────────────────────────────────────────────────────┐
│  Developer                    End User              │
│  ┌─────────────┐             ┌─────────────┐       │
│  │ Client ID   │────share───▶│ Uses shared │       │
│  │ Client Secret│            │ credentials │       │
│  └─────────────┘             └──────┬──────┘       │
│                                     │              │
│                              ┌──────▼──────┐       │
│                              │ Gets own    │       │
│                              │ Refresh Token│      │
│                              └─────────────┘       │
└─────────────────────────────────────────────────────┘
```

| Pros | Cons |
|------|------|
| ✅ Simplest for users | ⚠️ Shared quota |
| ✅ No GCP setup needed | ⚠️ Single point of failure |
| ✅ Quick onboarding | ⚠️ Must add test users manually |

**Best for:** Beta testing, small user base, trusted users

---

### Future: Approach B - Self-Service (Production)

```
┌─────────────────────────────────────────────────────┐
│  Each User                                          │
│  ┌─────────────┐                                   │
│  │ Own GCP     │                                   │
│  │ Project     │                                   │
│  └──────┬──────┘                                   │
│         │                                          │
│  ┌──────▼──────┐                                   │
│  │ Own Client  │                                   │
│  │ ID + Secret │                                   │
│  └──────┬──────┘                                   │
│         │                                          │
│  ┌──────▼──────┐                                   │
│  │ Own Refresh │                                   │
│  │ Token       │                                   │
│  └─────────────┘                                   │
└─────────────────────────────────────────────────────┘
```

| Pros | Cons |
|------|------|
| ✅ Complete isolation | ❌ More complex setup |
| ✅ No risk to developer | ❌ Each user needs GCP account |
| ✅ Unlimited scaling | ❌ ~15 min setup per user |

**Best for:** Production, public release, untrusted users

**Implementation needed:**
- [ ] Create GCP project setup guide with screenshots
- [ ] Add "self-service mode" to HTML wizard
- [ ] Video tutorial

---

### Future: Approach C - Hosted OAuth App

```
┌─────────────────────────────────────────────────────┐
│  Developer                    End User              │
│  ┌─────────────┐             ┌─────────────┐       │
│  │ Hosted Web  │◀───visit────│ Click       │       │
│  │ App         │             │ "Login"     │       │
│  └──────┬──────┘             └─────────────┘       │
│         │                                          │
│  ┌──────▼──────┐                                   │
│  │ Handles     │                                   │
│  │ OAuth Flow  │                                   │
│  └──────┬──────┘                                   │
│         │                                          │
│  ┌──────▼──────┐                                   │
│  │ Returns     │                                   │
│  │ Credentials │                                   │
│  └─────────────┘                                   │
└─────────────────────────────────────────────────────┘
```

| Pros | Cons |
|------|------|
| ✅ Best UX (1-click) | ❌ Requires hosting |
| ✅ No OAuth Playground | ❌ Shared credentials risk |
| ✅ Works on mobile | ❌ Server costs |

**Best for:** Consumer apps, non-technical users

**Implementation needed:**
- [ ] Create serverless function (Vercel/Cloudflare)
- [ ] Simple web UI with "Login with Google" button
- [ ] Token display page

---

## 🔐 Security Considerations

### What's Shared vs Private

| Credential | Who Has It | Risk if Leaked |
|------------|-----------|----------------|
| Client ID | Developer + All Users | Low - identifies app |
| Client Secret | Developer + All Users | Medium - for desktop apps, not truly secret |
| Refresh Token | Individual User Only | **High** - grants access to that user's data |

### Risk Mitigation

1. **Set API Quotas** in GCP Console to prevent abuse
2. **Monitor Usage** in GCP Console for anomalies
3. **Rotate Credentials** periodically by creating new OAuth client
4. **Limit Test Users** to known, trusted individuals during beta

### If Credentials Are Compromised

1. Go to [GCP Credentials](https://console.cloud.google.com/apis/credentials)
2. Delete the compromised OAuth client
3. Create a new OAuth client
4. Update `config.json` and `youtube_oauth_setup.html`
5. Notify users to re-authenticate

---

## 📝 OAuth Flow Explained

```
┌─────────┐     ┌─────────┐     ┌─────────┐     ┌─────────┐
│  User   │     │ OAuth   │     │ Google  │     │ YouTube │
│         │     │Playground│    │ Auth    │     │ API     │
└────┬────┘     └────┬────┘     └────┬────┘     └────┬────┘
     │               │               │               │
     │ 1. Open       │               │               │
     │──────────────▶│               │               │
     │               │               │               │
     │ 2. Configure  │               │               │
     │   credentials │               │               │
     │──────────────▶│               │               │
     │               │               │               │
     │               │ 3. Redirect   │               │
     │               │──────────────▶│               │
     │               │               │               │
     │               │   4. Login +  │               │
     │◀──────────────│◀──────────────│               │
     │      Consent  │               │               │
     │               │               │               │
     │ 5. Approve    │               │               │
     │──────────────▶│──────────────▶│               │
     │               │               │               │
     │               │ 6. Auth Code  │               │
     │               │◀──────────────│               │
     │               │               │               │
     │               │ 7. Exchange   │               │
     │               │   for tokens  │               │
     │               │──────────────▶│               │
     │               │               │               │
     │               │ 8. Refresh    │               │
     │               │    Token      │               │
     │               │◀──────────────│               │
     │               │               │               │
     │ 9. Copy token │               │               │
     │◀──────────────│               │               │
     │               │               │               │
     │                    Later...                   │
     │               │               │               │
     │ 10. Use refresh token to get access token    │
     │─────────────────────────────────────────────▶│
     │               │               │               │
     │ 11. Access YouTube data (Liked Videos)       │
     │◀─────────────────────────────────────────────│
```

### Why 3 Credentials?

| Credential | Purpose | Lifespan |
|------------|---------|----------|
| **Client ID** | Identifies your app to Google | Permanent |
| **Client Secret** | Proves your app's identity | Permanent |
| **Refresh Token** | Gets new access tokens for a specific user | Long-lived (until revoked) |

---

## 🛠️ Troubleshooting

### Common Errors

| Error | Cause | Solution |
|-------|-------|----------|
| `redirect_uri_mismatch` | Wrong redirect URI configured | Use OAuth Playground URL exactly |
| `access_denied` | User not in test users list | Add email to OAuth consent screen |
| `invalid_client` | Wrong Client ID/Secret | Check credentials in config |
| No refresh_token | Already authorized before | Revoke app access, try again |
| `quota_exceeded` | Too many API requests | Wait or increase quota in GCP |
| Port 8080 in use (Python) | Another app using port | Use `--port 8888` |

### Adding Test Users

Users must be added to your GCP project before they can authorize:

1. Go to [OAuth Consent Screen](https://console.cloud.google.com/apis/credentials/consent)
2. Scroll to "Test users"
3. Click "+ ADD USERS"
4. Enter user's Gmail address
5. Save

### Revoking App Access

If a user needs to re-authorize (e.g., no refresh_token received):
1. Go to [Google Account Permissions](https://myaccount.google.com/permissions)
2. Find the app name
3. Click "Remove Access"
4. Run OAuth flow again

---

## 📚 References

- [YouTube Data API v3 Documentation](https://developers.google.com/youtube/v3)
- [Google OAuth 2.0 Guide](https://developers.google.com/identity/protocols/oauth2)
- [OAuth Playground](https://developers.google.com/oauthplayground/)
- [GCP Console](https://console.cloud.google.com/)

---

## 📋 Changelog

### v1.1.0-beta (2026-01-16)
- Added Claude Code skill (`youtube-oauth.md`) for fully automated OAuth flow
- Updated comparison table to include all 3 paths
- Skill available as plugin for ZorroCheng-MC marketplace

### v1.0.0-beta (2026-01-16)
- Initial release
- HTML wizard with step-by-step guide
- Python script with config.json support
- Approach A (shared credentials) for beta testing
- Changed from Watch Later to Liked Videos (Watch Later not accessible via API)
