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

# Delete every property owned by the module, including persisted ones.
resetprop -p 2>/dev/null |
    awk -F'[][]' '$2 ~ /^(persist\.)?kitsun/ { print $2 }' |
    while IFS= read -r prop; do
        resetprop -p --delete "$prop" >/dev/null 2>&1
    done

exit 0
