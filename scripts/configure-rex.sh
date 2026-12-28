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
client=""
# The theme import doubles as the test for whether Rex accepts actions
connect() {
    client="$(rex client list 2>/dev/null | awk '/ app / {print $NF; exit}')"
    [[ -n "$client" ]] || { error="Rex isn't open"; return 1; }
    error="$(rex -C "$client" "do" client.theme.import "path=$theme" 2>&1 >/dev/null)"
}

sleep 2 # give a freshly opened Rex time to register
until connect; do
    [[ "$once" == 1 && -t 0 ]] || skip "$error"
    echo "! $error"
    read -r -p "In Rex, turn on Settings → General → Remote Control. Enter to retry, s to skip: " answer || answer=s
    [[ "$answer" == [Ss]* ]] && skip "skipped"
done

# One rejected setting mustn't stop the others, and isn't a Remote Control problem
failed=0
set_() { # action key=value
    error="$(rex -C "$client" "do" "$@" 2>&1 >/dev/null)" || { echo "! $error" >&2; failed=1; }
}
set_ client.setting.terminal.typography.font "value=JetBrainsMono Nerd Font"
set_ client.setting.terminal.typography.size value=14
set_ client.setting.terminal.keyboard.option value=left_sends_alt
set_ client.setting.terminal.cursor.blink value=off
if [[ "$failed" == 1 ]]; then
    echo "! Some Rex settings weren't applied. A font installed while Rex was open" >&2
    echo "  needs Rex quit and reopened; then run: $(cd "$(dirname "$0")" && pwd)/configure-rex.sh" >&2
    exit $((1 - once))
fi

mkdir -p "$(dirname "$marker")" && touch "$marker"
echo "✓ Rex configured"
