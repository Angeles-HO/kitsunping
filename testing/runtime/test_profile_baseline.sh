#!/bin/sh
# Switching profiles restores what the new one does not set.
set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' EXIT INT TERM

. "$ROOT_DIR/addon/functions/profile_baseline.sh"

printf '%s\n' '1|/proc/sys/net/core/a|text' '# 2|/proc/sys/net/core/comment|x' '4 5 6|/proc/sys/net/ipv4/b|text' > "$TMP_ROOT/p.sh"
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

printf '%s\n' 'ok'
