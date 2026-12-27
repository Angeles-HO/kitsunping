#!/bin/sh
# Calibrated values survive reboots, and the installer key prompt is bounded.
set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' EXIT INT TERM

MODDIR="$TMP_ROOT"
printf '%s\n' 'ro.ril.gprsclass=34' 'ro.ril.lte.category=7' 'ro.ril.ltea.category=6' > "$MODDIR/system.prop"
printf '%s\n' 'BEST_ro_ril_lte_category=15' 'BEST_ro_ril_nr5g_category=4' 'BEST_ro_ril_ltea_category=' > "$MODDIR/results.env"

eval "$(sed -n '/^persist_calibration_props() {$/,/^}$/p' "$ROOT_DIR/policy/executor/executor_calibrate.sh")"
persist_calibration_props "$MODDIR/results.env"

expected='ro.ril.gprsclass=34
ro.ril.ltea.category=6
ro.ril.lte.category=15
ro.ril.nr5g.category=4'
[ "$(cat "$MODDIR/system.prop")" = "$expected" ] || { cat "$MODDIR/system.prop"; exit 1; }

# No key within the window must return 2 (calibrate after reboot).
TMPDIR="$TMP_ROOT"
timeout() { sleep 1; return 124; }
eval "$(sed -n '/^chooseport() {$/,/^}$/p' "$ROOT_DIR/addon/Volume-Key-Selector/utils.sh")"
rc=0
chooseport 1 || rc=$?
[ "$rc" -eq 2 ] || { echo "expected 2, got $rc"; exit 1; }

printf '%s\n' 'ok'
