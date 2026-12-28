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
- **Ghostty** and **Rex** in Omarchy Tokyo Night, JetBrains Mono 14, left
  Option as Alt. Ghostty reads `config/ghostty/`; bootstrap configures Rex,
  asking you to turn on Settings > General > Remote Control (or run
  `./scripts/configure-rex.sh` later)
- Completions for mise-managed tools, generated weekly in the background
  into `~/.cache/zsh/completions` (Homebrew tools ship their own)
- Trimmed plugin set for performance

### Development Tools

Languages managed by mise:

- Node.js, Python, Ruby, Go, Rust, Java, Deno, Bun

Kubernetes tools:

- kubectl, helm, k9s, kops, kind, tilt, skaffold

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
│   ├── ghostty/              # Config and Tokyo Night theme (also used by Rex)
│   ├── age/recipients.txt    # Public keys for age/sops encryption
│   ├── sops/sops.yaml.example  # .sops.yaml template for personal repos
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

### Backups

Time Machine to the Synology plus hourly restic to Backblaze B2, with
smaller backups away from home. Setup steps: [docs/backup.md](docs/backup.md).

### Encryption (age + sops)

Each Mac gets its own age key in the Secure Enclave (Touch ID). The
key can't leave that Mac, so secrets are encrypted to every Mac's key
plus a backup key kept in 1Password. The public keys live in
`config/age/recipients.txt`, linked as `~/.config/age/recipients.txt`.

- `age-encrypt file > file.age` encrypts to every key in the list;
  `age-decrypt file.age` decrypts with this Mac's key.
- sops reads this Mac's key through `SOPS_AGE_KEY_FILE`, set in zshrc.
  For a personal repo, copy `config/sops/sops.yaml.example` to the
  repo's `.sops.yaml`.

To add a Mac:

1. On the new Mac, after bootstrap:
   `age-plugin-se keygen --pq -o ~/.config/age/se-identity.txt`
2. Add its post-quantum public key (the `age1tagpq1...` line printed
   by `age-plugin-se recipients --pq -i ~/.config/age/se-identity.txt`)
   to `config/age/recipients.txt` and to each repo's `.sops.yaml`,
   then commit and push.
3. On a Mac that can already decrypt, re-encrypt for the new key:
   `sops updatekeys <file>` for each sops file; for plain age files,
   `age-decrypt f.age | age-encrypt > f.age.new && mv f.age.new f.age`.

Remove a lost Mac the same way: delete its key, then re-encrypt.

## Philosophy

- **mise over brew** for dev tools: Version management per-project
- **Symlinks over copy**: Edit dotfiles, changes apply immediately
- **Secrets in `.local` files**: Never tracked in git
- **Fast startup**: Cached completions, minimal plugins

## After bootstrap

[docs/post-bootstrap.md](docs/post-bootstrap.md) is the checklist of manual
steps: sign-ins, license keys, permissions and vendor downloads.

## Per-machine settings

`.local/config.yaml` (git-ignored; see `config/config.example.yaml`) holds
this Mac's name, Homebrew profile, git identity and backup settings.
Bootstrap asks for them once and keeps a copy in 1Password. After editing:
`./scripts/local-config.sh apply && ./scripts/local-config.sh save`.
`apply` only fills in unset values, so to change one that's already applied,
edit the generated file.

## Updates and CVEs

`Update Check.app` (`apps/update-check`) runs daily. It notifies you about new
high or critical CVEs straight away and about available upgrades weekly; click
a notification for the report. It never upgrades anything. CVE scanning covers
Homebrew formulae only.

## Repos

`./scripts/clone-repos.sh` clones your GitHub repos into
`~/src/{org}/{repo}`, skipping ones already there. The list isn't in this
public repo: it's `~/.config/dotfiles/repos.txt`, with a copy in 1Password
("dotfiles repos"). After cloning something new, run
`./scripts/clone-repos.sh --save` to update both.

A `gitleaks` pre-commit hook (set up by `install.sh`) and a GitHub Action
keep secrets out of this repo.

## Updating

```bash
cd ~/src/divideby0/dotfiles
git pull
./install.sh          # Re-run symlinks if structure changed
mise install          # Install any newly added tools
mup                   # Upgrade tools within their pinned ranges
brew bundle           # Install any new Homebrew packages
scripts/prune.sh      # Dry run: list tools the repo has dropped or moved
scripts/prune.sh --apply
```

To retire a Homebrew package, comment it out with a note starting
`Moved:`, `Removed:`, `Replaced:` or `Superseded`; `prune.sh` uninstalls
those (plus `mise prune` and the uv tools listed in the script). Lines
commented out without such a note are left installed.
