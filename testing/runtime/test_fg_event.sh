#!/bin/sh
# A recent watcher event wins over the sidecar's periodic reading.
set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
MODDIR=$(mktemp -d)
trap 'rm -rf "$MODDIR"' EXIT INT TERM
mkdir -p "$MODDIR/cache"

getprop() { :; }
. "$ROOT_DIR/network/app/target_engine.sh"
get_native_foreground_package() { printf 'old.launcher'; }

printf '%s %s\n' "$(date +%s)" new.app > "$MODDIR/cache/target.fg.event"
[ "$(network__app__detect_foreground_package)" = new.app ]

printf '%s %s\n' "$(($(date +%s) - 60))" new.app > "$MODDIR/cache/target.fg.event"
[ "$(network__app__detect_foreground_package)" = old.launcher ]

printf '%s\n' 'ok'
