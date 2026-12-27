#!/system/bin/sh
get_cpu_arch() {
    local cpu_abi

    # Obtener la propiedad del sistema
    cpu_abi=$(getprop ro.product.cpu.abi 2>/dev/null)

    # Validar que se obtuvo el valor
    if [ -z "$cpu_abi" ]; then
        echo "Error: No se pudo obtener ro.product.cpu.abi" >&2
        return 1
    fi

    case "$cpu_abi" in
        *arm*|*aarch*)
            echo "arm"
            return 0
            ;;
        *x86*|*amd64*)
            echo "x86"
            return 0
            ;;
        *)
            echo "Error: Arquitectura no soportada: $cpu_abi" >&2
            return 2
            ;;
    esac
}

chooseport_legacy() {
    # Keycheck binary by someone755 @Github, idea para el código de Zappo @xda-developers
    [ "$1" ] && local delay=$1 || local delay=60
    local error=false
    local ARCH32=$(get_cpu_arch)

    while true; do
        timeout 0 "$MODPATH/addon/Volume-Key-Selector/tools/$ARCH32/keycheck"
        timeout $delay "$MODPATH/addon/Volume-Key-Selector/tools/$ARCH32/keycheck"
        local sel=$?

        if [ "$sel" -eq 42 ]; then
            return 0
        elif [ "$sel" -eq 41 ]; then
            return 1
        else
            if $error; then
                echo "[WARN] keycheck legacy failed repeatedly; fallback to default selection" >&2
                return 1
            else
                error=true
                echo "Try again!" >&2
            fi
        fi
    done
}

# Returns 0 = Vol+, 1 = Vol-, 2 = no key within <seconds>.
chooseport() {
    local delay="${1:-60}" now deadline rc

    now=$(date +%s)
    deadline=$((now + delay))
    : > "$TMPDIR/events"

    while [ "$now" -lt "$deadline" ]; do
        timeout $((deadline - now)) /system/bin/getevent -lqc 1 > "$TMPDIR/events" 2>&1
        rc=$?
        if grep -q 'KEY_VOLUMEUP *DOWN' "$TMPDIR/events"; then
            return 0
        elif grep -q 'KEY_VOLUMEDOWN *DOWN' "$TMPDIR/events"; then
            return 1
        fi
        # 124/143 = timeout expired; any other failure means getevent is unusable.
        case "$rc" in
            0|124|143) ;;
            *)
                echo "Trying keycheck method..." >&2
                export chooseport=chooseport_legacy
                export VKSEL=chooseport_legacy
                chooseport_legacy "$delay"
                return $?
                ;;
        esac
        now=$(date +%s)
    done
    return 2
}

VKSEL=chooseport
