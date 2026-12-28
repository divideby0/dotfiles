#!/usr/bin/env bash
#
# Bootstrap a fresh macOS or Linux installation
#
# Usage:
#   git clone https://github.com/divideby0/dotfiles.git ~/dotfiles
#   cd ~/dotfiles
#   ./bootstrap.sh
#

set -e

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Source OS detection
source "$DOTFILES_DIR/scripts/lib/detect-os.sh"

OS=$(detect_os)
ARCH=$(detect_arch)

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
NC='\033[0m'

info() { echo -e "${BLUE}[INFO]${NC} $1"; }
success() { echo -e "${GREEN}[OK]${NC} $1"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

echo ""
echo "=========================================="
echo "  Dotfiles Bootstrap"
echo "=========================================="
echo ""
info "Dotfiles directory: $DOTFILES_DIR"
info "Detected OS: $OS ($ARCH)"
echo ""

# =============================================================================
# Pre-flight checks (OS-specific)
# =============================================================================

if [[ "$OS" == "macos" ]]; then
    # Check for Xcode Command Line Tools
    if ! xcode-select -p &>/dev/null; then
        info "Installing Xcode Command Line Tools..."
        xcode-select --install
        echo "Please complete the Xcode CLI tools installation and re-run this script."
        exit 0
    fi
    success "Xcode Command Line Tools installed"

    # Install Rosetta on Apple Silicon
    if [[ "$ARCH" == "arm64" ]]; then
        if ! /usr/bin/pgrep oahd &>/dev/null; then
            info "Installing Rosetta..."
            /usr/sbin/softwareupdate --install-rosetta --agree-to-license
        fi
        success "Rosetta installed"
    fi
elif [[ "$OS" == "debian" ]]; then
    info "Updating apt package lists..."
    sudo apt-get update
elif [[ "$OS" == "redhat" ]]; then
    info "Updating yum package lists..."
    sudo yum check-update || true
elif [[ "$OS" == "arch" ]]; then
    # Deliberately no `pacman -Sy`: a database refresh without a full upgrade
    # is a partial upgrade. install-pacman.sh says what to do on a 404.
    info "Arch Linux: installing from the current pacman database"
fi

# =============================================================================
# Make scripts executable
# =============================================================================
chmod +x "$DOTFILES_DIR/scripts/"*.sh 2>/dev/null || true
chmod +x "$DOTFILES_DIR/scripts/lib/"*.sh 2>/dev/null || true

# Per-machine settings (.local/config.yaml). Asked first, so the questions
# don't come up halfway through; applied near the end.
if [[ "$OS" == "macos" ]]; then
    "$DOTFILES_DIR/scripts/local-config.sh" init
    profile="$("$DOTFILES_DIR/scripts/local-config.sh" get homebrew_profile)"
    export HOMEBREW_PROFILE="${HOMEBREW_PROFILE:-${profile:-personal}}"
fi
chmod +x "$DOTFILES_DIR/install.sh"

# =============================================================================
# Passwordless sudo for the duration of the run
#
# Many casks shell out to sudo (pkg installers, system locations). A
# background `sudo -v` keep-alive doesn't help: every `brew` invocation
# runs `sudo --reset-timestamp` (Library/Homebrew/utils/sudo.sh), wiping
# the cached credential, so each cask re-prompts. Instead, authenticate
# once and install a temporary NOPASSWD sudoers drop-in, removed on exit.
# =============================================================================
SUDOERS_TMP="/etc/sudoers.d/zz-dotfiles-bootstrap"
cleanup_sudoers() {
    # Root-owned file in a world-readable dir: test -e works without sudo
    [[ -e "$SUDOERS_TMP" ]] && sudo rm -f "$SUDOERS_TMP"
    return 0
}
if command -v sudo &>/dev/null && sudo -n -k true 2>/dev/null \
    && [[ ! -e "$SUDOERS_TMP" ]]; then
    # Already passwordless via the user's own sudoers config: leave it be
    info "sudo is already passwordless; skipping temporary sudoers rule"
elif command -v sudo &>/dev/null; then
    info "Authenticating sudo (you should be prompted once)..."
    sudo -v
    rule="$(id -un) ALL=(ALL) NOPASSWD: ALL"
    tmp="$(mktemp)"
    echo "$rule" > "$tmp"
    if sudo visudo -cqf "$tmp" \
        && sudo install -m 0440 -o root -g 0 "$tmp" "$SUDOERS_TMP"; then
        trap cleanup_sudoers EXIT
        trap 'exit 130' INT
        trap 'exit 143' TERM
    else
        warn "Could not install temporary sudoers rule; expect sudo prompts"
    fi
    rm -f "$tmp"
fi

# =============================================================================
# Run installation scripts in order
# =============================================================================

# Step 1: Package manager setup
info "Step 1/8: Installing system packages..."
if [[ "$OS" == "macos" ]]; then
    "$DOTFILES_DIR/scripts/install-homebrew.sh"
elif [[ "$OS" == "debian" ]]; then
    "$DOTFILES_DIR/scripts/install-apt.sh"
elif [[ "$OS" == "redhat" ]]; then
    "$DOTFILES_DIR/scripts/install-yum.sh"
elif [[ "$OS" == "arch" ]]; then
    "$DOTFILES_DIR/scripts/install-pacman.sh"
elif [[ "$OS" == "synology" ]]; then
    warn "Synology detected - skipping system packages (limited support)"
else
    warn "Unknown OS - skipping system packages"
fi
# install-homebrew.sh runs in its own process: put a freshly installed brew
# on this script's PATH too, or later steps miss brew, gcloud and the rest.
if [[ "$OS" == "macos" ]] && ! command -v brew &>/dev/null && [[ -x /opt/homebrew/bin/brew ]]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
fi
echo ""

# Step 2: Oh My Zsh
info "Step 2/8: Installing Oh My Zsh..."
"$DOTFILES_DIR/scripts/install-oh-my-zsh.sh"
echo ""

# Step 3: Symlinks
info "Step 3/8: Creating symlinks..."
"$DOTFILES_DIR/install.sh"
echo ""

# Step 4: mise
info "Step 4/8: Installing mise and tools..."
"$DOTFILES_DIR/scripts/install-mise.sh"
echo ""

# install-mise.sh puts mise's shims on its own PATH only: add them here so
# uv (step 5) and the other mise-managed tools are found.
export PATH="${MISE_DATA_DIR:-$HOME/.local/share/mise}/shims:$HOME/.local/bin:$PATH"

# Step 5: uv tools (Python)
info "Step 5/8: Installing uv tools..."
"$DOTFILES_DIR/scripts/install-uv-tools.sh"
echo ""

# Step 6: gcloud components (macOS only - depends on the gcloud-cli cask)
if [[ "$OS" == "macos" ]]; then
    info "Step 6/8: Installing gcloud components..."
    "$DOTFILES_DIR/scripts/install-gcloud-components.sh"
else
    info "Step 6/8: Skipping gcloud components (macOS only)"
fi
echo ""

# Step 7: Claude Code (optional, skip on servers)
if [[ "$OS" == "macos" ]] || [[ -n "$INSTALL_CLAUDE" ]]; then
    info "Step 7/8: Installing Claude Code..."
    "$DOTFILES_DIR/scripts/install-claude-code.sh"
else
    info "Step 7/8: Skipping Claude Code (set INSTALL_CLAUDE=1 to install)"
fi
echo ""

# Step 8: Touch ID for sudo (macOS only; self-skips on remote/no-sensor)
if [[ "$OS" == "macos" ]]; then
    info "Step 8/8: Configuring Touch ID for sudo..."
    "$DOTFILES_DIR/scripts/setup-touchid-sudo.sh"
else
    info "Step 8/8: Skipping Touch ID for sudo (macOS only)"
fi
echo ""

if [[ "$OS" == "macos" ]]; then
    "$DOTFILES_DIR/scripts/local-config.sh" apply || warn "Local settings not applied"
    "$DOTFILES_DIR/scripts/local-config.sh" save || true
    echo ""
fi

# Last, because it may wait for a switch you flip in Rex: everything else is
# already done by now, and skipping it just prints how to finish later.
if [[ "$OS" == "macos" ]]; then
    "$DOTFILES_DIR/scripts/configure-rex.sh" --once \
        || warn "Rex not configured: run scripts/configure-rex.sh"
    echo ""
fi

# =============================================================================
# Post-install
# =============================================================================

echo ""
echo "=========================================="
echo "  Bootstrap Complete!"
echo "=========================================="
echo ""
info "Next steps:"
echo "  1. Restart your terminal (or run: exec zsh)"
echo "  2. Check .local/config.yaml (git name/email and other per-Mac values)"
echo "  3. Create ~/.zshrc.local for machine-specific settings"
echo "  4. Work through docs/post-bootstrap.md (licenses, sign-ins, permissions)"
echo ""
success "Done!"
