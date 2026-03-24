#!/bin/bash
#
# DoubleCopy Development Environment Setup
# =========================================
# Run this script on a fresh Mac to set up all development tools.
# Prerequisites: Xcode must be installed from the App Store.
#
# Usage: ./dc_dev.sh
#

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

print_header() {
    echo ""
    echo -e "${BLUE}═══════════════════════════════════════════════════════════${NC}"
    echo -e "${BLUE}  $1${NC}"
    echo -e "${BLUE}═══════════════════════════════════════════════════════════${NC}"
}

print_step() {
    echo -e "${YELLOW}→ $1${NC}"
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_skip() {
    echo -e "${GREEN}• $1 (already installed)${NC}"
}

# Check if a command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

print_header "DoubleCopy Development Environment Setup"

echo ""
echo "This script will install:"
echo "  • Xcode Command Line Tools"
echo "  • Homebrew (package manager)"
echo "  • Node.js (for Claude Code)"
echo "  • Java/OpenJDK (for Android)"
echo "  • Android SDK & Platform Tools"
echo "  • Flutter SDK"
echo "  • CocoaPods (for iOS)"
echo "  • GitHub CLI"
echo "  • Claude Code CLI"
echo ""
read -p "Press Enter to continue or Ctrl+C to cancel..."

# ============================================================
# 1. Xcode Command Line Tools
# ============================================================
print_header "1/9 Xcode Command Line Tools"

if xcode-select -p &>/dev/null; then
    print_skip "Xcode Command Line Tools"
else
    print_step "Installing Xcode Command Line Tools..."
    xcode-select --install
    echo "Please complete the installation dialog, then press Enter..."
    read -p ""
fi

# Accept Xcode license if needed
print_step "Accepting Xcode license..."
sudo xcodebuild -license accept 2>/dev/null || true

# ============================================================
# 2. Homebrew
# ============================================================
print_header "2/9 Homebrew"

if command_exists brew; then
    print_skip "Homebrew"
    print_step "Updating Homebrew..."
    brew update
else
    print_step "Installing Homebrew..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

    # Add to PATH for Apple Silicon Macs
    if [[ $(uname -m) == "arm64" ]]; then
        echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> ~/.zprofile
        eval "$(/opt/homebrew/bin/brew shellenv)"
    fi
fi
print_success "Homebrew ready"

# ============================================================
# 3. Node.js
# ============================================================
print_header "3/9 Node.js"

if command_exists node; then
    NODE_VERSION=$(node --version)
    print_skip "Node.js $NODE_VERSION"
else
    print_step "Installing Node.js via Homebrew..."
    brew install node
fi
print_success "Node.js ready: $(node --version)"

# ============================================================
# 4. Java / OpenJDK
# ============================================================
print_header "4/9 Java / OpenJDK"

if command_exists java && java -version 2>&1 | grep -q "version"; then
    JAVA_VERSION=$(java -version 2>&1 | head -1)
    print_skip "Java ($JAVA_VERSION)"
else
    print_step "Installing OpenJDK 17 via Homebrew..."
    brew install openjdk@17

    # Symlink for system Java wrappers
    sudo ln -sfn $(brew --prefix)/opt/openjdk@17/libexec/openjdk.jdk /Library/Java/JavaVirtualMachines/openjdk-17.jdk 2>/dev/null || true

    # Add to PATH
    echo 'export PATH="$(brew --prefix)/opt/openjdk@17/bin:$PATH"' >> ~/.zshrc
    export PATH="$(brew --prefix)/opt/openjdk@17/bin:$PATH"
fi
print_success "Java ready"

# ============================================================
# 5. Android SDK
# ============================================================
print_header "5/9 Android SDK"

ANDROID_HOME="$HOME/Library/Android/sdk"

if [ -d "$ANDROID_HOME" ] && [ -f "$ANDROID_HOME/platform-tools/adb" ]; then
    print_skip "Android SDK"
else
    print_step "Installing Android Command Line Tools..."

    # Create Android SDK directory
    mkdir -p "$ANDROID_HOME/cmdline-tools"

    # Download command line tools
    CMDLINE_TOOLS_URL="https://dl.google.com/android/repository/commandlinetools-mac-11076708_latest.zip"
    print_step "Downloading Android command line tools..."
    curl -L "$CMDLINE_TOOLS_URL" -o /tmp/cmdline-tools.zip

    # Extract and organize
    unzip -q /tmp/cmdline-tools.zip -d /tmp/
    mv /tmp/cmdline-tools "$ANDROID_HOME/cmdline-tools/latest"
    rm /tmp/cmdline-tools.zip

    # Add to PATH
    cat >> ~/.zshrc << 'EOF'

# Android SDK
export ANDROID_HOME="$HOME/Library/Android/sdk"
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"
export PATH="$ANDROID_HOME/platform-tools:$PATH"
export PATH="$ANDROID_HOME/emulator:$PATH"
EOF

    export ANDROID_HOME="$HOME/Library/Android/sdk"
    export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"

    # Accept licenses
    print_step "Accepting Android SDK licenses..."
    yes | "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --licenses >/dev/null 2>&1 || true

    # Install required SDK components
    print_step "Installing Android SDK components (this may take a while)..."
    "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" \
        "platform-tools" \
        "platforms;android-34" \
        "build-tools;34.0.0" \
        "emulator" \
        "system-images;android-34;google_apis;arm64-v8a"
fi

export PATH="$ANDROID_HOME/platform-tools:$PATH"
print_success "Android SDK ready"

# ============================================================
# 6. Flutter SDK
# ============================================================
print_header "6/9 Flutter SDK"

FLUTTER_HOME="$HOME/development/flutter"

if command_exists flutter; then
    FLUTTER_VERSION=$(flutter --version | head -1)
    print_skip "Flutter"
else
    print_step "Installing Flutter SDK..."

    # Create development directory
    mkdir -p "$HOME/development"

    # Clone Flutter
    git clone https://github.com/flutter/flutter.git -b stable "$FLUTTER_HOME"

    # Add to PATH
    cat >> ~/.zshrc << 'EOF'

# Flutter SDK
export PATH="$HOME/development/flutter/bin:$PATH"
EOF

    export PATH="$FLUTTER_HOME/bin:$PATH"
fi

print_step "Running Flutter doctor..."
flutter doctor --android-licenses <<< "y" 2>/dev/null || true
flutter precache
print_success "Flutter ready"

# ============================================================
# 7. CocoaPods
# ============================================================
print_header "7/9 CocoaPods"

if command_exists pod; then
    POD_VERSION=$(pod --version)
    print_skip "CocoaPods $POD_VERSION"
else
    print_step "Installing CocoaPods..."
    brew install cocoapods
fi
print_success "CocoaPods ready"

# ============================================================
# 8. GitHub CLI
# ============================================================
print_header "8/9 GitHub CLI"

if command_exists gh; then
    print_skip "GitHub CLI"
else
    print_step "Installing GitHub CLI..."
    brew install gh
fi
print_success "GitHub CLI ready"

# ============================================================
# 9. Claude Code CLI
# ============================================================
print_header "9/9 Claude Code CLI"

if command_exists claude; then
    print_skip "Claude Code CLI"
else
    print_step "Installing Claude Code CLI..."
    npm install -g @anthropic-ai/claude-code
fi
print_success "Claude Code CLI ready"

# ============================================================
# Final Setup
# ============================================================
print_header "Final Setup"

print_step "Running Flutter doctor to verify setup..."
echo ""
flutter doctor -v

echo ""
print_header "Setup Complete!"
echo ""
echo "Installed tools:"
echo "  • Xcode Command Line Tools"
echo "  • Homebrew: $(brew --version | head -1)"
echo "  • Node.js: $(node --version)"
echo "  • Java: $(java -version 2>&1 | head -1)"
echo "  • Android SDK: $ANDROID_HOME"
echo "  • Flutter: $(flutter --version | head -1)"
echo "  • CocoaPods: $(pod --version)"
echo "  • GitHub CLI: $(gh --version | head -1)"
echo "  • Claude Code: $(claude --version 2>/dev/null || echo 'installed')"
echo ""
echo -e "${YELLOW}Next steps:${NC}"
echo "  1. Restart your terminal (or run: source ~/.zshrc)"
echo "  2. Run 'gh auth login' to authenticate GitHub CLI"
echo "  3. Run 'claude' to authenticate Claude Code"
echo "  4. Clone the repo: git clone https://github.com/ZorroCheng-MC/doublecopy.git"
echo "  5. cd doublecopy/mobile && flutter pub get"
echo "  6. flutter run  # to test on connected device"
echo ""
echo -e "${GREEN}Happy coding!${NC}"
