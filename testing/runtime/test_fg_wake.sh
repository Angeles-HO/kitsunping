#!/bin/sh
# The daemon loop runs its next cycle as soon as the watcher signals.
set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' EXIT INT TERM

cat > "$TMP_ROOT/loop.sh" <<EOS
. "$ROOT_DIR/core/runtime.sh"
getprop() { echo 0; }
core_daemon_iteration() { echo cycle >> "$TMP_ROOT/cycles"; }
FG_WAKE=0
trap 'FG_WAKE=1' USR2
MODDIR="$TMP_ROOT"
INTERVAL=30
core_daemon_main_loop
EOS

sh "$TMP_ROOT/loop.sh" &
loop_pid=$!
sleep 1
kill -USR2 "$loop_pid"
sleep 1
kill "$loop_pid"
[ "$(wc -l < "$TMP_ROOT/cycles")" -eq 2 ]

printf '%s\n' 'ok'
