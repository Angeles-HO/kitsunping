#!/system/bin/sh
# Applies the fastest public resolver as Android Private DNS (DNS over TLS).
# Usage: auto_dns.sh apply|tick|restore
# persist.kitsunping.dns_apply=0 turns it off and restores the previous setting.
# A Private DNS the user chose is never replaced.
SCRIPT_DIR="${0%/*}"
MODDIR="${MODDIR:-${SCRIPT_DIR%/network/dns}}"
RESULTS="$MODDIR/cache/dns.results"
LAST="$MODDIR/cache/dns.last_attempt"
LOCK="$MODDIR/cache/dns.lock"
# Persisted properties survive module updates, unlike cache/.
APPLIED_PROP=persist.kitsunping.dns_applied
ORIGINAL_PROP=persist.kitsunping.dns_original
RETRY_SEC="${DNS_RETRY_SEC:-600}"

log_dns() { echo "[DNS] $*"; }

# Only public resolvers offer DNS over TLS; operator servers cannot be applied.
dot_host() {
    case "$1" in
        1.1.1.1) echo one.one.one.one ;;
        8.8.8.8) echo dns.google ;;
        9.9.9.9) echo dns.quad9.net ;;
        *) return 1 ;;
    esac
}

dot_ip() {
    case "$1" in
        one.one.one.one) echo 1.1.1.1 ;;
        dns.google) echo 8.8.8.8 ;;
        dns.quad9.net) echo 9.9.9.9 ;;
        *) return 1 ;;
    esac
}

dot_reachable() {
    toybox nc -w 3 "$1" 853 </dev/null >/dev/null 2>&1 ||
        toybox nc -w 3 "$1" 853 </dev/null >/dev/null 2>&1
}

has_route() { ip route get 1.1.1.1 >/dev/null 2>&1; }

get_setting() {
    local value
    value="$(settings get global "$1" 2>/dev/null)"
    [ "$value" = "null" ] || printf '%s' "$value"
}

put_setting() {
    if [ -n "$2" ]; then
        settings put global "$1" "$2" >/dev/null 2>&1
    else
        settings delete global "$1" >/dev/null 2>&1
    fi
}

is_ours() {
    [ "$(get_setting private_dns_mode)" = "hostname" ] &&
        [ "$(get_setting private_dns_specifier)" = "$1" ]
}

# False when the choice belongs to the user. Changing it after us turns us off.
may_manage() {
    local applied mode
    applied="$(getprop $APPLIED_PROP)"
    if [ -n "$applied" ]; then
        is_ours "$applied" && return 0
        log_dns "Private DNS was changed by the user; leaving it alone"
        setprop persist.kitsunping.dns_apply 0
        setprop $APPLIED_PROP ""
        return 1
    fi
    mode="$(get_setting private_dns_mode)"
    case "$mode" in hostname|off) return 1 ;; esac
    return 0
}

dns_restore() {
    local applied original
    applied="$(getprop $APPLIED_PROP)"
    [ -n "$applied" ] || return 0
    if is_ours "$applied"; then
        original="$(getprop $ORIGINAL_PROP)"
        put_setting private_dns_specifier "${original#*|}"
        put_setting private_dns_mode "${original%%|*}"
        log_dns "Previous Private DNS restored"
    fi
    setprop $APPLIED_PROP ""
}

# Android lists the server name once the resolver has validated it.
dns_validated() {
    local i=0
    while [ "$i" -lt "${DNS_VALIDATE_TRIES:-10}" ]; do
        dumpsys connectivity 2>/dev/null |
            grep -q "PrivateDnsServerName: $1 ValidatedPrivateDnsAddresses: \[[^]]" && return 0
        i=$((i + 1))
        sleep 2
    done
    return 1
}

# Public servers from the last measurement, fastest first: "median ip".
ranked_public() {
    local ip ok median
    while read -r ip ok median; do
        dot_host "$ip" >/dev/null || continue
        median="${median#median_ms=}"
        ok="${ok#ok=}"
        case "$median" in ''|*[!0-9]*) continue ;; esac
        [ "${ok%/*}" -ge $((${ok#*/} - 1)) ] || continue
        echo "$median $ip"
    done < "$RESULTS" | sort -n
}

dns_apply() {
    local measured applied current_ms best_ms best_ip ip ms host

    if [ "$(getprop persist.kitsunping.dns_apply)" = "0" ]; then
        dns_restore
        MODDIR="$MODDIR" /system/bin/sh "$MODDIR/network/dns/best_dns.sh"
        return
    fi

    date +%s > "$LAST"
    MODDIR="$MODDIR" /system/bin/sh "$MODDIR/network/dns/best_dns.sh"
    measured=$?
    [ "$measured" -eq 0 ] || return "$measured"
    may_manage || return 0

    best_ms="" best_ip=""
    for ip in $(ranked_public | cut -d' ' -f2); do
        if dot_reachable "$ip"; then
            best_ip="$ip"
            best_ms="$(ranked_public | grep " $ip\$" | cut -d' ' -f1)"
            break
        fi
    done
    if [ -z "$best_ip" ]; then
        log_dns "No server reachable over TLS on this network"
        dns_restore
        return 0
    fi

    # Winners differ by noise; switch only for a clear gain.
    applied="$(getprop $APPLIED_PROP)"
    if [ -n "$applied" ]; then
        ip="$(dot_ip "$applied")"
        current_ms="$(ranked_public | grep " $ip\$" | cut -d' ' -f1)"
        if [ -n "$current_ms" ] && [ "$current_ms" -le $((best_ms + 20)) ] && dot_reachable "$ip"; then
            return 0
        fi
    fi

    host="$(dot_host "$best_ip")"
    [ "$applied" = "$host" ] && return 0
    [ -n "$applied" ] || setprop $ORIGINAL_PROP \
        "$(get_setting private_dns_mode)|$(get_setting private_dns_specifier)"
    put_setting private_dns_specifier "$host"
    put_setting private_dns_mode hostname
    setprop $APPLIED_PROP "$host"
    if dns_validated "$host"; then
        log_dns "Private DNS set to $host (${best_ms} ms)"
    else
        log_dns "Android did not validate $host"
        dns_restore
    fi
}

# Cheap periodic check: leave a network that blocks port 853, retry later.
dns_tick() {
    local applied last=0
    applied="$(getprop $APPLIED_PROP)"
    if [ "$(getprop persist.kitsunping.dns_apply)" = "0" ]; then
        dns_restore
    elif [ -n "$applied" ]; then
        may_manage || return 0
        has_route || return 0
        dot_reachable "$(dot_ip "$applied")" || {
            log_dns "Port 853 is not reachable on this network"
            dns_restore
            date +%s > "$LAST"
        }
    else
        [ -f "$LAST" ] && IFS= read -r last < "$LAST"
        [ $(($(date +%s) - last)) -ge "$RETRY_SEC" ] && has_route && dns_apply
    fi
    return 0
}

mkdir -p "$MODDIR/cache" 2>/dev/null
# One run at a time; a lock older than two minutes was left behind.
waited=0
while ! mkdir "$LOCK" 2>/dev/null; do
    [ -z "$(find "$LOCK" -maxdepth 0 -mmin +2 2>/dev/null)" ] || break
    # A periodic check can be skipped; an explicit request waits its turn.
    [ "${1:-apply}" = "tick" ] && exit 0
    [ "$waited" -lt 60 ] || exit 1
    waited=$((waited + 1))
    sleep 1
done
trap 'rmdir "$LOCK" 2>/dev/null' EXIT
trap 'exit 1' TERM INT

case "${1:-apply}" in
    apply) dns_apply ;;
    tick) dns_tick ;;
    restore) dns_restore ;;
esac
