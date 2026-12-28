#!/usr/bin/env bash
#
# Per-machine settings in .local/config.yaml (git-ignored).
#
#   local-config.sh init        create it if missing (from 1Password, this
#                               Mac's current settings, or by asking)
#   local-config.sh get KEY     print a value, e.g. git.email
#   local-config.sh apply       fill ~/.gitconfig.local, backup.env, name
#   local-config.sh save        store a copy in 1Password
#
# Uses awk rather than yq so it works before Homebrew is installed.
# apply only fills in what's unset: it never replaces your own edits.
set -uo pipefail

DOTFILES_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="${LOCAL_CONFIG:-$DOTFILES_DIR/.local/config.yaml}"
EXAMPLE="$DOTFILES_DIR/config/config.example.yaml"
BACKUP_ENV="$HOME/.config/backup/backup.env"
op_args=(--account "${REPOS_OP_ACCOUNT:-my.1password.com}" --vault "${REPOS_OP_VAULT:-Private}")

get() { # key or section.key, from $2 (default: the config)
    local file="${2:-$CONFIG}"
    [[ -f "$file" ]] || return 0
    awk -v want="$1" '
        /^[[:space:]]*(#|$)/ { next }
        {
            nested = /^[[:space:]]/
            line = $0; sub(/^[[:space:]]+/, "", line)
            i = index(line, ":"); if (!i) next
            key = substr(line, 1, i - 1); val = substr(line, i + 1)
            sub(/^[[:space:]]+/, "", val)
            if (val ~ /^"/) { sub(/^"/, "", val); sub(/".*$/, "", val) }
            else { sub(/(^|[[:space:]]+)#.*$/, "", val); sub(/[[:space:]]+$/, "", val) }
            if (!nested) { section = key; full = key } else full = section "." key
            if (full == want) { print val; exit }
        }' "$file"
}

current_name() { scutil --get LocalHostName 2>/dev/null || hostname -s; }
document() { echo "dotfiles config $1"; }
# With no account set up, op stops to ask whether to add one
op_ready() { [[ -n "$(op account list 2>/dev/null </dev/null)" ]]; }

# This Mac's existing value for a key, so a set-up Mac isn't asked again
existing() {
    local repo
    case "$1" in
        machine_name) current_name ;;
        homebrew_profile) echo "${HOMEBREW_PROFILE:-personal}" ;;
        git.name) git config --get user.name 2>/dev/null ;;
        git.email) git config --get user.email 2>/dev/null ;;
        backup.home_gateway_mac) sed -n 's/^BACKUP_HOME_GATEWAY_MACS="\(.*\)"/\1/p' "$BACKUP_ENV" 2>/dev/null ;;
        backup.healthcheck_url) sed -n 's/^BACKUP_HEALTHCHECK_URL="\(.*\)"/\1/p' "$BACKUP_ENV" 2>/dev/null ;;
        backup.b2_bucket | backup.b2_endpoint)
            repo="$(security find-generic-password -s dotfiles-backup -a RESTIC_REPOSITORY -w 2>/dev/null)"
            repo="${repo#s3:}"
            [[ "$repo" == */*/* ]] || return 0
            if [[ "$1" == *endpoint ]]; then echo "${repo%%/*}"; else repo="${repo#*/}" && echo "${repo%%/*}"; fi
            ;;
    esac
}

set_value() { # key value: rewrite that one line of the config
    local tmp
    tmp="$(mktemp)"
    VALUE="$2" awk -v want="$1" '
        /^[[:space:]]*(#|$)/ { print; next }
        {
            nested = /^[[:space:]]/
            line = $0; sub(/^[[:space:]]+/, "", line)
            key = substr(line, 1, index(line, ":") - 1)
            if (!nested) { section = key; full = key } else full = section "." key
            if (full == want) {
                v = ENVIRON["VALUE"]
                if (v == "" || v ~ /[#: ]/) v = "\"" v "\""
                print (nested ? "  " : "") key ": " v
            } else print
        }' "$CONFIG" >"$tmp" && command mv -f "$tmp" "$CONFIG"
}

ask_all() {
    local entry key prompt default answer
    for entry in "machine_name|Machine name" "homebrew_profile|Homebrew profile (personal/work/server)" \
        "git.name|Git name" "git.email|Git email" "backup.b2_bucket|B2 bucket (blank to skip)" \
        "backup.b2_endpoint|B2 endpoint" "backup.home_gateway_mac|Home router MAC (blank to detect later)" \
        "backup.healthcheck_url|Healthcheck URL (blank for none)" "nas_host|NAS hostname (blank for none)"; do
        key="${entry%%|*}" prompt="${entry#*|}"
        default="$(existing "$key")"
        [[ -n "$default" ]] || default="$(get "$key")"
        [[ "$key" == machine_name && "$default" == my-mac ]] && default="$(current_name)"
        if [[ -t 0 ]]; then
            read -r -p "$prompt [$default]: " answer || answer=""
        else
            answer=""
        fi
        set_value "$key" "${answer:-$default}"
    done
}

init() {
    [[ -s "$CONFIG" ]] && return 0
    mkdir -p "$(dirname "$CONFIG")"
    if op_ready && (umask 077 && op document get "$(document "$(current_name)")" "${op_args[@]}" >"$CONFIG.tmp" 2>/dev/null) \
        && [[ -s "$CONFIG.tmp" ]]; then
        command mv -f "$CONFIG.tmp" "$CONFIG"
        echo "✓ Config restored from 1Password"
        return 0
    fi
    rm -f "$CONFIG.tmp"
    if [[ ! -t 0 ]]; then
        echo "! No .local/config.yaml (run scripts/local-config.sh init)" >&2
        return 0
    fi
    (umask 077 && command cp -f "$EXAMPLE" "$CONFIG")
    echo "Settings for this Mac (Enter accepts the value in brackets):"
    ask_all
    echo "✓ Saved $CONFIG"
}

apply() {
    [[ -f "$CONFIG" ]] || return 0
    local key value mac hc name k

    for key in name email; do
        value="$(get "git.$key")"
        [[ -n "$value" ]] || continue
        git config --file "$HOME/.gitconfig.local" --get "user.$key" >/dev/null 2>&1 \
            || git config --file "$HOME/.gitconfig.local" "user.$key" "$value"
    done

    mac="$(get backup.home_gateway_mac)"
    hc="$(get backup.healthcheck_url)"
    if [[ "$mac$hc" =~ ^[A-Za-z0-9:/._\ -]+$ ]]; then
        mkdir -p "$(dirname "$BACKUP_ENV")"
        [[ -f "$BACKUP_ENV" ]] || (umask 077 && command cp -f "$DOTFILES_DIR/config/restic/backup.env.example" "$BACKUP_ENV" \
            && sed -i '' 's/^\(BACKUP_[A-Z_]*\)=.*/\1=""/' "$BACKUP_ENV")
        [[ -z "$mac" ]] || sed -i '' "s|^BACKUP_HOME_GATEWAY_MACS=\"\"|BACKUP_HOME_GATEWAY_MACS=\"$mac\"|" "$BACKUP_ENV"
        [[ -z "$hc" ]] || sed -i '' "s|^BACKUP_HEALTHCHECK_URL=\"\"|BACKUP_HEALTHCHECK_URL=\"$hc\"|" "$BACKUP_ENV"
    fi

    name="$(get machine_name)"
    if [[ "$(uname -s)" == Darwin && "$name" =~ ^[A-Za-z0-9-]+$ && "$name" != my-mac ]]; then
        for k in ComputerName LocalHostName HostName; do
            [[ "$(scutil --get "$k" 2>/dev/null)" == "$name" ]] || sudo scutil --set "$k" "$name"
        done
    fi
    echo "✓ Local settings applied"
}

save() {
    [[ -f "$CONFIG" ]] || { echo "No $CONFIG" >&2; return 1; }
    local doc
    doc="$(document "$(get machine_name)")"
    if op_ready \
        && { op document edit "$doc" "$CONFIG" "${op_args[@]}" >/dev/null 2>&1 \
            || op document create "$CONFIG" --title "$doc" "${op_args[@]}" >/dev/null 2>&1; }; then
        echo "✓ Stored in 1Password as \"$doc\""
    else
        echo "! Not stored in 1Password (sign in to op, then: $DOTFILES_DIR/scripts/local-config.sh save)" >&2
        return 1
    fi
}

case "${1:-}" in
    init) init ;;
    get) get "${2:?key}" ;;
    apply) apply ;;
    save) save ;;
    *) echo "usage: $0 init|get KEY|apply|save" >&2; exit 2 ;;
esac
