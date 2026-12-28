#!/usr/bin/env bash
#
# Apply the terminal settings to Rex. Rex keeps appearance settings in the
# app, not in a config file, so they're set through its actions, which need
# Settings → General → Remote Control. Matches config/ghostty/config.
#
#   configure-rex.sh          apply now (safe to re-run)
#   configure-rex.sh --once   for bootstrap: skip if already applied, wait
#                             for Remote Control, never fail
set -uo pipefail

theme="$(cd "$(dirname "$0")/.." && pwd)/config/ghostty/themes/Omarchy Tokyo Night"
marker="$HOME/.local/state/dotfiles/rex-configured"
once=0
[[ "${1:-}" == "--once" ]] && once=1

# Give up: a warning under --once, an error otherwise
skip() {
    echo "! Rex not configured: $1" >&2
    echo "  In Rex, turn on Settings → General → Remote Control, then run:" >&2
    echo "  $(cd "$(dirname "$0")" && pwd)/configure-rex.sh" >&2
    exit $((1 - once))
}

if [[ "$once" == 1 && -e "$marker" ]]; then
    echo "✓ Rex already configured"
    exit 0
fi
command -v rex >/dev/null || { echo "Rex not installed - skipping"; exit $((1 - once)); }
open -ga Rex 2>/dev/null

error=""
# The theme import doubles as the test for whether Rex accepts actions
try() {
    local client
    client="$(rex client list 2>/dev/null | awk '/ app / {print $NF; exit}')"
    [[ -n "$client" ]] || { error="Rex isn't open"; return 1; }
    error="$(rex -C "$client" "do" client.theme.import "path=$theme" 2>&1 >/dev/null)" || return 1
    set_ "$client" client.setting.terminal.typography.font "value=JetBrainsMono Nerd Font" &&
        set_ "$client" client.setting.terminal.typography.size value=14 &&
        set_ "$client" client.setting.terminal.keyboard.option value=left_sends_alt &&
        set_ "$client" client.setting.terminal.cursor.blink value=off
}
set_() { # client action key=value
    error="$(rex -C "$1" "do" "${@:2}" 2>&1 >/dev/null)"
}

sleep 2 # give a freshly opened Rex time to register
until try; do
    [[ "$once" == 1 && -t 0 ]] || skip "$error"
    echo "! $error"
    read -r -p "In Rex, turn on Settings → General → Remote Control. Enter to retry, s to skip: " answer || answer=s
    [[ "$answer" == [Ss]* ]] && skip "skipped"
done

mkdir -p "$(dirname "$marker")" && touch "$marker"
echo "✓ Rex configured"
