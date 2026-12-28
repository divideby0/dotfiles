#!/usr/bin/env bash
#
# Apply the terminal settings to Rex. Rex keeps appearance settings in the
# app, not in a config file, so they're set through its actions. Rex must be
# open, with Settings → General → Remote Control on. Safe to re-run. Matches config/ghostty/config.
set -uo pipefail

theme="$(cd "$(dirname "$0")/.." && pwd)/config/ghostty/themes/Omarchy Tokyo Night"

command -v rex >/dev/null || { echo "rex not found (brew install --cask rex-app)" >&2; exit 1; }
client="$(rex client list 2>/dev/null | awk '/ app / {print $NF; exit}')"
[[ -n "$client" ]] || { echo "Open Rex, then re-run $0" >&2; exit 1; }

failed=0
set_() { # action key=value
    rex -C "$client" "do" "$@" >/dev/null || { echo "✗ $*" >&2; failed=1; return 1; }
}

if ! set_ client.theme.import "path=$theme"; then
    echo "Turn on Settings → General → Remote Control in Rex, then re-run $0" >&2
    exit 1
fi
set_ client.setting.terminal.typography.font "value=JetBrainsMono Nerd Font"
set_ client.setting.terminal.typography.size value=14
set_ client.setting.terminal.keyboard.option value=left_sends_alt
set_ client.setting.terminal.cursor.blink value=off

[[ "$failed" == 0 ]] && echo "✓ Rex configured"
exit "$failed"
