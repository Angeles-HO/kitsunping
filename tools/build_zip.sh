#!/bin/sh
# Build the flashable module ZIP from tracked files only (docs, tests, website
# and repo metadata stay out). Usage: tools/build_zip.sh [output.zip]
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT=${1:-"$ROOT/dist/Kitsunping.zip"}
case $OUT in /*) ;; *) OUT="$PWD/$OUT" ;; esac
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

cd "$ROOT"
git ls-files -- addon bin core installer lib META-INF models \
    net_profiles network policy 'tools/*.sh' LICENSE module.prop banner.webp system.prop \
    target.prop update.json setup.sh |
    grep -v -e '\.md$' -e '^tools/build_zip\.sh$' -e '^tools/release\.sh$' \
        -e '^tools/native_snapshot_metrics\.sh$' -e '^tools/network_discovery_v1_soak\.sh$' \
        -e '^tools/performance_monitor_lifecycle\.sh$' |
    while IFS= read -r file; do
        mkdir -p "$STAGE/$(dirname "$file")"
        cp "$file" "$STAGE/$file"
    done

# Magisk expects these at the module root.
mv "$STAGE/setup.sh" "$STAGE/customize.sh"
cp "$STAGE/installer/service.sh" "$STAGE/installer/post-fs-data.sh" \
    "$STAGE/installer/uninstall.sh" "$STAGE/"

mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
(cd "$STAGE" && find . -type f | LC_ALL=C sort | zip -q -X "$OUT" -@)
sha256sum "$OUT"
