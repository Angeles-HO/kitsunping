#!/system/bin/sh
# Android Private DNS (DNS over TLS). Nothing is changed unless the user asks:
# "recommend" (the app's Calibrate button) only records which public resolver
# answers fastest, for the app to suggest.
# Usage: auto_dns.sh apply|select|recommend|tick|restore
# The choice is cache/dns.app (set for the app in front), else
# persist.kitsunping.dns_mode: system (default, leave Android's setting), auto
# (keep the fastest), cloudflare, google, quad9 or custom:<hostname> (not
# validated by us).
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
# What auto mode picked last, which may differ from what an app has in place.
AUTO_PROP=persist.kitsunping.dns_auto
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

# The address to probe: known names by IP, custom ones by name.
dot_ip() {
    case "$1" in
        one.one.one.one) echo 1.1.1.1 ;;
        dns.google) echo 8.8.8.8 ;;
        dns.quad9.net) echo 9.9.9.9 ;;
        *) echo "$1" ;;
    esac
}

dns_choice() {
    local choice=""
    [ -f "$MODDIR/cache/dns.app" ] && choice="$(cat "$MODDIR/cache/dns.app" 2>/dev/null)"
    [ -n "$choice" ] || choice="$(getprop persist.kitsunping.dns_mode)"
    echo "${choice:-system}"
}

# Read by the app: what was asked for and what is in place.
write_state() {
    printf 'choice=%s\nhost=%s\nstatus=%s\nvalidated_by_us=%s\n' \
        "$(dns_choice)" "$(getprop $APPLIED_PROP)" "$1" "$2" > "$MODDIR/cache/dns.state"
}

dot_reachable() {
    toybox nc -w 3 "$1" 853 </dev/null >/dev/null 2>&1 ||
        toybox nc -w 3 "$1" 853 </dev/null >/dev/null 2>&1
}

# Android's own ip: the daemon's PATH may hold a bundled one that does not link.
route_line() {
    local ip=/system/bin/ip
    [ -x "$ip" ] || ip=ip
    "$ip" route get 1.1.1.1 2>/dev/null
}
has_route() { route_line >/dev/null; }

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
        put_setting private_dns_specifier "${original#*:}"
        put_setting private_dns_mode "${original%%:*}"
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

# Puts a server in place and keeps it only if Android validates it.
use_host() {
    local host="$1" applied
    applied="$(getprop $APPLIED_PROP)"
    if [ "$applied" = "$host" ] && is_ours "$host"; then return 0; fi
    [ -n "$applied" ] || setprop $ORIGINAL_PROP \
        "$(get_setting private_dns_mode):$(get_setting private_dns_specifier)"
    put_setting private_dns_specifier "$host"
    put_setting private_dns_mode hostname
    setprop $APPLIED_PROP "$host"
    dns_validated "$host" && return 0
    log_dns "Android did not validate $host"
    dns_restore
    return 1
}

measure() {
    date +%s > "$LAST"
    MODDIR="$MODDIR" /system/bin/sh "$MODDIR/network/dns/best_dns.sh"
}

# Kind of network in use, so the app can tell where a suggestion was measured.
network_kind() {
    case "$(route_line)" in
        *"dev wlan"*) echo wifi ;;
        *"dev rmnet"*|*"dev ccmni"*) echo mobile ;;
        *) echo other ;;
    esac
}

# Records the fastest usable public resolver without applying it.
recommend() {
    local ms ip host out="$MODDIR/cache/dns.recommended"
    ranked_public | while read -r ms ip; do
        dot_reachable "$ip" || continue
        host="$(dot_host "$ip")"
        case "$host" in
            one.one.one.one) host=cloudflare ;;
            dns.google) host=google ;;
            dns.quad9.net) host=quad9 ;;
        esac
        printf 'choice=%s\nms=%s\nts=%s\nnet=%s\n' "$host" "$ms" "$(date +%s)" "$(network_kind)" > "$out.tmp.$$"
        mv "$out.tmp.$$" "$out"
        break
    done
}

apply_auto() {
    local host current_ms best_ms best_ip ip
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
        write_state blocked 1
        return 0
    fi

    # Winners differ by noise; leave the previous pick only for a clear gain.
    host="$(getprop $AUTO_PROP)"
    if [ -n "$host" ]; then
        ip="$(dot_ip "$host")"
        current_ms="$(ranked_public | grep " $ip\$" | cut -d' ' -f1)"
        if [ -n "$current_ms" ] && [ "$current_ms" -le $((best_ms + 20)) ] && dot_reachable "$ip"; then
            best_ms="$current_ms"
        else
            host=""
        fi
    fi
    [ -n "$host" ] || host="$(dot_host "$best_ip")"

    if use_host "$host"; then
        setprop $AUTO_PROP "$host"
        log_dns "Private DNS set to $host (${best_ms} ms)"
        write_state applied 1
    else
        write_state blocked 1
    fi
}

apply_fixed() {
    local host="$1" validated="$2"
    if dot_reachable "$(dot_ip "$host")" && use_host "$host"; then
        log_dns "Private DNS set to $host"
        write_state applied "$validated"
    else
        log_dns "$host is not usable on this network"
        dns_restore
        write_state blocked "$validated"
    fi
}

# apply and recommend put the choice in place; select only changes the server.
# Test queries are sent only for "recommend" or when the choice is auto.
dns_apply() {
    local choice host measured=0

    if [ "$(getprop persist.kitsunping.dns_apply)" = "0" ]; then
        dns_restore
        write_state system 1
        [ "$1" = "recommend" ] || return 0
        measure && recommend
        return
    fi

    choice="$(dns_choice)"
    if [ "$1" = "recommend" ] ||
        { [ "$choice" = "auto" ] && { [ "$1" = "apply" ] || [ ! -s "$RESULTS" ]; }; }; then
        measure
        measured=$?
        [ "$measured" -ne 0 ] || recommend
    fi

    case "$choice" in
        auto)
            [ "$measured" -eq 0 ] || return "$measured"
            if may_manage; then apply_auto; else write_state user 1; fi
            ;;
        system)
            dns_restore
            write_state system 1
            ;;
        cloudflare|google|quad9|custom:*)
            # An explicit choice may replace the user's Android setting, which
            # is saved and restored; a later manual change still wins.
            if [ -n "$(getprop $APPLIED_PROP)" ] && ! may_manage; then
                write_state user 1
                return 0
            fi
            case "$choice" in
                cloudflare) apply_fixed one.one.one.one 1 ;;
                google) apply_fixed dns.google 1 ;;
                quad9) apply_fixed dns.quad9.net 1 ;;
                *)
                    host="${choice#custom:}"
                    case "$host" in
                        ''|-*|*[!A-Za-z0-9.-]*) write_state invalid 0 ;;
                        *) apply_fixed "$host" 0 ;;
                    esac
                    ;;
            esac
            ;;
        *) write_state invalid 0 ;;
    esac
    return "$measured"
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
        [ $(($(date +%s) - last)) -ge "$RETRY_SEC" ] && has_route && dns_apply apply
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
    apply) dns_apply apply ;;
    select) dns_apply select ;;
    recommend) dns_apply recommend ;;
    tick) dns_tick ;;
    restore) dns_restore ;;
esac
