#!/system/bin/sh
# Wakes the daemon when an app with a profile comes to or leaves the foreground,
# instead of waiting for its next cycle. Usage: fg_watcher.sh <daemon pid>
SCRIPT_DIR="${0%/*}"
MODDIR="${MODDIR:-${SCRIPT_DIR%/network/app}}"
DAEMON_PID="${1:?daemon pid}"
QUIET_SEC="${FG_QUIET_SEC:-3}"
FIFO="$MODDIR/cache/fg_events.fifo"

rm -f "$FIFO"
mkfifo "$FIFO" || exit 1
# Android logs every change of resumed activity: "[user,package/activity,reason]".
logcat -b events -v raw -T 1 -s wm_set_resumed_activity > "$FIFO" 2>/dev/null &
LOGCAT_PID=$!
trap 'kill "$LOGCAT_PID" 2>/dev/null; rm -f "$FIFO"' EXIT
trap 'exit 0' TERM INT

was_mapped=0
while IFS= read -r line; do
    # Wait for the foreground to settle; only the last app counts.
    while IFS= read -r -t "$QUIET_SEC" more; do line="$more"; done

    pkg="${line#*,}"
    pkg="${pkg%%/*}"
    case "$pkg" in ''|\[*) continue ;; esac
    kill -0 "$DAEMON_PID" 2>/dev/null || break

    # Newer than any periodic reading; the target engine trusts it for a while.
    printf '%s %s\n' "$(date +%s)" "$pkg" > "$MODDIR/cache/target.fg.event"

    mapped=0
    grep -q "^[[:space:]]*${pkg}[[:space:]]*=" "$MODDIR/target.prop" 2>/dev/null && mapped=1
    [ "$mapped" -eq 1 ] || [ "$was_mapped" -eq 1 ] || continue
    was_mapped="$mapped"

    # Already stable for QUIET_SEC: tell the target engine so it acts at once.
    printf '%s' "$pkg" > "$MODDIR/cache/target.fg.candidate.pkg"
    printf '%s' "$(($(date +%s) - QUIET_SEC))" > "$MODDIR/cache/target.fg.candidate.ts"
    kill -USR2 "$DAEMON_PID" 2>/dev/null
done < "$FIFO"
