#!/usr/bin/env bash
#
# Dotfiles installer
# Creates symlinks from home directory to dotfiles in this repo
#

set -e

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

info() { echo -e "${BLUE}[INFO]${NC} $1"; }
success() { echo -e "${GREEN}[OK]${NC} $1"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1"; }

# Backup existing file if it exists and is not a symlink
backup_if_exists() {
    local target="$1"
    if [[ -e "$target" && ! -L "$target" ]]; then
        mkdir -p "$BACKUP_DIR"
        mv "$target" "$BACKUP_DIR/"
        warn "Backed up existing $target to $BACKUP_DIR/"
    elif [[ -L "$target" ]]; then
        rm "$target"
    fi
}

# Create symlink
link_file() {
    local src="$1"
    local dst="$2"

    # Already right: leave it, so a re-run changes nothing and says so.
    if [[ -L "$dst" && "$(readlink "$dst")" == "$src" ]]; then
        info "Already linked $dst"
        return
    fi

    backup_if_exists "$dst"

    # Create parent directory if needed
    mkdir -p "$(dirname "$dst")"

    ln -s "$src" "$dst"
    success "Linked $dst -> $src"
}

echo ""
echo "=========================================="
echo "  Dotfiles Installer"
echo "=========================================="
echo ""
info "Dotfiles directory: $DOTFILES_DIR"
echo ""

# =============================================================================
# Shell configuration
# =============================================================================
info "Installing shell configuration..."

# Omarchy (omarchy-zsh) owns ~/.zshrc: it loads Omarchy's shell defaults, and
# this repo's zshrc is layered on top by one source line, so Omarchy's base
# stays and these settings win where they overlap. Everywhere else the
# zshrc is linked as before.
OMARCHY_ZSH=/usr/share/omarchy-zsh/shell/all
ZSHRC_SOURCE_LINE="[[ -f \"$DOTFILES_DIR/shell/zshrc\" ]] && source \"$DOTFILES_DIR/shell/zshrc\"  # dotfiles"
if [[ -f "$OMARCHY_ZSH" ]]; then
    # A ~/.zshrc linked here by an older run would make the append below
    # write into this repo: put Omarchy's own template back first.
    if [[ -L "$HOME/.zshrc" ]] && [[ "$(readlink "$HOME/.zshrc")" == "$DOTFILES_DIR"/* ]]; then
        rm "$HOME/.zshrc"
    fi
    if [[ ! -f "$HOME/.zshrc" ]] && [[ -f /usr/share/omarchy-zsh/templates/zshrc ]]; then
        cp /usr/share/omarchy-zsh/templates/zshrc "$HOME/.zshrc"
    fi
    if grep -qF "$DOTFILES_DIR/shell/zshrc" "$HOME/.zshrc" 2>/dev/null; then
        success "Already layered: ~/.zshrc sources the dotfiles zshrc"
    else
        printf '\n# Layered by divideby0/dotfiles install.sh, after Omarchy'"'"'s defaults\n%s\n' "$ZSHRC_SOURCE_LINE" >> "$HOME/.zshrc"
        success "Layered the dotfiles zshrc on top of Omarchy's ~/.zshrc"
    fi
else
    link_file "$DOTFILES_DIR/shell/zshrc" "$HOME/.zshrc"
fi
link_file "$DOTFILES_DIR/shell/zshenv" "$HOME/.zshenv"
link_file "$DOTFILES_DIR/shell/zprofile" "$HOME/.zprofile"

# =============================================================================
# Git configuration
# =============================================================================
info "Installing Git configuration..."

link_file "$DOTFILES_DIR/git/gitconfig" "$HOME/.gitconfig"
link_file "$DOTFILES_DIR/git/gitignore_global" "$HOME/.gitignore_global"

# =============================================================================
# Starship prompt
# =============================================================================
info "Installing Starship configuration..."

mkdir -p "$HOME/.config"
link_file "$DOTFILES_DIR/config/starship.toml" "$HOME/.config/starship.toml"

# gh (GitHub CLI)
mkdir -p "$HOME/.config/gh"
link_file "$DOTFILES_DIR/config/gh/config.yml" "$HOME/.config/gh/config.yml"

# tmux (Omarchy's config, adjusted for macOS)
link_file "$DOTFILES_DIR/config/tmux/tmux.conf" "$HOME/.config/tmux/tmux.conf"

# GnuPG keyservers; ~/.gnupg must stay private or gpg warns
mkdir -p "$HOME/.gnupg" && chmod 700 "$HOME/.gnupg"
link_file "$DOTFILES_DIR/config/gnupg/dirmngr.conf" "$HOME/.gnupg/dirmngr.conf"

# zellij (terminal multiplexer)
mkdir -p "$HOME/.config/zellij"
link_file "$DOTFILES_DIR/config/zellij/config.kdl" "$HOME/.config/zellij/config.kdl"
link_file "$DOTFILES_DIR/config/zellij/plugins" "$HOME/.config/zellij/plugins"
link_file "$DOTFILES_DIR/config/zellij/scripts" "$HOME/.config/zellij/scripts"
link_file "$DOTFILES_DIR/config/zellij/layouts" "$HOME/.config/zellij/layouts"

# age: the shared recipients list (public keys). Each Mac's own identity,
# ~/.config/age/se-identity.txt, is made on that Mac and never linked.
mkdir -p "$HOME/.config/age" && chmod 700 "$HOME/.config/age"
link_file "$DOTFILES_DIR/config/age/recipients.txt" "$HOME/.config/age/recipients.txt"

# Secret scan before each commit (this repo is public)
if git -C "$DOTFILES_DIR" rev-parse --git-dir >/dev/null 2>&1; then
    git -C "$DOTFILES_DIR" config core.hooksPath .githooks
fi

# =============================================================================
# Oh My Zsh custom plugins
# =============================================================================
info "Installing Oh My Zsh custom plugins..."

if [[ -d "$HOME/.oh-my-zsh" ]]; then
    mkdir -p "$HOME/.oh-my-zsh/custom/plugins"
    link_file "$DOTFILES_DIR/oh-my-zsh-custom/plugins/custom-set-path" "$HOME/.oh-my-zsh/custom/plugins/custom-set-path"
else
    warn "Oh My Zsh not found. Install it first: https://ohmyz.sh"
fi

# =============================================================================
# mise configuration
# =============================================================================
info "Installing mise configuration..."

mkdir -p "$HOME/.config/mise"
if [[ -f "$OMARCHY_ZSH" ]]; then
    # Omarchy's ~/.local/bin wrappers (claude, codex, gh, ...) run
    # `mise use -g <tool>` on first use, which writes ~/.config/mise/config.toml.
    # Linked from here, that would rewrite this repo's config.toml. mise also
    # reads ~/.config/mise/conf.d/*.toml as global config, and `mise use -g`
    # never writes there, so the repo's tools load from conf.d instead.
    # ~/.tool-versions is skipped: config.toml is the source of truth.
    mkdir -p "$HOME/.config/mise/conf.d"
    link_file "$DOTFILES_DIR/mise/config.toml" "$HOME/.config/mise/conf.d/dotfiles.toml"
else
    link_file "$DOTFILES_DIR/mise/config.toml" "$HOME/.config/mise/config.toml"
fi
# config.toml is the only source of pins. A ~/.tool-versions linked here by
# an older run is a config file in $HOME, so for every directory under $HOME
# its (older) pins took precedence over the global config.toml.
if [[ -L "$HOME/.tool-versions" ]] && [[ "$(readlink "$HOME/.tool-versions")" == "$DOTFILES_DIR"/* ]]; then
    rm "$HOME/.tool-versions"
    success "Removed old ~/.tool-versions link (config.toml holds the pins)"
fi

# =============================================================================
# Misc configuration
# =============================================================================
info "Installing miscellaneous configuration..."

link_file "$DOTFILES_DIR/misc/screenrc" "$HOME/.screenrc"

# =============================================================================
# Claude Code configuration (CLAUDE.md only - settings handled by install-claude-code.sh)
# =============================================================================
info "Installing Claude Code configuration..."

mkdir -p "$HOME/.claude"
link_file "$DOTFILES_DIR/claude/CLAUDE.md" "$HOME/.claude/CLAUDE.md"

# =============================================================================
# Editor configuration (Cursor + VSCode)
# =============================================================================
info "Installing editor configuration..."

# Cursor and VSCode share the same settings. An editor only creates its User
# dir on first launch, so key off the installed app as well: right after
# bootstrap installs the casks, neither has been opened yet.
link_editor_settings() {
    local name="$1" app="$2" user_dir="$3"
    if [[ -d "$user_dir" ]] || [[ -d "$app" ]]; then
        link_file "$DOTFILES_DIR/editors/settings.json" "$user_dir/settings.json"
    else
        warn "$name not installed - skipping its settings"
    fi
}
link_editor_settings Cursor "/Applications/Cursor.app" "$HOME/Library/Application Support/Cursor/User"
link_editor_settings VSCode "/Applications/Visual Studio Code.app" "$HOME/Library/Application Support/Code/User"

# =============================================================================
# T3 Code: lock telemetry and T3 Connect off with its macOS policy file. The
# app comes from the Brewfile (cask t3-code); the shell variables in zshenv
# cover the environment. The policy file needs sudo, so this runs the script
# only from an interactive terminal and otherwise says what to run.
# =============================================================================
if [[ "$(uname -s)" == "Darwin" && -d "/Applications/T3 Code.app" ]]; then
    info "Checking T3 Code's telemetry policy..."
    t3_policy="/Library/Application Support/T3Code/policy.json"
    if [[ -f "$t3_policy" ]] && grep -q '"telemetry": false' "$t3_policy"; then
        success "T3 Code telemetry is locked off ($t3_policy)"
    elif [[ -t 0 ]]; then
        bash "$DOTFILES_DIR/scripts/install-t3code-policy.sh" \
            || warn "T3 Code policy not written; run: bash $DOTFILES_DIR/scripts/install-t3code-policy.sh"
    else
        warn "T3 Code telemetry is not locked; run: bash $DOTFILES_DIR/scripts/install-t3code-policy.sh"
    fi
fi

# =============================================================================
# Ghostty: config and the Tokyo Night theme (Rex: scripts/configure-rex.sh)
# =============================================================================
info "Installing Ghostty config..."
mkdir -p "$HOME/.config/ghostty/themes"
link_file "$DOTFILES_DIR/config/ghostty/config" "$HOME/.config/ghostty/config"
link_file "$DOTFILES_DIR/config/ghostty/themes/Omarchy Tokyo Night" \
    "$HOME/.config/ghostty/themes/Omarchy Tokyo Night"

# =============================================================================
# Update Check: daily upgrade and CVE notifications (apps/update-check)
# =============================================================================
if [[ "$(uname -s)" == "Darwin" ]]; then
    info "Installing Update Check..."
    "$DOTFILES_DIR/scripts/install-update-check.sh" \
        || warn "Update Check not installed; run: scripts/install-update-check.sh"
fi

# =============================================================================
# Offsite backup (restic): launcher + hourly launchd job. See docs/backup.md.
# =============================================================================
if [[ "$(uname -s)" == "Darwin" ]]; then
    info "Installing backup job..."
    launcher="$HOME/.local/libexec/dotfiles-backup"
    launcher_src="$DOTFILES_DIR/scripts/backup-launcher.c"
    mkdir -p "$(dirname "$launcher")" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"

    # Rebuild only when needed: a new binary loses its Full Disk Access grant
    if [[ ! -x "$launcher" || "$launcher_src" -nt "$launcher" ]] \
        || ! strings "$launcher" | grep -qxF "$DOTFILES_DIR/scripts/backup.sh"; then
        if cc -O2 -o "$launcher" \
            -DBACKUP_SCRIPT="\"$DOTFILES_DIR/scripts/backup.sh\"" "$launcher_src"; then
            warn "Built $launcher: grant it Full Disk Access (docs/backup.md)"
        else
            warn "Could not build backup launcher (Xcode CLI tools missing?)"
        fi
    fi

    # asimov: keep rebuildable dependency dirs out of Time Machine
    if command -v asimov &>/dev/null \
        && ! brew services list 2>/dev/null | grep -qE '^asimov +started'; then
        brew services start asimov >/dev/null && success "Started asimov (daily)"
    fi

    plist="$HOME/Library/LaunchAgents/com.dotfiles.backup.plist"
    sed "s#__HOME__#$HOME#g" "$DOTFILES_DIR/launchd/dotfiles-backup.plist" >"$plist.tmp"
    if ! cmp -s "$plist.tmp" "$plist"; then
        mv "$plist.tmp" "$plist"
        launchctl bootout "gui/$(id -u)/com.dotfiles.backup" 2>/dev/null || true
    else
        rm -f "$plist.tmp"
    fi

    # Load only once configured, so a fresh Mac doesn't log failures hourly
    if [[ -f "$HOME/.config/backup/backup.env" ]]; then
        launchctl bootstrap "gui/$(id -u)" "$plist" 2>/dev/null || true
        success "Backup job loaded (hourly)"
    else
        info "Backup job not loaded: create ~/.config/backup/backup.env (docs/backup.md)"
    fi
fi

# =============================================================================
# Post-install checks
# =============================================================================
echo ""
echo "=========================================="
echo "  Post-Install Checks"
echo "=========================================="
echo ""

# Check for required tools
check_tool() {
    if command -v "$1" &> /dev/null; then
        success "$1 is installed"
    else
        warn "$1 is not installed - $2"
    fi
}

check_tool "brew" "Install from https://brew.sh"
check_tool "starship" "Install with: brew install starship"
check_tool "mise" "Install with: brew install mise"

# Check if local config files should be created
if [[ ! -f "$HOME/.gitconfig.local" ]]; then
    echo ""
    warn "Create ~/.gitconfig.local with your user info:"
    echo "    [user]"
    echo "        name = Your Name"
    echo "        email = your@email.com"
fi

if [[ ! -f "$HOME/.zshrc.local" ]]; then
    echo ""
    info "Create ~/.zshrc.local for machine-specific aliases and settings"
fi

echo ""
echo "=========================================="
echo "  Installation Complete!"
echo "=========================================="
echo ""
info "Restart your terminal or run: source ~/.zshrc"
echo ""
