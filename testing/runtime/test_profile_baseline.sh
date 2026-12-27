#!/bin/sh
# Switching profiles restores what the new one does not set.
set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' EXIT INT TERM

. "$ROOT_DIR/addon/functions/profile_baseline.sh"

printf '%s\n' '0|/proc/sys/vm/dirty_ratio|never restored' '1|/proc/sys/net/core/a|text' '# 2|/proc/sys/net/core/comment|x' '4 5 6|/proc/sys/net/ipv4/b|text' > "$TMP_ROOT/p.sh"
[ "$(profile_sysctl_paths "$TMP_ROOT/p.sh")" = '/proc/sys/net/core/a
/proc/sys/net/ipv4/b' ]

# Restore works on any path, so plain files stand in for /proc/sys.
mkdir -p "$TMP_ROOT/cache"
printf '10\n' > "$TMP_ROOT/kept"
printf '99\n' > "$TMP_ROOT/restored"
printf '#boot\n10|%s\n20|%s\n' "$TMP_ROOT/kept" "$TMP_ROOT/restored" > "$TMP_ROOT/cache/sysctl.baseline"
printf '30\n' > "$TMP_ROOT/kept"
profile_sysctl_paths() { printf '%s\n' "$TMP_ROOT/kept"; }
restore_profile_baseline "$TMP_ROOT" unused
[ "$(cat "$TMP_ROOT/kept")" = 30 ]
[ "$(cat "$TMP_ROOT/restored")" = 20 ]

# The baseline is saved even when the last path cannot be read.
printf '7\n' > "$TMP_ROOT/readable"
profile_sysctl_paths() { printf '%s\n' "$TMP_ROOT/readable" "$TMP_ROOT/zz-missing"; }
rm -f "$TMP_ROOT/cache/sysctl.baseline"
save_profile_baseline "$TMP_ROOT"
grep -qx "7|$TMP_ROOT/readable" "$TMP_ROOT/cache/sysctl.baseline"

printf '%s\n' 'ok'

# A value already in place is not written again.
eval "$(sed -n '/^kp_same_value() {$/,/^}$/p;/^custom_write() {$/,/^}$/p' "$ROOT_DIR/addon/functions/utils/Kitsutils.sh")"
printf '4\t5\t6\n' > "$TMP_ROOT/same"
chmod 0444 "$TMP_ROOT/same"
SERVICES_LOGS="$TMP_ROOT/log"
custom_write '4 5 6' "$TMP_ROOT/same" text
[ ! -e "$TMP_ROOT/log" ]
! kp_same_value '4 5 6' '4 5 7'
# Profiles are about the network: none may touch memory settings.
! grep -qE '^[^#|]+\|[[:space:]]*/proc/sys/vm/' "$ROOT_DIR"/net_profiles/*_profile.sh

printf '%s\n' 'ok'
