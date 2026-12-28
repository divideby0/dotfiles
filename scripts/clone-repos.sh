#!/usr/bin/env bash
#
# Clone your GitHub repos into ~/src/{org}/{repo}. Optional: nothing happens
# without a list.
#
# This repo is public, so the list isn't in it (it can name clients). It
# lives in ~/.config/dotfiles/repos.txt, with a copy in 1Password.
#
#   clone-repos.sh          clone whatever's listed and missing
#   clone-repos.sh --save   rebuild the list from ~/src and store it
#
# List format: one org/repo per line; # comments are ignored.
set -euo pipefail

SRC="${SRC_DIR:-$HOME/src}"
LIST="${REPOS_LIST:-$HOME/.config/dotfiles/repos.txt}"
OP_DOC="dotfiles repos"
OP_ACCOUNT="${REPOS_OP_ACCOUNT:-my.1password.com}"
OP_VAULT="${REPOS_OP_VAULT:-Private}"
op_args=(--account "$OP_ACCOUNT" --vault "$OP_VAULT")

# With no account set up, op stops to ask whether to add one
op_ready() { [[ -n "$(op account list 2>/dev/null </dev/null)" ]]; }

# git@github.com:org/repo.git, https://github.com/org/repo -> org/repo
slug() {
    local s="${1%/}"
    s="${s%.git}"
    case "$s" in
        git@github.com:*) echo "${s#git@github.com:}" ;;
        ssh://git@github.com/*) echo "${s#ssh://git@github.com/}" ;;
        https://*github.com/*) echo "${s#*github.com/}" ;;
        *) return 1 ;;
    esac
}

valid() { [[ "$1" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ && "$1" != *..* ]]; }

save() {
    local dir url name tmp
    mkdir -p "$(dirname "$LIST")"
    tmp="$(mktemp)"
    for dir in "$SRC"/*/*/; do
        [[ -e "$dir.git" ]] || continue
        url="$(git -C "$dir" remote get-url origin 2>/dev/null)" || continue
        if ! name="$(slug "$url")" || ! valid "$name"; then
            echo "skipped (not a GitHub remote): ${dir#"$SRC"/}" >&2
            continue
        fi
        [[ "${dir%/}" == "$SRC/$name" ]] \
            || echo "note: ${dir#"$SRC"/} will clone as $name" >&2
        echo "$name" >>"$tmp"
    done
    sort -uf "$tmp" -o "$LIST"
    rm -f "$tmp"
    chmod 600 "$LIST"
    echo "Saved $(wc -l <"$LIST" | tr -d ' ') repos to $LIST"
    if op_ready \
        && { op document edit "$OP_DOC" "$LIST" "${op_args[@]}" >/dev/null 2>&1 \
            || op document create "$LIST" --title "$OP_DOC" "${op_args[@]}" >/dev/null; }; then
        echo "Stored in 1Password as \"$OP_DOC\""
    else
        echo "Not stored in 1Password (is op signed in?)" >&2
    fi
}

fetch() {
    op_ready || return 1
    mkdir -p "$(dirname "$LIST")"
    (umask 077 && op document get "$OP_DOC" "${op_args[@]}" >"$LIST.tmp" 2>/dev/null) \
        && mv "$LIST.tmp" "$LIST" && return 0
    rm -f "$LIST.tmp"
    return 1
}

clone_all() {
    local name dest failed=0
    if [[ ! -f "$LIST" ]] && ! fetch; then
        echo "No repo list ($LIST, or \"$OP_DOC\" in 1Password): nothing to clone"
        return 0
    fi
    while IFS= read -r name <&3 || [[ -n "$name" ]]; do
        name="${name%%#*}"
        name="${name//[[:space:]]/}"
        [[ -n "$name" ]] || continue
        if ! valid "$name"; then
            echo "✗ ignored bad entry: $name" >&2
            failed=1
            continue
        fi
        dest="$SRC/$name"
        if [[ -e "$dest" ]]; then
            echo "• $name already there"
            continue
        fi
        mkdir -p "$(dirname "$dest")"
        if command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then
            gh repo clone "$name" "$dest" || failed=1
        else
            git clone "https://github.com/$name.git" "$dest" || failed=1
        fi
    done 3<"$LIST"
    return "$failed"
}

case "${1:-}" in
    "") clone_all ;;
    --save) save ;;
    *) echo "usage: $0 [--save]" >&2; exit 2 ;;
esac
