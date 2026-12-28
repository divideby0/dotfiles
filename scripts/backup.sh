#!/usr/bin/env bash
#
# Network-aware offsite backup (restic via resticprofile). Run hourly by
# launchd (launchd/dotfiles-backup.plist); safe to run by hand.
#
# Usage: scripts/backup.sh [auto|home|away]   (default: auto)
#        scripts/backup.sh restic <args>      (restic with stored creds)
#
#   auto  home if the default gateway's MAC is in BACKUP_HOME_GATEWAY_MACS,
#         skip on a phone hotspot or a gateway in BACKUP_SKIP_GATEWAY_MACS,
#         otherwise away
#   home  full backup, then forget/prune at most once a day
#   away  files under 100 MB only, upload throttled (config/restic)
#
# Machine-local settings (not in this public repo) come from
# ~/.config/backup/backup.env; secrets from the login Keychain under
# service "dotfiles-backup". See docs/backup.md.
#

set -euo pipefail

# Two ways to run: the root-owned copy in /Library/dotfiles-backup (the
# scheduled job; scripts/install-backup.sh), or this file from the repo (by
# hand). The copy has a `repository` file beside it.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$SCRIPT_DIR/repository" ]]; then
    PROFILES="$SCRIPT_DIR/profiles.toml"
    # Only root-owned binaries: this process has Full Disk Access
    export PATH="$SCRIPT_DIR/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    # Pinned at install time, so changing the Keychain can't redirect backups
    RESTIC_REPOSITORY="$(<"$SCRIPT_DIR/repository")"
    export RESTIC_REPOSITORY
else
    PROFILES="$SCRIPT_DIR/../config/restic/profiles.toml"
    export PATH="${MISE_DATA_DIR:-$HOME/.local/share/mise}/shims:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
fi
SETTINGS="${BACKUP_SETTINGS:-$HOME/.config/backup/backup.env}"
STATE_DIR="$HOME/.local/state/dotfiles-backup"
INDEX_DIR="$HOME/.local/state/backup-index"
KEYCHAIN_SERVICE="dotfiles-backup"
HOTSPOT_GATEWAY="172.20.10.1"  # iPhone Personal Hotspot always uses this

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') [backup] $*"; }

# Credentials: environment wins, else the login Keychain
load_credentials() {
    local var value
    for var in RESTIC_REPOSITORY AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY; do
        [[ -n "${!var:-}" ]] && continue
        value="$(security find-generic-password -s "$KEYCHAIN_SERVICE" -a "$var" -w 2>/dev/null)" \
            || { log "Keychain item $KEYCHAIN_SERVICE/$var missing (docs/backup.md)"; exit 1; }
        export "$var=$value"
    done
    if [[ -z "${RESTIC_PASSWORD:-}${RESTIC_PASSWORD_FILE:-}${RESTIC_PASSWORD_COMMAND:-}" ]]; then
        export RESTIC_PASSWORD_COMMAND="security find-generic-password -s $KEYCHAIN_SERVICE -a RESTIC_PASSWORD -w"
    fi
}

# `backup.sh restic <args>`: run restic with the stored credentials
# (init, snapshots, find, restore, check, ...)
if [[ "${1:-}" == restic ]]; then
    shift
    load_credentials
    exec restic "$@"
fi

if [[ ! -f "$SETTINGS" ]]; then
    log "not configured: $SETTINGS missing (see docs/backup.md); skipping"
    exit 0
fi
# Read as data, never sourced: this file is user-writable
setting() {
    sed -n "s/^$1=\"\{0,1\}\([^\"]*\)\"\{0,1\}[[:space:]]*$/\1/p" "$SETTINGS" | head -n 1
}
BACKUP_HOME_GATEWAY_MACS="$(setting BACKUP_HOME_GATEWAY_MACS)"
BACKUP_SKIP_GATEWAY_MACS="$(setting BACKUP_SKIP_GATEWAY_MACS)"
BACKUP_HEALTHCHECK_URL="$(setting BACKUP_HEALTHCHECK_URL)"

# --- Where are we? -----------------------------------------------------------
gateway_ip() { route -n get default 2>/dev/null | awk '/gateway:/ {print $2}'; }

gateway_mac() {
    local ip="$1" mac
    # configd's record of the router. macOS hides ARP entries from the
    # scheduled job (Local Network privacy), so arp is only the fallback.
    mac="$(primary_ipv4 | awk '$1 == "ARPResolvedHardwareAddress" {print $3}')"
    [[ -n "$mac" ]] || mac="$(arp -n "$ip" 2>/dev/null | awk '{print $4}')"
    # both can drop leading zeros (0:11:...); normalise to 00:11:...
    echo "$mac" \
        | awk -F: 'NF == 6 { for (i = 1; i <= 6; i++) printf "%s%02s", (i > 1 ? ":" : ""), $i; print "" }' \
        | tr ' ' 0 | tr '[:upper:]' '[:lower:]'
}

primary_ipv4() {  # scutil's record of the primary network service
    local service
    service="$(echo "show State:/Network/Global/IPv4" | scutil | awk '/PrimaryService/ {print $3}')"
    [[ -n "$service" ]] || return 0
    echo "show State:/Network/Service/$service/IPv4" | scutil
}

in_list() {  # in_list <needle> <space-separated haystack>
    local item
    for item in $2; do
        [[ "$(tr '[:upper:]' '[:lower:]' <<<"$item")" == "$1" ]] && return 0
    done
    return 1
}

detect_mode() {
    local ip mac
    ip="$(gateway_ip)"
    if [[ -z "$ip" ]]; then echo offline; return; fi
    if [[ "$ip" == "$HOTSPOT_GATEWAY" ]]; then echo skip; return; fi
    mac="$(gateway_mac "$ip")"
    if [[ -n "$mac" ]] && in_list "$mac" "$BACKUP_SKIP_GATEWAY_MACS"; then echo skip; return; fi
    if [[ -n "$mac" ]] && in_list "$mac" "$BACKUP_HOME_GATEWAY_MACS"; then echo home; return; fi
    echo away
}

MODE="${1:-auto}"
case "$MODE" in
    auto) MODE="$(detect_mode)" ;;
    home|away) ;;
    *) echo "Usage: $0 [auto|home|away]" >&2; exit 2 ;;
esac

case "$MODE" in
    offline) log "no network; skipping"; exit 0 ;;
    skip) log "metered network (hotspot/skip list); skipping"; exit 0 ;;
esac

load_credentials

# --- Health check pings (optional; healthchecks.io or compatible) ------------
ping_hc() {
    [[ "$BACKUP_HEALTHCHECK_URL" == https://* ]] || return 0
    curl -fsS -m 10 --retry 3 -o /dev/null "$BACKUP_HEALTHCHECK_URL$1" || true
}
ping_hc /start
# shellcheck disable=SC2154  # rc is assigned inside the trap
trap 'rc=$?; ping_hc "/$rc"; log "finished ($MODE) rc=$rc"' EXIT

# --- Listings of folders excluded from the backup ----------------------------
mkdir -p "$INDEX_DIR" "$STATE_DIR"
# A symlink here would let another program aim our writes at protected files
if [[ -L "$INDEX_DIR" || -L "$STATE_DIR" ]]; then
    log "refusing: $INDEX_DIR or $STATE_DIR is a symlink"
    exit 1
fi
TAB=$'\t'
write_index() {  # write_index <dir> <name>
    [[ -d "$1" ]] || return 0
    local tmp
    tmp="$(mktemp "$INDEX_DIR/.$2.XXXXXX")"
    {
        printf 'size\tmodified\tpath\n'
        find "$1" -type f ! -name .DS_Store \
            -exec stat -f '%z%t%Sm%t%N' -t '%Y-%m-%d %H:%M' {} + 2>/dev/null \
            | sed "s#$TAB$1/#$TAB#" | sort -t "$TAB" -k3
    } >"$tmp" && mv -f "$tmp" "$INDEX_DIR/$2.tsv"
}
write_index "$HOME/Downloads" downloads

# --- Back up -----------------------------------------------------------------
log "starting ($MODE) -> ${RESTIC_REPOSITORY%%/*}/…"
resticprofile --config "$PROFILES" "$MODE.backup"

# Prune at home only (it downloads index data), at most once a day
if [[ "$MODE" == home ]]; then
    stamp="$STATE_DIR/last-forget"
    if [[ ! -f "$stamp" ]] || [[ -n "$(find "$stamp" -mmin +1440)" ]]; then
        log "forget/prune"
        resticprofile --config "$PROFILES" home.forget
        touch "$stamp"
    fi
fi
