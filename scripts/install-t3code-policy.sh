#!/usr/bin/env bash
# Locks T3 Code's telemetry and T3 Connect off on this Mac with T3 Code's own
# managed policy file. A policy outranks the app's settings and the shell
# environment, and Settings shows the lock. Needs sudo: the file must be
# admin-writable only.
#
#   bash scripts/install-t3code-policy.sh
#
# Only one policy source per Mac: a configuration profile for
# com.t3tools.t3code AND this file together stop T3 Code from starting.
# See https://github.com/pingdotgg/t3code/blob/main/docs/user/managed-policy.md
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "macOS only (Linux hosts use /etc/t3code/policy.json, set by their own provisioning)." >&2
    exit 1
fi

policy_dir="/Library/Application Support/T3Code"
policy="$policy_dir/policy.json"
want='{
  "schemaVersion": 1,
  "limits": {
    "connect": false,
    "telemetry": false
  }
}'

if [[ -f "$policy" ]] && [[ "$(cat "$policy")" == "$want" ]]; then
    echo "T3 Code policy already in place: $policy"
    exit 0
fi

sudo mkdir -p "$policy_dir"
printf '%s\n' "$want" | sudo tee "$policy" >/dev/null
sudo chown root:wheel "$policy"
sudo chmod 644 "$policy"
echo "Wrote $policy (telemetry off, T3 Connect off). Quit and reopen T3 Code."
