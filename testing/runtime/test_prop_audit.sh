#!/bin/sh
# Only referenced properties stay active, and a failed scan changes nothing.
set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' EXIT INT TERM
mkdir -p "$TMP_ROOT/mod/cache" "$TMP_ROOT/rom/bin"
MOD="$TMP_ROOT/mod"

printf '%s\n' '# note=1' 'ro.used=1' 'ro.unused=2' 'kitsunping.x=3' > "$MOD/system.prop"
printf 'ro.build.fingerprint\000ro.used\000' > "$TMP_ROOT/rom/bin/tool"

getprop() { case "$1" in ro.build.fingerprint) echo build-1 ;; esac; }
. "$ROOT_DIR/addon/functions/prop_audit.sh"

KP_SCAN_ROOTS="$TMP_ROOT/rom"
kp_prop_is_read "$MOD" ro.unused
kp_prop_audit "$MOD"
grep -qx 'ro.used=1' "$MOD/system.prop"
grep -qx '#unread# ro.unused=2' "$MOD/system.prop"
grep -qx 'kitsunping.x=3' "$MOD/system.prop"
! kp_prop_is_read "$MOD" ro.unused

# A scan that misses the control name leaves everything as it was.
rm "$MOD/cache/props.read"
: > "$TMP_ROOT/rom/bin/tool"
before=$(cat "$MOD/system.prop")
! kp_prop_audit "$MOD"
[ "$(cat "$MOD/system.prop")" = "$before" ]
[ ! -f "$MOD/cache/props.read" ]

printf '%s\n' 'ok'
