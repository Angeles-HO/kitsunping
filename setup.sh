#!/system/bin/sh
# SORRY FOR MUCH Logs AND COMMENTS, IT'S FOR DEBUGGING AND MAINTENANCE PURPOSES, im trying to make it easy to understand
# --- Global Vars ---
INSTALL_START_TIME=$(date +%s)
SKIPMOUNT=false          # Default for Magisk installer
AUTOMOUNT=true           # Automatic mounting
DEBUG=true               # Show logs in file (future)
POSTFSDATA=true          # Execute early_start service (post-fs-data.sh)
LATESTARTSERVICE=true    # Execute late_start service (service.sh)
CLEANSERVICE=true        # Clean previous files if they exist
PROPFILE=true            # Load system.prop

# --- Metadata ---
dte=$(date)
improviserr="@Angeles_ho"
VER_KAPP="v2.1.0"

# --- Complements ---
complemento_kitsutils="addon/functions/utils/Kitsutils.sh"
complemento_debug="addon/functions/debug/shared_errors.sh"

# --- Path normalization ---
# setup.sh is typically sourced by Magisk's update-binary. In that context:
# - $MODPATH is expected to be set by the installer
# - $NEWMODPATH may be unset depending on installer implementation
# If NEWMODPATH/MODPATH are empty, sourcing "$NEWMODPATH/..." becomes "/addon/..." and fails.
if [ -z "${NEWMODPATH:-}" ]; then
    NEWMODPATH="${MODPATH:-}"
fi

# If executed manually (not via Magisk), try to infer module root from this script path.
if [ -z "${NEWMODPATH:-}" ]; then
    _self="$0"
    case "$_self" in
        /*) : ;;
        *) _self="$PWD/$_self" ;;
    esac
    if command -v readlink >/dev/null 2>&1; then
        _self=$(readlink -f "$_self" 2>/dev/null || echo "$_self")
    fi
    NEWMODPATH="${_self%/*}"
fi

# Keep MODPATH consistent when running outside Magisk.
if [ -z "${MODPATH:-}" ]; then
    MODPATH="$NEWMODPATH"
fi

# Ensure runtime directories exist even when ZIP packaging omits empty folders.
mkdir -p "$NEWMODPATH/bin" "$NEWMODPATH/cache" "$NEWMODPATH/logs" 2>/dev/null || true
[ -f "$NEWMODPATH/bin/kitsunpingd" ] && chmod 0755 "$NEWMODPATH/bin/kitsunpingd" 2>/dev/null || true

# Load base utilities and permissions
. "$NEWMODPATH/$complemento_kitsutils"
set_permissions
set_permissions_module "$NEWMODPATH" "/sdcard/kitsuneping_install_log.txt"

# Verification and loading of complements
verify_complemento "$complemento_kitsutils"
verify_complemento "$complemento_debug"

divider="══════════════════════════════════════════════════"

# Legacy fix: if base backup exists but is empty (tracked placeholder from old builds),
# repopulate it from the oldest non-empty timestamped snapshot.
repair_base_backup_if_empty() {
    base_backup_file="$1"
    base_backup_dir="${base_backup_file%/*}"
    donor_backup=""

    [ -f "$base_backup_file" ] || return 0
    [ -s "$base_backup_file" ] && return 0

    for candidate_backup in "$base_backup_dir"/kitsuneping_original_backup_*.conf; do
        [ -f "$candidate_backup" ] || continue
        [ -s "$candidate_backup" ] || continue
        donor_backup="$candidate_backup"
        break
    done

    if [ -z "$donor_backup" ]; then
        log_warning "Base backup is empty and no snapshot is available to repair it"
        return 0
    fi

    if cp -f "$donor_backup" "$base_backup_file" 2>/dev/null; then
        chmod 0644 "$base_backup_file" 2>/dev/null || true
        log_info "Repaired empty base backup from snapshot: $donor_backup"
    else
        log_warning "Failed to repair empty base backup from: $donor_backup"
    fi
}

# Updates are unpacked into an empty directory, and only recovery runs
# update-binary. Carry the first-install backup over from the active module.
restore_previous_backups() {
    module_id="${MODID:-Kitsunping}"
    old_configs="/data/adb/modules/$module_id/configs"
    [ "$old_configs" = "$NEWMODPATH/configs" ] && return 0

    for old_backup in "$old_configs"/kitsuneping_original_backup*.conf; do
        [ -s "$old_backup" ] || continue
        mkdir -p "$NEWMODPATH/configs"
        cp -f "$old_backup" "$NEWMODPATH/configs/" 2>/dev/null ||
            log_warning "Could not keep previous backup: $old_backup"
    done
}

# Initial backup (only once)
log_info "Creating backup of original settings..."
restore_previous_backups
backup_base_file="$NEWMODPATH/configs/kitsuneping_original_backup.conf"
repair_base_backup_if_empty "$backup_base_file"
backup_base_preexisting=0
[ -f "$backup_base_file" ] && backup_base_preexisting=1

if create_backup; then
    backup_created_path="${BACKUP_FILE:-$backup_base_file}"
    if [ "$backup_base_preexisting" -eq 1 ]; then
        log_info "Backup base already existed"
        log_info "  new snapshot saved at $backup_created_path"
    else
        log_info "Backup created at $backup_created_path"
    fi
else
    log_warning "Backup could not be created"
fi

module_prop_file="$NEWMODPATH/module.prop"
MODULE_ID_SHOW="${MODID:-}"
[ -z "$MODULE_ID_SHOW" ] && MODULE_ID_SHOW="$(grep -m1 '^id=' "$module_prop_file" 2>/dev/null | cut -d= -f2-)"
[ -z "$MODULE_ID_SHOW" ] && MODULE_ID_SHOW="Kitsunping"

MODULE_VERSION_SHOW="${MODVERS:-${MODVER:-}}"
[ -z "$MODULE_VERSION_SHOW" ] && MODULE_VERSION_SHOW="$(grep -m1 '^version=' "$module_prop_file" 2>/dev/null | cut -d= -f2-)"
[ -z "$MODULE_VERSION_SHOW" ] && MODULE_VERSION_SHOW="unknown"

# KernelSU and APatch also expose MAGISK_VER_CODE, so check them first.
if [ "${KSU:-false}" = "true" ]; then
    ROOT_MANAGER="KernelSU (${KSU_VER_CODE:-?})"
elif [ "${APATCH:-false}" = "true" ]; then
    ROOT_MANAGER="APatch (${APATCH_VER_CODE:-?})"
else
    ROOT_MANAGER="Magisk (${MAGISK_VER_CODE:-?})"
fi

# --- Installation info ---
echo "${divider}"
echo "❖ Information"
echo "${divider}"
echo "Date      : ${dte}"
echo "Improviser: ${improviserr}"
echo "Module    : ${MODULE_ID_SHOW}"
echo "Version   : ${MODULE_VERSION_SHOW}"
echo "Root      : ${ROOT_MANAGER}"
echo "${divider}"
echo "❖ Device Info"
echo "${divider}"
echo "DEVICE          = $(prop_or_default ro.product.model "N/A")"
echo "BRAND           = $(prop_or_default ro.product.system.brand "N/A")"
echo "MODEL           = $(prop_or_default ro.build.product "N/A")"
echo "KERNEL          = $(uname -r)"
echo "GPU INFO        = $(prop_or_default ro.hardware.egl "N/A")"
echo "CPU INFO        = $(prop_or_default ro.hardware "N/A")"
echo "PROCESSOR BRAND = $(prop_or_default ro.board.platform "N/A")"
echo "CPU ARCH        = $(prop_or_default ro.product.cpu.abi "N/A")"
# Detect RAM and delegate to Kitsutils.sh (function persisted there)
detect_and_write_ram_props "$NEWMODPATH" >/dev/null 2>&1 || true
# Report RAM info from the written system.prop (fallback to free output)
RAM_INFO=$(grep -m1 '^persist.kitsunping.ram.size=' "$NEWMODPATH/system.prop" 2>/dev/null | cut -d= -f2)
[ -z "$RAM_INFO" ] && RAM_INFO="$(free -m 2>/dev/null | awk '/^Mem:/{print $2}')MB"
[ -z "$RAM_INFO" ] && RAM_INFO="$(awk '/MemTotal:/{print int($2/1024)"MB"; exit}' /proc/meminfo 2>/dev/null)"
[ -z "$RAM_INFO" ] && RAM_INFO="unknown"
RAM_CLASS=$(grep -m1 '^persist.kitsunping.ram.class=' "$NEWMODPATH/system.prop" 2>/dev/null | cut -d= -f2 || echo "unknown")
echo "RAM INFO        = ${RAM_INFO} (class: ${RAM_CLASS})"
echo "ANDROID VERSION = $(prop_or_default ro.build.version.release "N/A")"
echo "${divider}"
echo "❖ Contact:"
echo "${divider}"
echo "Github      : https://github.com/Angeles-HO"
echo "${divider}"
echo "❖ Installation in progress..."
echo "${divider}"

# --- Finalization ---
progress_bar
INSTALL_END_TIME=$(date +%s) 
INSTALL_DURATION=$((INSTALL_END_TIME - INSTALL_START_TIME))
echo "${divider}"
echo "❖ Installation completed in ${INSTALL_DURATION} seconds."
echo "${divider}"
if [ "${BOOTMODE:-false}" = "true" ]; then
    echo "Want to install KitsunApp? (better administration and control for apps)"
    echo "https://github.com/Angeles-HO/KitsunpingApp/releases/download/${VER_KAPP}/app-release.apk"
fi
