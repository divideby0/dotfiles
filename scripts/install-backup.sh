#!/usr/bin/env bash
#
# Install the backup job as root-owned copies in /Library/dotfiles-backup.
# The launcher has Full Disk Access, so nothing it runs may be writable by
# your own user. Re-run after changing the backup script, its restic config,
# restic itself, or the B2 bucket. Asks for sudo.
#
#   install-backup.sh          install or update
#   install-backup.sh --check  exit 0 if the installed copies are current
set -euo pipefail

[[ "$(id -u)" != 0 ]] || { echo "Run as yourself, not with sudo" >&2; exit 1; }
DOTFILES_DIR="$(cd "$(dirname "$0")/.." && pwd)"
dest=/Library/dotfiles-backup
launcher="$dest/dotfiles-backup"
plist="$HOME/Library/LaunchAgents/com.dotfiles.backup.plist"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin"

command cp -f "$DOTFILES_DIR/scripts/backup.sh" "$work/backup.sh"
command cp -f "$DOTFILES_DIR/config/restic/excludes.txt" "$work/excludes.txt"
# Name the root-owned restic outright, so resticprofile never searches for one
awk -v bin="$dest/bin/restic" '{ print } $0 == "[global]" { print "  restic-binary = \"" bin "\"" }' \
    "$DOTFILES_DIR/config/restic/profiles.toml" >"$work/profiles.toml"
cc -O2 -o "$work/dotfiles-backup" "$DOTFILES_DIR/scripts/backup-launcher.c"
codesign --force --options runtime --sign - "$work/dotfiles-backup" 2>/dev/null
for tool in restic resticprofile; do
    src="$(mise which "$tool" 2>/dev/null)" || { echo "$tool not found (mise install)" >&2; exit 1; }
    command cp -f "$src" "$work/bin/$tool"
done

repo="$(security find-generic-password -s dotfiles-backup -a RESTIC_REPOSITORY -w 2>/dev/null || true)"
[[ -n "$repo" ]] || repo="$(cat "$dest/repository" 2>/dev/null || true)"

files=(backup.sh excludes.txt profiles.toml dotfiles-backup bin/restic bin/resticprofile)
current() {
    local f
    for f in "${files[@]}"; do cmp -s "$work/$f" "$dest/$f" || return 1; done
    [[ -n "$repo" && "$repo" == "$(cat "$dest/repository" 2>/dev/null)" ]]
}

if [[ "${1:-}" == --check ]]; then
    current
    exit
fi

if [[ -z "$repo" ]]; then
    echo "Backups not set up yet (no RESTIC_REPOSITORY in the Keychain: docs/backup.md)."
    echo "Then run: $DOTFILES_DIR/scripts/install-backup.sh"
    exit 0
fi

if ! current; then
    echo "Installing to $dest (sudo)"
    echo "Backups will go to: $repo"
    printf '%s\n' "$repo" >"$work/repository"
    sudo install -d -o root -g wheel -m 755 "$dest" "$dest/bin"
    for f in "${files[@]}" repository; do
        mode=644
        case "$f" in backup.sh | dotfiles-backup | bin/*) mode=755 ;; esac
        # Leave identical files alone: replacing the launcher can drop its grant
        cmp -s "$work/$f" "$dest/$f" || sudo install -o root -g wheel -m "$mode" "$work/$f" "$dest/$f"
    done
fi

if [[ -f "$HOME/.config/backup/backup.env" ]]; then
    mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
    sed "s#__HOME__#$HOME#g" "$DOTFILES_DIR/launchd/dotfiles-backup.plist" >"$work/plist"
    if ! cmp -s "$work/plist" "$plist"; then
        command cp -f "$work/plist" "$plist"
        launchctl bootout "gui/$(id -u)/com.dotfiles.backup" 2>/dev/null || true
    fi
    launchctl print "gui/$(id -u)/com.dotfiles.backup" >/dev/null 2>&1 \
        || launchctl bootstrap "gui/$(id -u)" "$plist"
    echo "✓ Hourly backup job loaded"
fi

old="$HOME/.local/libexec/dotfiles-backup"
if [[ -e "$old" ]]; then
    rm -f "$old"
    echo "Removed the old launcher: $old"
fi
echo "In System Settings → Privacy & Security → Full Disk Access, remove any"
echo "old dotfiles-backup entry, then add $launcher (⌘⇧G in the file dialog)."
