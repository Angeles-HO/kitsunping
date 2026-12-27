#!/system/bin/sh

# Network utility functions

# Return codes
PING_USABLE=0       # Can be used for metrics (C=true)
PING_RESPONDS=1     # responds but without useful metrics (A=true, B=false)
PING_NO_RESP=2      # no response / error (A=false)

# Configurables (can be exported from the environment)
PING_COUNT=${PING_COUNT:-3}
PING_TIMEOUT=${PING_TIMEOUT:-2}
MIN_OK_REPLIES=${MIN_OK_REPLIES:-2}

KITSUNPINGD_LEGACY_COLLECTORS_FILE="${KITSUNPINGD_LEGACY_COLLECTORS_FILE:-${ADDON_DIR:-${MODDIR:-/data/adb/modules/Kitsunping}/addon}/functions/legacy_network_collectors.sh}"
KITSUNPINGD_SNAPSHOT_BRIDGE_FILE="${KITSUNPINGD_SNAPSHOT_BRIDGE_FILE:-${ADDON_DIR:-${MODDIR:-/data/adb/modules/Kitsunping}/addon}/functions/snapshot_bridge.sh}"
KITSUNPINGD_SNAPSHOT_METRICS_FILE="${KITSUNPINGD_SNAPSHOT_METRICS_FILE:-${ADDON_DIR:-${MODDIR:-/data/adb/modules/Kitsunping}/addon}/functions/snapshot_metrics.sh}"

[ -r "$KITSUNPINGD_LEGACY_COLLECTORS_FILE" ] && . "$KITSUNPINGD_LEGACY_COLLECTORS_FILE"
[ -r "$KITSUNPINGD_SNAPSHOT_BRIDGE_FILE" ] && . "$KITSUNPINGD_SNAPSHOT_BRIDGE_FILE"
[ -r "$KITSUNPINGD_SNAPSHOT_METRICS_FILE" ] && . "$KITSUNPINGD_SNAPSHOT_METRICS_FILE"

# Get Wi-Fi status with more detailed reason codes
# Returns: iface=IFACE link=STATE ip=HAS_IP egress=DEF_ROUTE reason=REASON
# Usage: get_wifi_status [IFACE]
# Reason codes:
# - link_down: interface is down
# - no_ip: interface is up but has no IP address
# - no_default_route: interface is up with IP but not default route
# - usable_route: interface is up with IP and is default route
get_wifi_status() {
    local wifi_iface="${1:-${WIFI_IFACE:-}}" native_status

    if native_status="$(get_native_wifi_status)"; then
        command -v runtime_profiler_snapshot_hit >/dev/null 2>&1 && runtime_profiler_snapshot_hit
        # No caller-provided interface means the Shell fallback would also
        # auto-detect it before its three link/IP/route probes.
        if [ -z "${1:-${WIFI_IFACE:-}}" ]; then
            kitsunpingd_metrics_record "wifi_status" 4 0 0 4
        else
            kitsunpingd_metrics_record "wifi_status" 3 0 0 3
        fi
        printf '%s\n' "$native_status"
        return 0
    fi

    command -v runtime_profiler_snapshot_miss >/dev/null 2>&1 && runtime_profiler_snapshot_miss
    command -v runtime_profiler_fallback >/dev/null 2>&1 && runtime_profiler_fallback
    legacy_get_wifi_status "$wifi_iface"
}

# get_mobile_status:
#   Pure diagnostic function. Does not detect or select interfaces.
#   The caller must pass the interface name (e.g., rmnet_data0).
#
# Returns: iface=IFACE link=STATE ip=HAS_IP egress=DEF_ROUTE reason=REASON
# Reason codes:
# - link_down: interface is down
# - no_ip: interface is up but has no IP address
# - no_default_route: interface is up with IP but not default route
# - usable_route: interface is up with IP and is default route
get_mobile_status() {
    local iface="$1" native_status

    if native_status="$(get_native_mobile_status "$iface")"; then
        command -v runtime_profiler_snapshot_hit >/dev/null 2>&1 && runtime_profiler_snapshot_hit
        [ "$iface" = "none" ] || [ -z "$iface" ] || kitsunpingd_metrics_record "mobile_status" 3 0 0 3
        printf '%s\n' "$native_status"
        return 0
    fi

    command -v runtime_profiler_snapshot_miss >/dev/null 2>&1 && runtime_profiler_snapshot_miss
    command -v runtime_profiler_fallback >/dev/null 2>&1 && runtime_profiler_fallback
    legacy_get_mobile_status "$iface"
}

# get_current_iface:
#   Resolves which interface is currently active according to routing policy.
#
# Output: interface name (e.g., wlan0, rmnet_data0) or "" if none found.
# Usage: get_current_iface
get_current_iface() {
    local native_iface
    if native_iface="$(get_native_current_iface)"; then
        command -v runtime_profiler_snapshot_hit >/dev/null 2>&1 && runtime_profiler_snapshot_hit
        kitsunpingd_metrics_record "current_iface" 1 0 0 1
        printf '%s' "$native_iface"
        return
    fi
    command -v runtime_profiler_snapshot_miss >/dev/null 2>&1 && runtime_profiler_snapshot_miss
    command -v runtime_profiler_fallback >/dev/null 2>&1 && runtime_profiler_fallback
    legacy_get_current_iface
}

# Get Wi-Fi RSSI in dBm (best-effort)
# Usage: get_wifi_rssi_dbm [IFACE]
# Output: integer RSSI (e.g., -55) or empty if unavailable
get_wifi_rssi_dbm() {
    local wifi_iface="${1:-${WIFI_IFACE:-}}" rssi="" native_rssi

    if native_rssi="$(get_native_wifi_rssi_dbm)"; then
        command -v runtime_profiler_snapshot_hit >/dev/null 2>&1 && runtime_profiler_snapshot_hit
        if [ -r /proc/net/wireless ]; then
            kitsunpingd_metrics_record "wifi_rssi" 0 0 0 3
        elif command_exists dumpsys; then
            kitsunpingd_metrics_record "wifi_rssi" 0 0 1 2
        fi
        printf '%s' "$native_rssi"
        return 0
    fi

    command -v runtime_profiler_snapshot_miss >/dev/null 2>&1 && runtime_profiler_snapshot_miss
    command -v runtime_profiler_fallback >/dev/null 2>&1 && runtime_profiler_fallback

    # Fast path: kernel wireless stats (if present)
    if [ -r /proc/net/wireless ]; then
        rssi=$(awk -v dev="${wifi_iface}:" '$1==dev {print $4; exit}' /proc/net/wireless 2>/dev/null)
        rssi=$(printf '%s' "$rssi" | awk '{gsub(/[^0-9-]/,"",$0); if($0!="") print $0; }')

        # Some kernels/drivers expose signal level as an unsigned byte (0..255)
        # or as a positive magnitude (e.g., 54 meaning -54). Normalize to dBm-like negative values.
        if printf '%s' "$rssi" | grep -Eq '^[0-9]+$'; then
            if [ "$rssi" -ge 128 ] && [ "$rssi" -le 255 ]; then
                # 8-bit two's complement (e.g., 198 -> -58)
                rssi=$((rssi - 256))
            elif [ "$rssi" -gt 0 ] && [ "$rssi" -le 127 ]; then
                rssi=$(( -1 * rssi ))
            fi
        fi
    fi

    # A level of 0 means the driver does not report it.
    [ "$rssi" = "0" ] && rssi=""

    # Fallback: dumpsys wifi (heavier)
    if [ -z "$rssi" ] && command_exists dumpsys; then
        rssi=$(dumpsys wifi 2>/dev/null | awk '
            /rssi=/ {
                if (match($0, /rssi=-?[0-9]+/)) {
                    s=substr($0, RSTART, RLENGTH)
                    sub(/rssi=/, "", s)
                    print s
                    exit
                }
            }
            /RSSI:/ {
                if (match($0, /RSSI:[[:space:]]*-?[0-9]+/)) {
                    s=substr($0, RSTART, RLENGTH)
                    sub(/RSSI:[[:space:]]*/, "", s)
                    print s
                    exit
                }
            }
        ')
        rssi=$(printf '%s' "$rssi" | awk '{gsub(/[^0-9-]/,"",$0); if($0!="") print $0; }')
    fi

    printf '%s' "$rssi"
}

# =============================
# Extended Wi-Fi info helpers
# =============================
WIFI_INFO_CACHE_FILE="${MODDIR}/cache/wifi.info"
IW_CHECK_INTERVAL="${IW_CHECK_INTERVAL:-120}"
IW_BIN=""
IW_USABLE=""
IW_LAST_CHECK=0
WIFI_INFO_SOURCE=""
WIFI_RAW_IW_OUT=""
WIFI_RAW_DUMPSYS_OUT=""

resolve_iw_binary() {
    if [ -n "$IW_BIN" ] && [ -x "$IW_BIN" ]; then
        return 0
    fi

    if [ -n "${MODDIR:-}" ] && [ -x "$MODDIR/addon/iw/iw" ]; then
        IW_BIN="$MODDIR/addon/iw/iw"
        return 0
    fi

    if [ -n "${ADDON_DIR:-}" ] && [ -x "$ADDON_DIR/iw/iw" ]; then
        IW_BIN="$ADDON_DIR/iw/iw"
        return 0
    fi

    if [ -x "/data/adb/modules/Kitsunping/addon/iw/iw" ]; then
        IW_BIN="/data/adb/modules/Kitsunping/addon/iw/iw"
        return 0
    fi

    if command -v iw >/dev/null 2>&1; then
        IW_BIN="$(command -v iw 2>/dev/null)"
        return 0
    fi

    return 1
}

normalize_pipe_list() {
    local s="$1"
    case "$s" in
        *'{'*|*'}'*|*'='*)
            printf '%s' ""
            return 0
            ;;
    esac
    s=$(printf '%s' "$s" | tr ',' ' ' | tr 'A-Z' 'a-z')
    s=$(printf '%s' "$s" | awk '{gsub(/[[:space:]]+/, " "); gsub(/^ | $/, ""); print}')
    [ -z "$s" ] && return 0
    printf '%s' "$s" | awk '{for (i=1;i<=NF;i++) {gsub(/[^a-z0-9._:+-]/, "", $i); if ($i != "") print $i}}' | LC_ALL=C sort -u | \
        awk 'NR==1{printf "%s", $0; next} {printf "|%s", $0} END{print ""}'
}

sanitize_kv_value() {
    local v="$1"
    v=$(printf '%s' "$v" | tr '\r\n\t' '   ')
    v=$(printf '%s' "$v" | awk '{gsub(/[[:space:]]+/, " "); gsub(/^ | $/, ""); print}')
    v=$(printf '%s' "$v" | tr ' ' '_')
    v=$(printf '%s' "$v" | tr -cd '[:alnum:]_.:+@-')
    printf '%s' "$v"
}

normalize_freq_mhz() {
    local f="$1"
    printf '%s' "$f" | awk '{gsub(/[^0-9.]/, ""); if ($0=="") exit; printf "%d", $0+0.5 }'
}

derive_band_from_freq() {
    local f="$1"
    case "$f" in ''|*[!0-9]* ) echo ""; return 0;; esac
    if [ "$f" -ge 2400 ] && [ "$f" -le 2484 ]; then
        echo "2g"
    elif [ "$f" -ge 5150 ] && [ "$f" -le 5850 ]; then
        echo "5g"
    elif [ "$f" -ge 5925 ] && [ "$f" -le 7125 ]; then
        echo "6g"
    else
        echo "unknown"
    fi
}

channel_from_freq() {
    local f="$1" ch=""
    case "$f" in ''|*[!0-9]* ) echo ""; return 0;; esac
    if [ "$f" -ge 2412 ] && [ "$f" -le 2472 ]; then
        ch=$(( (f - 2407) / 5 ))
    elif [ "$f" -eq 2484 ]; then
        ch=14
    elif [ "$f" -ge 5000 ] && [ "$f" -le 5895 ]; then
        ch=$(( (f - 5000) / 5 ))
    elif [ "$f" -ge 5955 ] && [ "$f" -le 7115 ]; then
        ch=$(( (f - 5950) / 5 ))
    fi
    printf '%s' "$ch"
}

iw_is_usable() {
    local now out delta
    resolve_iw_binary || return 1
    now=$(now_epoch)
    case "$now" in ''|*[!0-9]* ) now=0 ;; esac
    delta=$((now - IW_LAST_CHECK))
    if [ -n "$IW_USABLE" ] && [ "$delta" -lt "$IW_CHECK_INTERVAL" ]; then
        [ "$IW_USABLE" -eq 1 ] && return 0 || return 1
    fi
    out=$($IW_BIN dev 2>&1 | awk 'NR==1 {print; exit}')
    IW_LAST_CHECK="$now"
    if printf '%s' "$out" | grep -qi 'Failed to connect to generic netlink'; then
        IW_USABLE=0
        return 1
    fi
    IW_USABLE=1
    return 0
}

infer_wifi_width_mhz() {
    local band="$1" width="$2" link_speed="$3" inferred_width="" width_source="" width_confidence=""
    local infer_width_flag="${ROUTER_INFER_WIDTH:-0}" infer_width_2g_flag="${ROUTER_INFER_WIDTH_2G:-0}" gpbin=""

    if [ -x /system/bin/getprop ]; then
        gpbin=/system/bin/getprop
    elif command -v getprop >/dev/null 2>&1; then
        gpbin=getprop
    fi

    if [ "$infer_width_flag" -ne 1 ] && [ -n "$gpbin" ]; then
        case "$($gpbin persist.kitsunping.router.infer_width 2>/dev/null || true)" in
            1|true|TRUE|yes|YES|on|ON) infer_width_flag=1 ;;
        esac
    fi

    if [ "$infer_width_2g_flag" -ne 1 ] && [ -n "$gpbin" ]; then
        case "$($gpbin persist.kitsunping.router.infer_width_2g 2>/dev/null || true)" in
            1|true|TRUE|yes|YES|on|ON) infer_width_2g_flag=1 ;;
        esac
    fi

    if [ -n "$width" ]; then
        printf '%s|%s|%s' "$width" "explicit" "high"
        return 0
    fi

    if [ "$infer_width_flag" -ne 1 ]; then
        printf '%s|%s|%s' "" "" ""
        return 0
    fi

    if ! printf '%s' "$link_speed" | grep -Eq '^[0-9]+([.][0-9]+)?$'; then
        case "$band" in
            2g)
                [ "$infer_width_2g_flag" -eq 1 ] || {
                    printf '%s|%s|%s' "" "" ""
                    return 0
                }
                # Conservative fallback when drivers omit both width and rate.
                printf '%s|%s|%s' "20" "inferred" "low"
                return 0
                ;;
            *)
                printf '%s|%s|%s' "" "" ""
                return 0
                ;;
        esac
    fi

    case "$band" in
        5g|6g)
            if awk "BEGIN{exit !($link_speed > 900)}"; then
                inferred_width="160"
                width_source="inferred"
                width_confidence="medium"
            elif awk "BEGIN{exit !($link_speed > 600)}"; then
                inferred_width="80"
                width_source="inferred"
                width_confidence="low"
            fi
            ;;
        2g)
            # Optional heuristic for 2.4GHz where drivers often omit channel width.
            # Conservative mapping:
            # - >=120 Mbps likely 40MHz
            # - otherwise assume 20MHz
            [ "$infer_width_2g_flag" -eq 1 ] || {
                printf '%s|%s|%s' "" "" ""
                return 0
            }
            if awk "BEGIN{exit !($link_speed >= 120)}"; then
                inferred_width="40"
            else
                inferred_width="20"
            fi
            width_source="inferred"
            width_confidence="low"
            ;;
        *)
            ;;
    esac

    printf '%s|%s|%s' "$inferred_width" "$width_source" "$width_confidence"
}

parse_iw_link_info_text() {
    local out="$1" bssid ssid freq signal rx_rate tx_rate link_speed caps band chan width width_source width_confidence width_guess wifi_standard kv
    if [ -z "$out" ]; then
        out=$(cat 2>/dev/null)
    fi
    [ -z "$out" ] && return 1
    if printf '%s' "$out" | grep -qi 'Not connected'; then
        return 1
    fi

    bssid=$(printf '%s' "$out" | awk '/Connected to/ {print $3; exit}')
    ssid=$(printf '%s' "$out" | awk -F': ' '/SSID:/ {print $2; exit}')
    freq=$(printf '%s' "$out" | awk '/freq:/ {print $2; exit}')
    signal=$(printf '%s' "$out" | awk '/signal:/ {print $2; exit}')
    rx_rate=$(printf '%s' "$out" | awk -F': ' '/rx bitrate:/ {print $2; exit}')
    tx_rate=$(printf '%s' "$out" | awk -F': ' '/tx bitrate:/ {print $2; exit}')
    caps=$(printf '%s' "$out" | awk -F': ' '/bss flags:/ {print $2; exit}')
    width=$(printf '%s' "$out" | grep -Eo 'width:[[:space:]]*[0-9]+' | awk '{print $2; exit}')
    if [ -z "$width" ]; then
        width=$(printf '%s' "$out" | awk '/bitrate:/ {for (i=1;i<=NF;i++) if ($i ~ /MHz/) {gsub(/[^0-9]/, "", $i); if ($i!="") {print $i; exit}}}')
    fi

    # Derive wifi_standard from bitrate modulation: EHT→be, HE→ax, VHT→ac, HT→n
    wifi_standard=""
    if printf '%s\n%s' "$rx_rate" "$tx_rate" | grep -qi 'EHT-MCS'; then
        wifi_standard="be"
    elif printf '%s\n%s' "$rx_rate" "$tx_rate" | grep -qi 'HE-MCS'; then
        wifi_standard="ax"
    elif printf '%s\n%s' "$rx_rate" "$tx_rate" | grep -qi 'VHT-MCS'; then
        wifi_standard="ac"
    elif printf '%s\n%s' "$rx_rate" "$tx_rate" | grep -qi 'HT-MCS\|MCS [0-9]'; then
        wifi_standard="n"
    fi

    freq=$(normalize_freq_mhz "$freq")
    signal=$(printf '%s' "$signal" | awk '{gsub(/[^0-9-]/, ""); print}')
    rx_rate=$(printf '%s' "$rx_rate" | awk '{print $1; exit}')
    tx_rate=$(printf '%s' "$tx_rate" | awk '{print $1; exit}')
    caps=$(normalize_pipe_list "$caps")
    ssid=$(sanitize_kv_value "$ssid")

    if printf '%s' "$rx_rate" | grep -Eq '^[0-9]+([.][0-9]+)?$' && printf '%s' "$tx_rate" | grep -Eq '^[0-9]+([.][0-9]+)?$'; then
        link_speed=$(awk -v rx="$rx_rate" -v tx="$tx_rate" 'BEGIN{if(rx>tx) printf "%.1f", rx; else printf "%.1f", tx}')
    elif printf '%s' "$rx_rate" | grep -Eq '^[0-9]+([.][0-9]+)?$'; then
        link_speed="$rx_rate"
    elif printf '%s' "$tx_rate" | grep -Eq '^[0-9]+([.][0-9]+)?$'; then
        link_speed="$tx_rate"
    else
        link_speed=""
    fi

    band=""
    chan=""
    if [ -n "$freq" ]; then
        band=$(derive_band_from_freq "$freq")
        chan=$(channel_from_freq "$freq")
    fi

    width_guess=$(infer_wifi_width_mhz "$band" "$width" "$link_speed")
    width=$(printf '%s' "$width_guess" | awk -F'|' '{print $1}')
    width_source=$(printf '%s' "$width_guess" | awk -F'|' '{print $2}')
    width_confidence=$(printf '%s' "$width_guess" | awk -F'|' '{print $3}')

    kv=""
    [ -n "$bssid" ] && kv="$kv bssid=$bssid"
    [ -n "$ssid" ] && kv="$kv ssid=$ssid"
    [ -n "$freq" ] && kv="$kv freq=$freq"
    [ -n "$band" ] && kv="$kv band=$band"
    [ -n "$chan" ] && kv="$kv chan=$chan"
    [ -n "$signal" ] && kv="$kv signal_dbm=$signal"
    [ -n "$width" ] && kv="$kv width=$width"
    [ -n "$width_source" ] && kv="$kv width_source=$width_source"
    [ -n "$width_confidence" ] && kv="$kv width_confidence=$width_confidence"
    [ -n "$link_speed" ] && kv="$kv link_speed=$link_speed"
    [ -n "$rx_rate" ] && kv="$kv rx_rate=$rx_rate"
    [ -n "$tx_rate" ] && kv="$kv tx_rate=$tx_rate"
    [ -n "$caps" ] && kv="$kv caps=$caps"
    [ -n "$wifi_standard" ] && kv="$kv wifi_standard=$wifi_standard"

    printf '%s' "${kv# }"
}

parse_iw_link_info() {
    local wifi_iface="$1" out
    [ -z "$wifi_iface" ] && return 1
    resolve_iw_binary || return 1
    out=$($IW_BIN dev "$wifi_iface" link 2>/dev/null)
    if [ "${ROUTER_DEBUG:-0}" = "1" ]; then
        WIFI_RAW_IW_OUT="$out"
    fi
    parse_iw_link_info_text "$out"
}

parse_dumpsys_wifi_info_text() {
    local out="$1" bssid ssid freq caps link_speed band chan width width_source width_confidence width_guess wifi_standard wifi_std_raw kv
    if [ -z "$out" ]; then
        out=$(cat 2>/dev/null)
    fi
    [ -z "$out" ] && return 1

    bssid=$(printf '%s\n' "$out" | grep -Eio '([0-9a-f]{2}:){5}[0-9a-f]{2}' | head -n1 | tr 'A-F' 'a-f')
    ssid=$(printf '%s\n' "$out" | sed -nE 's/.*(SSID:|SSID=|ssid=)[[:space:]]*"?([^",]+)"?.*/\2/p' | head -n1)
    freq=$(printf '%s\n' "$out" | sed -nE 's/.*(freq|frequency)[=:][[:space:]]*([0-9]+(\.[0-9]+)?).*/\2/p' | head -n1)
    link_speed=$(printf '%s\n' "$out" | sed -nE 's/.*(linkSpeed|link speed)[=:][[:space:]]*([0-9]+(\.[0-9]+)?).*/\2/p' | head -n1)
    width=$(printf '%s\n' "$out" | sed -nE 's/.*(channelWidth|channel width)[=:][[:space:]]*([0-9]+).*/\2/p' | head -n1)

    caps=$(printf '%s' "$out" | awk '
        /\[.*\]/ {
            s=$0
            if (s ~ /capab|Capabilities|capability|capabilities/ || s ~ /\[HT|\[VHT|\[HE|\[ESS|\[WPA/) {
                sub(/^[^\[]*/, "", s)
                gsub(/\[/, "", s)
                gsub(/\]/, " ", s)
                gsub(/[[:space:]]+/, " ", s)
                gsub(/^ | $/, "", s)
                print s
                exit
            }
        }
    ')

    freq=$(normalize_freq_mhz "$freq")
    caps=$(normalize_pipe_list "$caps")
    ssid=$(sanitize_kv_value "$ssid")

    band=""
    chan=""
    if [ -n "$freq" ]; then
        band=$(derive_band_from_freq "$freq")
        chan=$(channel_from_freq "$freq")
    fi

    width_guess=$(infer_wifi_width_mhz "$band" "$width" "$link_speed")
    width=$(printf '%s' "$width_guess" | awk -F'|' '{print $1}')
    width_source=$(printf '%s' "$width_guess" | awk -F'|' '{print $2}')
    width_confidence=$(printf '%s' "$width_guess" | awk -F'|' '{print $3}')

    kv=""
    [ -n "$bssid" ] && kv="$kv bssid=$bssid"
    [ -n "$ssid" ] && kv="$kv ssid=$ssid"
    [ -n "$freq" ] && kv="$kv freq=$freq"
    [ -n "$band" ] && kv="$kv band=$band"
    [ -n "$chan" ] && kv="$kv chan=$chan"
    [ -n "$link_speed" ] && kv="$kv link_speed=$link_speed"
    [ -n "$width" ] && kv="$kv width=$width"
    [ -n "$width_source" ] && kv="$kv width_source=$width_source"
    [ -n "$width_confidence" ] && kv="$kv width_confidence=$width_confidence"
    [ -n "$caps" ] && kv="$kv caps=$caps"
    [ -n "$wifi_standard" ] && kv="$kv wifi_standard=$wifi_standard"

    printf '%s' "${kv# }"
}

parse_dumpsys_wifi_info() {
    local out
    command_exists dumpsys || return 1
    out=$(dumpsys wifi 2>/dev/null)
    if [ "${ROUTER_DEBUG:-0}" = "1" ]; then
        WIFI_RAW_DUMPSYS_OUT="$out"
    fi
    parse_dumpsys_wifi_info_text "$out"
}

parse_ip_neigh_wifi_info() {
    local wifi_iface="$1" gw mac kv
    [ -z "$wifi_iface" ] && return 1
    [ -z "${IP_BIN:-}" ] && return 1

    gw=$("$IP_BIN" route show default 2>/dev/null | awk -v dev="$wifi_iface" '$0 ~ ("dev " dev) {for (i=1;i<=NF;i++) if ($i=="via") {print $(i+1); exit}}')
    [ -z "$gw" ] && return 1

    mac=$("$IP_BIN" neigh show "$gw" dev "$wifi_iface" 2>/dev/null | awk '{print $5; exit}')
    if ! printf '%s' "$mac" | grep -Eqi '^([0-9a-f]{2}:){5}[0-9a-f]{2}$'; then
        return 1
    fi

    kv="bssid=$(printf '%s' "$mac" | tr 'A-F' 'a-f')"
    printf '%s' "$kv"
}

wifi_cache_write() {
    local cache_file="${WIFI_INFO_CACHE_FILE}" new_val="$1" cur_val=""
    [ -z "$new_val" ] && return 1
    [ -f "$cache_file" ] && cur_val=$(cat "$cache_file" 2>/dev/null | tr -d '\r\n')
    [ "$cur_val" = "$new_val" ] && return 0
    if command_exists atomic_write; then
        printf '%s\n' "$new_val" | atomic_write "$cache_file"
    else
        printf '%s\n' "$new_val" > "$cache_file" 2>/dev/null
    fi
}

# Get extended Wi-Fi info with caching
# Usage: get_wifi_extended_info [IFACE]
# Output: key=value list (caps uses value=a|b)
get_wifi_extended_info() {
    local wifi_iface="${1:-${WIFI_IFACE:-}}" info=""

    WIFI_INFO_SOURCE=""

    info=$(get_native_wifi_extended_info "$wifi_iface" 2>/dev/null || true)
    if [ -n "$info" ]; then
        command -v runtime_profiler_snapshot_hit >/dev/null 2>&1 && runtime_profiler_snapshot_hit
        WIFI_INFO_SOURCE="kitsunpingd"
        # iw_is_usable and parse_iw_link_info each invoke iw once before
        # parsing. The later dumpsys/ip-neigh fallbacks are conditional, so
        # they are intentionally not represented as avoided work here.
        if resolve_iw_binary; then
            kitsunpingd_metrics_record "wifi_extended_info" 0 2 0 1
        fi
    else
        command -v runtime_profiler_snapshot_miss >/dev/null 2>&1 && runtime_profiler_snapshot_miss
        command -v runtime_profiler_fallback >/dev/null 2>&1 && runtime_profiler_fallback
    fi

    if [ -z "$info" ] && iw_is_usable; then
        info=$(parse_iw_link_info "$wifi_iface")
        [ -n "$info" ] && WIFI_INFO_SOURCE="iw"
    fi

    if [ -z "$info" ]; then
        info=$(parse_dumpsys_wifi_info)
        [ -n "$info" ] && WIFI_INFO_SOURCE="dumpsys"
    fi

    if [ -z "$info" ]; then
        info=$(parse_ip_neigh_wifi_info "$wifi_iface")
        [ -n "$info" ] && WIFI_INFO_SOURCE="ip-neigh"
    fi

    [ -n "$info" ] && wifi_cache_write "$info"
    printf '%s' "$info"
}

# Attempt to detect router vendor from BSSID OUI

detect_router_vendor() {
    local bssid="$1" oui="" bssid_lc o1 o2 o3

    case "$bssid" in
        [0-9a-fA-F][0-9a-fA-F]:[0-9a-fA-F][0-9a-fA-F]:[0-9a-fA-F][0-9a-fA-F]:*) ;;
        *) printf '%s' "unknown"; return 0 ;;
    esac

    bssid_lc=$(printf '%s' "$bssid" | tr '[:upper:]' '[:lower:]')
    old_ifs="$IFS"
    IFS=:
    set -- $bssid_lc
    IFS="$old_ifs"
    o1="$1"
    o2="$2"
    o3="$3"
    oui="${o1}:${o2}:${o3}"

    case "$oui" in
        00:26:75|28:e3:1f|e8:94:f6) printf '%s' "gl-inet" ;;
        b4:fb:e4) printf '%s' "asus" ;;
        *) printf '%s' "unknown" ;;
    esac
}


# | State       | Description (for calibration / metrics)                         |
# | ------------ | ------------------------------------------------------------------ |
# | FULL_OK      | Ping target usable (with RTT stats) +  more a 1 DNS usable also |
# | DNS_ONLY_OK  | Ping target not usable, but at least 1 DNS is usable            |
# | PING_ONLY_OK | Ping target usable, but DNS not usable                             |
# | UNUSABLE     | Nothing is usable for metrics (no RTT stats)                    |
# test_ping_target
# Divide 3 concepts (A/B/C) into a single clear decision.
#
# A) Reachability: Is there an ICMP response (or at least some response output)?
# B) Metric capability: Does the output include statistics (rtt min/avg/max...)?
# C) Usability for calibration: depends on B, NOT on A.
#
# Return codes:
# 0 →  for metrics (C=true)
# 1 → responds but without metrics (A=true, B=false, C=false)
# 2 → no response / error (A=false, B=false, C=false)
#
# Side effects:
# - PROBE_LAST_OUTPUT  with the complete output of the ping (to parse avg/jitter/loss if needed)
test_ping_target() {
    local target="$1" out rc count timeout min_ok replies

    PROBE_LAST_OUTPUT=""
    PROBE_RTT_MS="9999"
    PROBE_LOSS_PCT="100"

    [ -z "$target" ] && return $PING_NO_RESP
    [ -z "${PING_BIN:-}" ] && return $PING_NO_RESP
    [ ! -x "$PING_BIN" ] && return $PING_NO_RESP

    count="${PING_COUNT:-3}"
    timeout="${PING_TIMEOUT:-2}"
    min_ok="${MIN_OK_REPLIES:-2}"

    case "$count" in ''|*[!0-9]* ) count=3;; esac
    case "$timeout" in ''|*[!0-9]* ) timeout=2;; esac
    case "$min_ok" in ''|*[!0-9]* ) min_ok=2;; esac
    [ "$count" -lt 1 ] && count=3
    [ "$timeout" -lt 1 ] && timeout=2
    [ "$min_ok" -lt 1 ] && min_ok=1
    [ "$min_ok" -gt "$count" ] && min_ok="$count"

    out=$("$PING_BIN" -c "$count" -W "$timeout" "$target" 2>&1)
    rc=$?
    PROBE_LAST_OUTPUT="$out"

    # Parse replies received from summary when available; fallback to counting reply lines.
    replies=$(echo "$out" | awk '
        /packets transmitted|paquetes transmitidos/ {
            for (i=1; i<=NF; i++) {
                if ($i ~ /^received,?$/ || $i ~ /^recibidos,?$/) {
                    if ($(i-1) ~ /^[0-9]+$/) { print $(i-1); exit }
                    if ($(i-2) ~ /^[0-9]+$/) { print $(i-2); exit }
                }
            }
        }
    ')
    if [ -z "$replies" ]; then
        replies=$(echo "$out" | grep -Eci '(bytes from|icmp_seq=|ttl=|time=)')
    fi
    case "$replies" in ''|*[!0-9]* ) replies=0;; esac

    # Parse packet loss percent
    PROBE_LOSS_PCT=$(echo "$out" | awk '
        /packet loss|perdida|p[eé]rdida/ {
            for (i=1; i<=NF; i++) {
                if ($i ~ /^[0-9]+(\.[0-9]+)?%$/) {
                    gsub(/%/, "", $i)
                    print $i
                    found=1
                    exit
                }
                # Locale guard: allow comma decimals like 0,5%
                if ($i ~ /^[0-9]+(,[0-9]+)?%$/) {
                    gsub(/,/, ".", $i)
                    gsub(/%/, "", $i)
                    print $i
                    found=1
                    exit
                }
            }
        }
        END { if (!found) print "100" }
    ' | awk '{gsub(/[^0-9.]/, ""); print}')
    [ -z "$PROBE_LOSS_PCT" ] && PROBE_LOSS_PCT="100"

    # Parse avg RTT (ms) from stats line
    PROBE_RTT_MS=$(echo "$out" | awk -F'=' '
        /rtt min\/avg\/max\/mdev/ || /round-trip min\/avg\/max/ || /min\/avg\/max\/stddev/ {
            if (NF < 2) next
            s=$2
            gsub(/^[ \t]+/, "", s)
            split(s, a, "/")
            r=a[2]
            gsub(/,/, ".", r)
            gsub(/[^0-9.]/, "", r)
            if (r != "") { print r; exit }
        }
    ')
    [ -z "$PROBE_RTT_MS" ] && PROBE_RTT_MS="9999"

    # B) Metric capability + quality gate: require enough replies.
    # Usabilidad (C) depende de B, no de A.
    if echo "$out" | grep -Eqi '(rtt min/avg/max|round-trip min/avg/max|min/avg/max/stddev)' && \
       [ "$replies" -ge "$min_ok" ]; then
        return $PING_USABLE
    fi

    # A) Reachability: any reply counts, even if no stats or not enough replies.
    if [ "$replies" -ge 1 ] || [ $rc -eq 0 ]; then
        return $PING_RESPONDS
    fi

    return $PING_NO_RESP
}

test_dns_ip() {
    local dns1="$1" dns2="$2" ping_ip="$3"
    local dns_usable=0 ping_usable=0

    # DNS servers: only count if usable for metrics (C depends on B)
    if [ -n "$dns1" ]; then
        test_ping_target "$dns1"
        case $? in
            0) dns_usable=$((dns_usable + 1)) ;;
            1) : ;; # reachability without metrics → not useful for calibration
            2) : ;;
        esac
    fi

    if [ -n "$dns2" ]; then
        test_ping_target "$dns2"
        case $? in
            0) dns_usable=$((dns_usable + 1)) ;;
            1) : ;;
            2) : ;;
        esac
    fi

    if [ -n "$ping_ip" ]; then
        test_ping_target "$ping_ip"
        [ $? -eq 0 ] && ping_usable=1
    fi

    # Determine overall status
    if [ $ping_usable -eq 1 ] && [ $dns_usable -ge 1 ]; then
        return 0  # FULL_OK
    elif [ $ping_usable -eq 0 ] && [ $dns_usable -ge 1 ]; then
        return 2  # DNS_ONLY_OK
    elif [ $ping_usable -eq 1 ] && [ $dns_usable -eq 0 ]; then
        return 3  # PING_ONLY_OK
    else
        return 1  # UNUSABLE
    fi
}