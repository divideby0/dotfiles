#!/usr/bin/env bash
#
# Build "Update Check.app" (apps/update-check) and schedule it daily.
# Safe to re-run: it rebuilds only when the sources changed.
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "$0")/.." && pwd)"
src="$DOTFILES_DIR/apps/update-check"
app="$HOME/Applications/Update Check.app"
bin="$app/Contents/MacOS/update-check"
plist="$HOME/Library/LaunchAgents/com.dotfiles.updates.plist"

if [[ ! -x "$bin" || "$src/main.swift" -nt "$bin" || "$src/Info.plist" -nt "$bin" ]]; then
    mkdir -p "$app/Contents/MacOS"
    command cp -f "$src/Info.plist" "$app/Contents/Info.plist"
    swiftc -O -o "$bin" "$src/main.swift"
    codesign --force --sign - "$app" 2>/dev/null
    echo "Built $app"
fi

mkdir -p "$HOME/Library/LaunchAgents"
sed "s#__HOME__#$HOME#g" "$DOTFILES_DIR/launchd/dotfiles-updates.plist" >"$plist.tmp"
if cmp -s "$plist.tmp" "$plist"; then
    rm -f "$plist.tmp"
else
    mv -f "$plist.tmp" "$plist"
    launchctl bootout "gui/$(id -u)/com.dotfiles.updates" 2>/dev/null || true
    launchctl bootstrap "gui/$(id -u)" "$plist"
fi
echo "Update Check runs daily at 10:00"
