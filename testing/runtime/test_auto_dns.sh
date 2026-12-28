#!/bin/sh
# Private DNS is applied, restored, and never taken from the user.
set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
mkdir -p "$T/bin" "$T/mod/network/dns" "$T/state" "$T/mod/cache"
cp "$ROOT_DIR/network/dns/auto_dns.sh" "$T/mod/network/dns/"
cat > "$T/mod/network/dns/best_dns.sh" <<EOS
printf '%s\n' '10.0.0.1 ok=5/5 median_ms=5' '8.8.8.8 ok=5/5 median_ms=30' '1.1.1.1 ok=5/5 median_ms=20' '9.9.9.9 ok=2/5 median_ms=1' > "$T/mod/cache/dns.results"
EOS

stub() { printf '#!/bin/sh\n%s\n' "$2" > "$T/bin/$1"; chmod +x "$T/bin/$1"; }
stub getprop "cat $T/state/\$1 2>/dev/null || :"
stub setprop "printf '%s' \"\$2\" > $T/state/\$1"
stub settings "f=$T/state/\$3; case \$1 in get) cat \$f 2>/dev/null || echo null ;; put) printf '%s' \"\$4\" > \$f ;; delete) rm -f \$f ;; esac"
stub toybox "[ ! -f $T/state/blocked ]"
stub ip "echo 1.1.1.1 dev wlan0"
stub dumpsys "echo \"PrivateDnsServerName: \$(cat $T/state/private_dns_specifier) ValidatedPrivateDnsAddresses: [1.1.1.1]\""
ln -s "$(command -v sh)" "$T/bin/system-sh"
sed -i "s#/system/bin/sh#$T/bin/system-sh#" "$T/mod/network/dns/auto_dns.sh"
run() { PATH="$T/bin:$PATH" sh "$T/mod/network/dns/auto_dns.sh" "$1" >/dev/null; }
value() { cat "$T/state/$1" 2>/dev/null || :; }

# By default nothing is measured or changed.
run apply
[ ! -f "$T/mod/cache/dns.results" ]
[ ! -f "$T/state/private_dns_mode" ]

# Calibrating records a suggestion and still changes nothing.
run recommend
grep -qx 'choice=cloudflare' "$T/mod/cache/dns.recommended"
grep -qx 'net=wifi' "$T/mod/cache/dns.recommended"
[ ! -f "$T/state/private_dns_mode" ]

# Auto, once chosen, applies the fastest reliable public server, ignoring the operator's.
printf 'auto' > "$T/state/persist.kitsunping.dns_mode"
run apply
[ "$(value private_dns_mode)" = hostname ]
[ "$(value private_dns_specifier)" = one.one.one.one ]

# Auto mode goes back to its own pick after an app had another server.
printf 'google' > "$T/mod/cache/dns.app"
run select
[ "$(value private_dns_specifier)" = dns.google ]
rm "$T/mod/cache/dns.app"
run select
[ "$(value private_dns_specifier)" = one.one.one.one ]

# A network blocking port 853 gets the previous setting back.
touch "$T/state/blocked"
run tick
[ ! -f "$T/state/private_dns_mode" ]
[ ! -f "$T/state/private_dns_specifier" ]
[ -z "$(value persist.kitsunping.dns_applied)" ]
rm "$T/state/blocked"

# A change made by the user turns the feature off.
run apply
printf 'off' > "$T/state/private_dns_mode"
run tick
[ "$(value persist.kitsunping.dns_apply)" = 0 ]
[ "$(value private_dns_mode)" = off ]

# A Private DNS the user already had is never replaced.
rm "$T/state/persist.kitsunping.dns_apply"
printf 'hostname' > "$T/state/private_dns_mode"
printf 'dns.adguard.com' > "$T/state/private_dns_specifier"
run apply
[ "$(value private_dns_specifier)" = dns.adguard.com ]

# An explicit choice replaces it and "system" gives it back.
printf 'cloudflare' > "$T/mod/cache/dns.app"
run select
[ "$(value private_dns_specifier)" = one.one.one.one ]
grep -q '^validated_by_us=1' "$T/mod/cache/dns.state"
printf 'system' > "$T/mod/cache/dns.app"
run select
[ "$(value private_dns_specifier)" = dns.adguard.com ]

# A custom server is applied and marked as not validated by us.
printf 'custom:dns.example.net' > "$T/mod/cache/dns.app"
run select
[ "$(value private_dns_specifier)" = dns.example.net ]
grep -q '^validated_by_us=0' "$T/mod/cache/dns.state"

# A malformed custom name changes nothing.
printf 'custom:bad;name' > "$T/mod/cache/dns.app"
run select
[ "$(value private_dns_specifier)" = dns.example.net ]
grep -q '^status=invalid' "$T/mod/cache/dns.state"

printf '%s\n' 'ok'
