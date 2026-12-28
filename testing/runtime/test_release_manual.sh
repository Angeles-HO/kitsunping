#!/bin/sh
# "Automatic" drops the manual mode and follows the network's suggestion.
set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
mkdir -p "$T/cache"
MODDIR="$T"
EV_REQUEST_PROFILE=request_profile
log_info() { :; }
emit_event() { :; }
eval "$(sed -n '/^network__app__release_manual() {/,/^}/p' "$ROOT_DIR/network/app/target_engine.sh")"

printf 'gaming' > "$T/cache/policy.request"
printf 'manual' > "$T/cache/policy.request.priority"
printf 'speed' > "$T/cache/policy.auto_request"
network__app__release_manual
[ ! -f "$T/cache/policy.request.priority" ]
[ "$(cat "$T/cache/policy.request")" = speed ]

printf '%s\n' 'ok'
