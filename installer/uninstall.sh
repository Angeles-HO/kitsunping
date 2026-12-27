#!/system/bin/sh
# =============================================================================
# Kitsunping uninstall script.
# Magisk, KernelSU and APatch run it without MODPATH/MODID/NVBASE, and remove
# the module directory themselves afterwards. It may run during post-fs-data,
# so use resetprop only: setprop would deadlock the boot.
# =============================================================================
MODPATH="${MODPATH:-${0%/*}}"

command -v resetprop >/dev/null 2>&1 || exit 0

# Restore the persistent values captured at first install. Other properties are
# rebuilt by the system on reboot, and replaying runtime ones such as
# sys.boot_completed would break the boot.
backup_file="$MODPATH/configs/kitsuneping_original_backup.conf"
if [ -s "$backup_file" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            persist.*=?*) resetprop -p "${line%%=*}" "${line#*=}" >/dev/null 2>&1 ;;
        esac
    done < "$backup_file"
fi

# Put back the Private DNS the module replaced. The settings service only exists
# after boot, so the values are read now and restored later.
dns_applied="$(resetprop persist.kitsunping.dns_applied 2>/dev/null)"
if [ -n "$dns_applied" ]; then
    dns_original="$(resetprop persist.kitsunping.dns_original 2>/dev/null)"
    (
        until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 5; done
        sleep 10
        [ "$(settings get global private_dns_specifier)" = "$dns_applied" ] || exit 0
        for pair in "private_dns_specifier=${dns_original#*|}" "private_dns_mode=${dns_original%%|*}"; do
            if [ -n "${pair#*=}" ]; then
                settings put global "${pair%%=*}" "${pair#*=}"
            else
                settings delete global "${pair%%=*}"
            fi
        done
    ) >/dev/null 2>&1 &
fi

# Delete every property owned by the module, including persisted ones.
resetprop -p 2>/dev/null |
    awk -F'[][]' '$2 ~ /^(persist\.)?kitsun/ { print $2 }' |
    while IFS= read -r prop; do
        resetprop -p --delete "$prop" >/dev/null 2>&1
    done

exit 0
