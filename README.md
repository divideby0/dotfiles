# dotfiles

Personal dotfiles for macOS (Apple Silicon).

## Fresh Mac Setup

```bash
# 1. Install Xcode CLI tools (prompted automatically)
xcode-select --install

# 2. Clone this repo
git clone https://github.com/divideby0/dotfiles.git ~/src/divideby0/dotfiles

# 3. Run bootstrap
cd ~/src/divideby0/dotfiles
./bootstrap.sh
```

Any clone location works, but symlinks point into the clone, so pick it
before bootstrapping. `HOMEBREW_PROFILE=work|server ./bootstrap.sh` trims the
casks (see the top of `Brewfile`).

The bootstrap script will (after Xcode CLI tools and Rosetta):
1. Install Homebrew and the packages from Brewfile (apt/yum/pacman on Linux)
2. Install Oh My Zsh
3. Create symlinks for all dotfiles (`install.sh`)
4. Install mise and the tools pinned in `mise/config.toml`
5. Install Python tools via uv (ansible, etc.)
6. Install gcloud components (macOS, if gcloud-cli is installed)
7. Install Claude Code and merge its settings
8. Enable Touch ID for sudo (macOS, where there is a sensor)

## What's Included

### Package Management

- **Homebrew**: macOS packages and casks (see `Brewfile`)
- **mise**: Language runtimes and dev tools (see `mise/config.toml`)
- **uv**: Python CLI tools like ansible

### Shell

- **zsh** with Oh My Zsh
- **Omarchy's look** layered on top (`shell/omarchy.zsh`): Starship prompt,
  completion menu, syntax highlighting, zoxide, fzf widgets, bat man pages
- **iTerm2** "Omarchy Tokyo Night" profile (set it as default in
  Settings > Profiles)
- Completions for mise-managed tools, generated weekly in the background
  into `~/.cache/zsh/completions` (Homebrew tools ship their own)
- Trimmed plugin set for performance

### Development Tools

Languages managed by mise:
- Node.js, Python, Ruby, Go, Rust, Java, Deno, Bun

Kubernetes tools:
- kubectl, helm, k9s, kops, kubie, kind, tilt, skaffold

Infrastructure:
- Terraform, Terragrunt, Pulumi, Ansible

### Editors

- Cursor and VSCode share the same settings
- Claude Code global configuration

## Structure

```
dotfiles/
├── bootstrap.sh              # Fresh Mac setup (run this first)
├── install.sh                # Symlink installer (idempotent)
├── Brewfile                  # Homebrew packages and casks
├── scripts/
│   ├── install-homebrew.sh   # Homebrew + brew bundle
│   ├── install-{apt,yum,pacman}.sh  # Linux system packages
│   ├── install-mise.sh       # mise + tool installations
│   ├── install-oh-my-zsh.sh  # Oh My Zsh
│   ├── install-uv-tools.sh   # Python tools (ansible, etc.)
│   ├── install-gcloud-components.sh
│   ├── install-claude-code.sh
│   └── setup-touchid-sudo.sh
├── shell/
│   ├── zshrc                 # Main shell config
│   ├── omarchy.zsh           # Omarchy look, on top of Oh My Zsh
│   ├── zshenv                # Environment variables
│   └── zprofile              # Login shell (Homebrew)
├── git/
│   ├── gitconfig             # Git configuration
│   └── gitignore_global      # Global gitignore
├── editors/
│   └── settings.json         # Shared Cursor/VSCode settings
├── config/
│   ├── starship.toml         # Prompt (Omarchy's)
│   ├── iterm2/               # Tokyo Night dynamic profile
│   ├── gh/, zellij/, ccstatusline/
├── claude/
│   ├── CLAUDE.md             # Claude Code global config
│   └── settings.json         # Merged into ~/.claude/settings.json
├── mise/
│   └── config.toml           # mise settings + global tool versions
├── oh-my-zsh-custom/
│   └── plugins/
│       └── custom-set-path/  # Custom PATH plugin
└── misc/
    └── screenrc
```

## Post-Install Setup

### Git user info

Create `~/.gitconfig.local`:

```ini
[user]
    name = Your Name
    email = your@email.com
```

### Machine-specific settings

Create `~/.zshrc.local` for local aliases, secrets, or overrides.

## Philosophy

- **mise over brew** for dev tools: Version management per-project
- **Symlinks over copy**: Edit dotfiles, changes apply immediately
- **Secrets in `.local` files**: Never tracked in git
- **Fast startup**: Cached completions, minimal plugins

## Updating

```bash
cd ~/src/divideby0/dotfiles
git pull
./install.sh          # Re-run symlinks if structure changed
mise install          # Install any new tool versions
brew bundle           # Install any new Homebrew packages
```
