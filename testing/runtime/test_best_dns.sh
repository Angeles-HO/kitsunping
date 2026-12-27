#!/bin/sh
# The DNS detector picks the fastest server that answers, and records nothing
# when none does.
set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' EXIT INT TERM

mkdir -p "$TMP_ROOT/bin"
cat > "$TMP_ROOT/bin/getprop" <<'EOS'
#!/bin/sh
exit 0
EOS
# Stands in for `toybox nc -u -W 1 -q 1 <server> 53`.
cat > "$TMP_ROOT/bin/toybox" <<'EOS'
#!/bin/sh
cat >/dev/null
case "$7" in
    8.8.8.8) printf '%032d' 0 ;;
    1.1.1.1) sleep 0.2; printf '%032d' 0 ;;
esac
EOS
chmod +x "$TMP_ROOT/bin/getprop" "$TMP_ROOT/bin/toybox"

PATH="$TMP_ROOT/bin:$PATH" MODDIR="$TMP_ROOT" sh "$ROOT_DIR/network/dns/best_dns.sh"
grep -qx 'DNS=8.8.8.8' "$TMP_ROOT/cache/dns.best"
grep -q '^9.9.9.9 ok=0/5' "$TMP_ROOT/cache/dns.results"

rm "$TMP_ROOT/cache/dns.best"
printf '#!/bin/sh\nexit 1\n' > "$TMP_ROOT/bin/toybox"
rc=0
PATH="$TMP_ROOT/bin:$PATH" MODDIR="$TMP_ROOT" sh "$ROOT_DIR/network/dns/best_dns.sh" || rc=$?
[ "$rc" -ne 0 ] && [ ! -f "$TMP_ROOT/cache/dns.best" ]

printf '%s\n' 'ok'
