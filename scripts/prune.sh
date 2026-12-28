#!/usr/bin/env bash
#
# Uninstall tools the dotfiles no longer want, so nothing is installed
# twice (e.g. a brew copy shadowing the mise one) or left behind.
#
# Usage:
#   scripts/prune.sh           # dry run: show what would be removed
#   scripts/prune.sh --apply   # actually remove it
#
# Sources of truth:
#   Homebrew  Commented-out `brew`/`cask` lines in the Brewfile whose note
#             starts with Moved/Removed/Replaced/Superseded. Lines commented
#             out without such a note are left alone (maybe wanted later).
#   mise      `mise prune`: versions no tracked config requires.
#   uv        REMOVED_UV_TOOLS below.
#

set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BREWFILE="$DOTFILES_DIR/Brewfile"

REMOVED_UV_TOOLS=(pipenv)

APPLY=false
case "${1:-}" in
    --apply) APPLY=true ;;
    "") ;;
    *) echo "Usage: $0 [--apply]" >&2; exit 2 ;;
esac

run() {
    if $APPLY; then "$@"; else echo "  would run: $*"; fi
}

# Print names from Brewfile lines like:  # brew "foo"   # Moved: mise
retired() {
    local kind="$1"
    sed -nE "s/^[[:space:]]*#[[:space:]]*$kind \"([^\"]+)\".*#[[:space:]]*(Moved|Removed|Replaced|Superseded).*/\1/p" \
        "$BREWFILE"
}

$APPLY || echo "Dry run; pass --apply to remove."

# --- Homebrew ----------------------------------------------------------------
if command -v brew &>/dev/null; then
    echo "=== Homebrew ==="
    installed_formulae="$(brew list --formula -1)"
    installed_casks="$(brew list --cask -1)"

    for f in $(retired brew); do
        name="${f##*/}"  # tap/name -> name
        grep -qx "$name" <<<"$installed_formulae" || continue
        dependents="$(brew uses --installed "$name" | tr '\n' ' ')"
        if [[ -n "$dependents" ]]; then
            echo "  keep $name: needed by $dependents"
            continue
        fi
        run brew uninstall --formula "$name"
    done

    for c in $(retired cask); do
        grep -qx "$c" <<<"$installed_casks" || continue
        run brew uninstall --cask "$c"
    done

    # Libraries only the removed formulae needed
    if $APPLY; then brew autoremove; else brew autoremove --dry-run; fi
fi

# --- mise --------------------------------------------------------------------
if command -v mise &>/dev/null; then
    echo "=== mise ==="
    if $APPLY; then mise prune --yes; else mise prune --dry-run; fi
fi

# --- uv tools ----------------------------------------------------------------
if command -v uv &>/dev/null; then
    echo "=== uv tools ==="
    installed_uv="$(uv tool list 2>/dev/null | sed -nE 's/^([^ -][^ ]*) v.*/\1/p')"
    for t in "${REMOVED_UV_TOOLS[@]}"; do
        grep -qx "$t" <<<"$installed_uv" || continue
        run uv tool uninstall "$t"
    done
fi

$APPLY && hash -r
echo "Done."
