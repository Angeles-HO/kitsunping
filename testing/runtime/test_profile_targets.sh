#!/bin/sh
# The applied profile's buffers come back after something else rewrites them.
set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
MOD=$(mktemp -d)
trap 'rm -rf "$MOD"' EXIT INT TERM
mkdir -p "$MOD/cache"
. "$ROOT_DIR/addon/functions/profile_baseline.sh"

KP_TARGET_PATHS="$MOD/rmem"
printf '4096 87380 524288\n' > "$MOD/rmem"
save_profile_targets "$MOD"
printf '4096 87380 8388608\n' > "$MOD/rmem"
enforce_profile_targets "$MOD"
[ "$(cat "$MOD/rmem")" = '4096 87380 524288' ]

printf '%s\n' 'ok'
