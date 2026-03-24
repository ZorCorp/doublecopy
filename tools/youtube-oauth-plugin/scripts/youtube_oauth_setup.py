#!/usr/bin/env python3
"""
YouTube OAuth Credentials Setup Script

This script helps you obtain YouTube API credentials (Client ID, Client Secret,
and Refresh Token) for accessing YouTube Data API v3.

Prerequisites:
    1. Python 3.7+
    2. Install dependencies: pip install google-auth-oauthlib google-api-python-client

Usage:
    Option 1 - Using config.json (recommended):
        python youtube_oauth_setup.py

    Option 2 - Using command-line arguments:
        python youtube_oauth_setup.py --client-id YOUR_CLIENT_ID --client-secret YOUR_CLIENT_SECRET

    Option 3 - Using a client_secret.json file from Google Cloud Console:
        python youtube_oauth_setup.py --client-secrets-file /path/to/client_secret.json

    Option 4 - Interactive mode (will prompt for credentials):
        python youtube_oauth_setup.py --interactive

Steps performed by this script:
    1. Opens a browser window for Google OAuth consent
    2. User logs in and grants YouTube read-only access
    3. Captures the authorization code via local callback server
    4. Exchanges the code for a refresh token
    5. Outputs all credentials ready for use

Note: The refresh token is long-lived and can be used to obtain new access tokens
      without requiring user interaction again.
"""

import argparse
import json
import sys
import os

try:
    from google_auth_oauthlib.flow import InstalledAppFlow
except ImportError:
    print("Error: Required packages not installed.")
    print("Please run: pip install google-auth-oauthlib google-api-python-client")
    sys.exit(1)

# YouTube readonly scope - sufficient for reading Liked Videos
SCOPES = ["https://www.googleapis.com/auth/youtube.readonly"]

# Default config file path (same directory as script)
DEFAULT_CONFIG_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "config.json")


def load_config_from_file(config_path: str) -> dict:
    """Load configuration from config.json file."""
    if not os.path.exists(config_path):
        return None

    try:
        with open(config_path, 'r') as f:
            config = json.load(f)

        # Validate required fields
        if 'client_id' in config and 'client_secret' in config:
            return config
        else:
            print(f"Warning: config.json missing required fields (client_id, client_secret)")
            return None
    except json.JSONDecodeError as e:
        print(f"Warning: Invalid JSON in config file: {e}")
        return None


def create_client_config(client_id: str, client_secret: str) -> dict:
    """Create OAuth client configuration dictionary."""
    return {
        "installed": {
            "client_id": client_id,
            "client_secret": client_secret,
            "redirect_uris": ["http://localhost:8080/", "urn:ietf:wg:oauth:2.0:oob"],
            "auth_uri": "https://accounts.google.com/o/oauth2/auth",
            "token_uri": "https://oauth2.googleapis.com/token"
        }
    }


def get_credentials_interactive() -> tuple:
    """Prompt user for credentials interactively."""
    print("\n=== YouTube OAuth Setup ===\n")
    print("You need OAuth client credentials from Google Cloud Console.")
    print("To create them:")
    print("  1. Go to https://console.cloud.google.com/apis/credentials")
    print("  2. Click '+ CREATE CREDENTIALS' > 'OAuth client ID'")
    print("  3. Select 'Desktop app' as application type")
    print("  4. Copy the Client ID and Client Secret\n")

    client_id = input("Enter Client ID: ").strip()
    client_secret = input("Enter Client Secret: ").strip()

    if not client_id or not client_secret:
        print("Error: Both Client ID and Client Secret are required.")
        sys.exit(1)

    return client_id, client_secret


def run_oauth_flow(client_config: dict, port: int = 8080) -> dict:
    """Run the OAuth flow and return credentials."""
    print(f"\nStarting OAuth flow on http://localhost:{port}/")
    print("A browser window will open for Google authentication...")
    print("(If it doesn't open automatically, check your terminal for a URL)\n")

    flow = InstalledAppFlow.from_client_config(client_config, SCOPES)

    try:
        credentials = flow.run_local_server(
            port=port,
            prompt="consent",
            access_type="offline"
        )
    except Exception as e:
        print(f"\nError during OAuth flow: {e}")
        print("\nTrying alternative port 8888...")
        try:
            credentials = flow.run_local_server(
                port=8888,
                prompt="consent",
                access_type="offline"
            )
        except Exception as e2:
            print(f"Error: {e2}")
            sys.exit(1)

    return credentials


def output_credentials(client_id: str, client_secret: str, refresh_token: str, output_file: str = None):
    """Output the credentials in various formats."""

    print("\n" + "=" * 60)
    print("   YouTube API Credentials - Successfully Generated!")
    print("=" * 60)

    # Environment variable format
    print("\n--- Environment Variables (copy to .env file) ---\n")
    env_output = f"""YOUTUBE_CLIENT_ID={client_id}
YOUTUBE_CLIENT_SECRET={client_secret}
YOUTUBE_REFRESH_TOKEN={refresh_token}"""
    print(env_output)

    # JSON format
    print("\n--- JSON Format ---\n")
    json_output = {
        "youtube": {
            "client_id": client_id,
            "client_secret": client_secret,
            "refresh_token": refresh_token
        }
    }
    print(json.dumps(json_output, indent=2))

    # Save to file if specified
    if output_file:
        with open(output_file, 'w') as f:
            json.dump(json_output, f, indent=2)
        print(f"\n--- Credentials saved to: {output_file} ---")

    print("\n" + "=" * 60)
    print("IMPORTANT: Keep these credentials secure!")
    print("Do not commit them to public repositories.")
    print("=" * 60 + "\n")


def main():
    parser = argparse.ArgumentParser(
        description="YouTube OAuth Credentials Setup Script",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  %(prog)s                                    # Use config.json (recommended)
  %(prog)s --client-id ABC123 --client-secret XYZ789
  %(prog)s --client-secrets-file ~/client_secret.json
  %(prog)s --interactive                      # Prompt for credentials
  %(prog)s --output credentials.json          # Save output to file
        """
    )

    parser.add_argument(
        "--client-id",
        help="OAuth Client ID from Google Cloud Console"
    )
    parser.add_argument(
        "--client-secret",
        help="OAuth Client Secret from Google Cloud Console"
    )
    parser.add_argument(
        "--client-secrets-file",
        help="Path to client_secret.json downloaded from Google Cloud Console"
    )
    parser.add_argument(
        "--config",
        default=DEFAULT_CONFIG_PATH,
        help=f"Path to config.json file (default: {DEFAULT_CONFIG_PATH})"
    )
    parser.add_argument(
        "--interactive", "-i",
        action="store_true",
        help="Prompt for credentials interactively"
    )
    parser.add_argument(
        "--output", "-o",
        help="Output file path to save credentials as JSON"
    )
    parser.add_argument(
        "--port", "-p",
        type=int,
        default=8080,
        help="Local port for OAuth callback (default: 8080)"
    )

    args = parser.parse_args()

    client_id = None
    client_secret = None
    client_config = None

    # Priority 1: client_secrets_file
    if args.client_secrets_file:
        if not os.path.exists(args.client_secrets_file):
            print(f"Error: File not found: {args.client_secrets_file}")
            sys.exit(1)

        with open(args.client_secrets_file, 'r') as f:
            client_config = json.load(f)

        if "installed" in client_config:
            client_id = client_config["installed"]["client_id"]
            client_secret = client_config["installed"]["client_secret"]
        elif "web" in client_config:
            client_id = client_config["web"]["client_id"]
            client_secret = client_config["web"]["client_secret"]
        else:
            print("Error: Invalid client secrets file format")
            sys.exit(1)

    # Priority 2: Command-line arguments
    elif args.client_id and args.client_secret:
        client_id = args.client_id
        client_secret = args.client_secret
        client_config = create_client_config(client_id, client_secret)

    elif args.client_id or args.client_secret:
        print("Error: Both --client-id and --client-secret are required")
        sys.exit(1)

    # Priority 3: Interactive mode
    elif args.interactive:
        client_id, client_secret = get_credentials_interactive()
        client_config = create_client_config(client_id, client_secret)

    # Priority 4: config.json file
    else:
        config = load_config_from_file(args.config)
        if config:
            client_id = config['client_id']
            client_secret = config['client_secret']
            client_config = create_client_config(client_id, client_secret)
            print(f"Loaded credentials from: {args.config}")
            print(f"  App: {config.get('app_name', 'Unknown')}")
            print(f"  Version: {config.get('_version', 'Unknown')}")
        else:
            print(f"No config.json found at {args.config}")
            print("Please either:")
            print("  1. Create config.json with client_id and client_secret")
            print("  2. Use --client-id and --client-secret arguments")
            print("  3. Use --interactive flag to enter credentials manually")
            sys.exit(1)

    # Run OAuth flow
    credentials = run_oauth_flow(client_config, args.port)

    if not credentials.refresh_token:
        print("\nWarning: No refresh token received!")
        print("This can happen if you've already authorized this app before.")
        print("Try revoking access at https://myaccount.google.com/permissions")
        print("Then run this script again.\n")
        sys.exit(1)

    # Output credentials
    output_credentials(
        client_id=client_id,
        client_secret=client_secret,
        refresh_token=credentials.refresh_token,
        output_file=args.output
    )


if __name__ == "__main__":
    main()
