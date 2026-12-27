#!/system/bin/sh
# Finds which of the tuned properties anything on this ROM refers to, once per
# build. Unreferenced ones are commented out of system.prop and skipped by the
# profiles. Disable with persist.kitsunping.prop_filter=0.

# kp_prop_is_read <module dir> <name>: true unless a finished scan missed it.
kp_prop_is_read() {
    local list="$1/cache/props.read"
    [ -f "$list" ] || return 0
    grep -qxF "$2" "$list"
}

# Names this module sets: system.prop entries and the profile resetprops.
kp_prop_candidates() {
    {
        sed -n 's/^\(#unread# \)\{0,1\}\([a-z][A-Za-z0-9_.]*\)=.*/\2/p' "$1/system.prop"
        sed -n 's/^[[:space:]]*apply_prop "\([^"]*\)".*/\1/p' "$1/addon/functions/utils/Kitsutils.sh"
    } 2>/dev/null | grep -v kitsun | sort -u
}

kp_unzip_dex() {
    local bb
    for bb in /data/adb/magisk/busybox /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox; do
        [ -x "$bb" ] && { "$bb" unzip -p "$1" 'classes*.dex'; return; }
    done
    unzip -p "$1" 'classes*.dex'
}

# Prints the names (read from file $1) found in native code or app bytecode.
kp_scan_rom() {
    local f
    find ${KP_SCAN_ROOTS:-/system /system_ext /vendor /product /odm /apex/*/} -xdev -type f \
        \( -name '*.so' -o -name '*.vdex' -o -name '*.odex' -o -name '*.rc' -o -path '*/bin/*' \) 2>/dev/null |
        tr '\n' '\0' | xargs -0 grep -ahoFf "$1" 2>/dev/null
    for f in $(find ${KP_SCAN_ROOTS:-/system /system_ext /vendor /product /apex/*/} -xdev -type f \
        \( -name '*.jar' -o -path '*/priv-app/*.apk' \) 2>/dev/null); do
        kp_unzip_dex "$f" 2>/dev/null | grep -aoFf "$1"
    done
}

# Comments out unread entries and restores ones a newer ROM does read.
kp_filter_system_prop() {
    local mod="$1" file="$1/system.prop" line key
    while IFS= read -r line || [ -n "$line" ]; do
        key="${line#\#unread\# }"
        case "$key" in
            \#*|*kitsun*|'') printf '%s\n' "$line" ;;
            *=*)
                if kp_prop_is_read "$mod" "${key%%=*}"; then
                    printf '%s\n' "$key"
                else
                    printf '#unread# %s\n' "$key"
                fi
                ;;
            *) printf '%s\n' "$line" ;;
        esac
    done < "$file" > "$file.tmp.$$" && chmod 0644 "$file.tmp.$$" && mv "$file.tmp.$$" "$file"
}

kp_prop_audit() {
    local mod="$1" out="$1/cache/props.read" pat="$1/cache/props.patterns" build first=""

    case "$(getprop persist.kitsunping.prop_filter)" in
        0|false|off) rm -f "$out"; kp_filter_system_prop "$mod"; return 0 ;;
    esac

    build="$(getprop ro.build.fingerprint)"
    [ -f "$out" ] && IFS= read -r first < "$out" && [ "$first" = "#$build" ] && return 0

    mkdir -p "$mod/cache" 2>/dev/null
    # The control name is certainly referenced: if it is missed, the scan failed.
    { kp_prop_candidates "$mod"; echo ro.build.fingerprint; } > "$pat"
    { printf '#%s\n' "$build"; kp_scan_rom "$pat" | sort -u; } > "$out.tmp.$$"
    rm -f "$pat"
    if ! grep -qxF ro.build.fingerprint "$out.tmp.$$"; then
        rm -f "$out.tmp.$$"
        return 1
    fi
    mv "$out.tmp.$$" "$out" && kp_filter_system_prop "$mod"
}

case "$0" in
    */prop_audit.sh) kp_prop_audit "${1:-${0%/addon/functions/prop_audit.sh}}" ;;
esac
