#!/system/bin/sh
# Profiles write different sets of kernel values. Without a common starting
# point, whatever the previous profile changed stays behind. The baseline is the
# state after boot, before any profile: switching first puts back every value
# the new profile does not set itself.

# Network paths written by a profile script. Nothing outside net/ is restored:
# vm.dirty_ratio reads 0 when Android drives writeback through dirty_bytes, and
# writing that 0 back stalls the whole device.
profile_sysctl_paths() {
    sed -n 's#^[^|\#]*|[[:space:]]*\(/proc/sys/net/[^|[:space:]]*\)[[:space:]]*|.*#\1#p' "$@" 2>/dev/null
}

# save_profile_baseline <module dir>; taken once per boot.
save_profile_baseline() {
    local mod="$1" out path value boot
    out="$mod/cache/sysctl.baseline"
    read -r boot < /proc/sys/kernel/random/boot_id || boot=unknown

    [ -f "$out" ] && read -r value < "$out" && [ "$value" = "#$boot" ] && return 0

    mkdir -p "$mod/cache" 2>/dev/null
    {
        printf '#%s\n' "$boot"
        for path in $(profile_sysctl_paths "$mod"/net_profiles/*_profile.sh | sort -u); do
            # Not "read": numeric /proc/sys files only answer the first read,
            # and mksh reads one byte at a time, so 512 comes back as 5.
            value="$(cat "$path" 2>/dev/null)"
            # An "&&" list here would fail the whole block on an empty last file.
            if [ -n "$value" ]; then printf '%s|%s\n' "$value" "$path"; fi
        done
    } > "$out.tmp.$$" && mv "$out.tmp.$$" "$out"
}

# restore_profile_baseline <module dir> <profile script about to run>
restore_profile_baseline() {
    local out="$1/cache/sysctl.baseline" keep path value current
    [ -f "$out" ] || return 0

    keep=" $(profile_sysctl_paths "$2" | tr '\n' ' ') "
    while IFS='|' read -r value path; do
        case "$path" in ''|/proc/sys/vm/*) continue ;; esac
        case "$keep" in *" $path "*) continue ;; esac
        current="$(cat "$path" 2>/dev/null)"
        [ "$current" = "$value" ] && continue
        { printf '%s\n' "$value" > "$path"; } 2>/dev/null
    done < "$out"
}

# Android rewrites the TCP buffer sizes whenever the default network changes, so
# the applied profile's values are remembered and put back.
save_profile_targets() {
    local mod="$1" path
    [ -d "$mod/cache" ] || return 0
    for path in ${KP_TARGET_PATHS:-/proc/sys/net/ipv4/tcp_rmem /proc/sys/net/ipv4/tcp_wmem}; do
        [ -r "$path" ] && printf '%s|%s\n' "$(cat "$path")" "$path"
    done > "$mod/cache/profile.tcp"
}

enforce_profile_targets() {
    local file="$1/cache/profile.tcp" value path
    [ -f "$file" ] || return 0
    while IFS='|' read -r value path; do
        [ -n "$value" ] && [ -w "$path" ] || continue
        [ "$(cat "$path")" = "$value" ] || echo "$value" > "$path"
    done < "$file"
}
