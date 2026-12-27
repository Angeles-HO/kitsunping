#!/system/bin/sh
# Measures which DNS server answers fastest on the current network and records
# it in cache/dns.best. It does not change the system DNS.
SCRIPT_DIR="${0%/*}"
MODDIR="${MODDIR:-${SCRIPT_DIR%/network/dns}}"
DATA_DIR="${DNS_DATA_DIR:-$SCRIPT_DIR/data}"
OUT="$MODDIR/cache/dns.best"
RESULTS="$MODDIR/cache/dns.results"
DOMAINS="${DNS_TEST_DOMAINS:-google.com instagram.com youtube.com wikipedia.org cloudflare.com}"
PUBLIC_DNS="1.1.1.1 8.8.8.8 9.9.9.9"

JQ="$MODDIR/addon/jq/arm64/jq"
case "$(getprop ro.product.cpu.abi 2>/dev/null)" in armeabi*) JQ="$MODDIR/addon/jq/armv7/jq" ;; esac
[ -x "$JQ" ] || JQ="$(command -v jq 2>/dev/null)"

now_ms() { date +%s%3N; }

# A raw A-record query: nslookup adds ~150ms of its own, which hides the server.
# A query as a printf format. It must be sent by a single printf: nc turns each
# write into its own datagram.
dns_packet() {
    local label packet
    packet='\022\064\001\000\000\001\000\000\000\000\000\000'
    for label in $(printf '%s' "$1" | tr '.' ' '); do
        packet="$packet\\$(printf '%03o' "${#label}")$label"
    done
    printf '%s' "$packet"'\000\000\001\000\001'
}

# Prints the milliseconds until the reply arrives; fails if none does. head
# returns with the first datagram, although nc lingers for a second.
lookup_ms() {
    local packet start out
    packet="$(dns_packet "$1")"
    start="$(now_ms)"
    out="$(printf "$packet" | toybox nc -u -W 1 -q 1 "$2" 53 2>/dev/null | {
        bytes="$(head -c 16 2>/dev/null | wc -c)"
        [ "$bytes" -gt 12 ] && echo $(($(now_ms) - start))
    })"
    [ -n "$out" ] && printf '%s' "$out"
}

# Dual SIM properties are comma separated and either slot may be empty.
first_value() {
    local v
    for v in $(getprop "$1" 2>/dev/null | tr ',' ' '); do
        printf '%s' "$v"
        return 0
    done
}

operator_dns() {
    local numeric iso mcc mnc file
    numeric="$(first_value gsm.sim.operator.numeric)"
    iso="$(first_value gsm.sim.operator.iso-country)"
    file="$DATA_DIR/countries/$iso.json"
    [ -n "$JQ" ] && [ -f "$file" ] && [ "${#numeric}" -ge 5 ] || return 0
    mcc="${numeric%"${numeric#???}"}"
    mnc="${numeric#???}"
    [ "${#mnc}" -eq 2 ] && mnc="0$mnc"
    "$JQ" -r --argjson mcc "$mcc" --arg mnc "$mnc" \
        '.entries[]? | select(.mcc == $mcc and .mnc == $mnc) | .dns[]?' "$file" 2>/dev/null
}

median() {
    printf '%s\n' "$@" | sort -n | awk '{v[NR]=$1} END {if (NR) print v[int((NR+1)/2)]}'
}

best_dns_main() {
    local servers s d start i best best_ms ms list total

    servers=""
    for s in $(operator_dns) $PUBLIC_DNS; do
        case " $servers " in *" $s "*) ;; *) servers="$servers $s" ;; esac
    done

    # One domain at a time across all servers, so a network hiccup hits them alike.
    total=0
    for d in $DOMAINS; do
        total=$((total + 1))
        i=0
        for s in $servers; do
            i=$((i + 1))
            if ms="$(lookup_ms "$d" "$s")"; then
                eval "times_$i=\"\${times_$i:-} $ms\""
            fi
        done
    done

    mkdir -p "$MODDIR/cache" 2>/dev/null
    : > "$RESULTS"
    best="" best_ms="" i=0
    for s in $servers; do
        i=$((i + 1))
        eval "list=\${times_$i:-}"
        set -- $list
        ms="$(median "$@")"
        printf '%s ok=%s/%s median_ms=%s\n' "$s" "$#" "$total" "${ms:--}" >> "$RESULTS"
        # A server may miss at most one query to be eligible.
        [ "$#" -ge $((total - 1)) ] || continue
        if [ -z "$best" ] || [ "$ms" -lt "$best_ms" ]; then
            best="$s" best_ms="$ms"
        fi
    done

    if [ -z "$best" ]; then
        rm -f "$OUT"
        return 1
    fi
    printf 'DNS=%s\nMEDIAN_MS=%s\nTS=%s\n' "$best" "$best_ms" "$(date +%s)" > "$OUT.tmp.$$" &&
        mv "$OUT.tmp.$$" "$OUT"
}

best_dns_main
