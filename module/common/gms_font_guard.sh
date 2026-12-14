#!/system/bin/sh
# HyperOS-AppleFont-Adapter — GMS Downloadable Fonts Compatibility Guard
#
# Shared POSIX/BusyBox helper sourced by customize.sh, service.sh, and action.sh.
# Keeps com.google.android.gms/.fonts.provider.FontsProvider enabled when
# companion iOS Emoji modules disable it on boot, preventing severe UI-thread
# stalls (onFontRetrievalFailed) in Gemini, Google App, and Material You apps,
# while leaving UpdateSchedulerService untouched so systemless iOS Emoji stays intact.

GMS_PKG="com.google.android.gms"
GMS_FONT_PROVIDER_CLASS="com.google.android.gms.fonts.provider.FontsProvider"
GMS_FONT_PROVIDER="${GMS_PKG}/${GMS_FONT_PROVIDER_CLASS}"

gms_guard_run_awk() {
    if [ -n "${GMS_GUARD_AWK_BIN:-}" ]; then
        "$GMS_GUARD_AWK_BIN" "$@"
        return $?
    fi
    for _bb in \
        /data/adb/ksu/bin/busybox \
        /data/adb/magisk/busybox \
        /data/adb/ap/bin/busybox; do
        if [ -x "$_bb" ]; then
            "$_bb" awk "$@"
            return $?
        fi
    done
    awk "$@"
}

gms_guard_pm() {
    if [ -n "${GMS_GUARD_PM_BIN:-}" ]; then
        "$GMS_GUARD_PM_BIN" "$@"
    else
        pm "$@"
    fi
}

gms_guard_dumpsys() {
    if [ -n "${GMS_GUARD_DUMPSYS_BIN:-}" ]; then
        "$GMS_GUARD_DUMPSYS_BIN" "$@"
    else
        dumpsys "$@"
    fi
}

gms_is_installed() {
    _pm_cmd="${GMS_GUARD_PM_BIN:-pm}"
    command -v "$_pm_cmd" >/dev/null 2>&1 || [ -x "$_pm_cmd" ] || return 1
    gms_guard_pm path "$GMS_PKG" >/dev/null 2>&1
}

# Print one Android user ID per line where GMS FontsProvider is in disabledComponents.
gms_list_disabled_provider_users() {
    _ds_cmd="${GMS_GUARD_DUMPSYS_BIN:-dumpsys}"
    command -v "$_ds_cmd" >/dev/null 2>&1 || [ -x "$_ds_cmd" ] || return 0
    gms_guard_dumpsys package "$GMS_PKG" 2>/dev/null | gms_guard_run_awk -v target="$GMS_FONT_PROVIDER_CLASS" '
/^[ \t]*User [0-9]+:/ {
    line = $0
    sub(/^[ \t]*User /, "", line)
    sub(/:.*/, "", line)
    cur_user = line
    in_disabled = 0
    next
}
/^[ \t]*disabledComponents:[ \t\r]*$/ {
    in_disabled = 1
    next
}
in_disabled {
    if (index($0, ":") > 0 || index($0, "=") > 0 || $0 ~ /^[ \t\r]*$/) {
        in_disabled = 0
        next
    }
    trimmed = $0
    sub(/^[ \t]+/, "", trimmed)
    sub(/[ \t\r]+$/, "", trimmed)
    if (trimmed == target && cur_user != "") {
        if (!seen[cur_user]++) {
            print cur_user
        }
    }
}
'
}

# List active sibling modules whose boot scripts reference & disable GMS FontsProvider.
gms_find_conflicting_modules() {
    _base="${GMS_GUARD_MODULES_DIR:-/data/adb/modules}"
    [ -d "$_base" ] || return 0
    for _mod in "$_base"/*; do
        [ -d "$_mod" ] || continue
        _name="$(basename "$_mod")"
        case "$_name" in
            HyperOS_AppleFont_Adapter) continue ;;
        esac
        [ -f "$_mod/disable" ] && continue
        [ -f "$_mod/remove" ] && continue
        for _script in "$_mod/service.sh" "$_mod/post-fs-data.sh"; do
            [ -f "$_script" ] || continue
            if grep -q "fonts\.provider\.FontsProvider" "$_script" 2>/dev/null && \
               grep -q "disable" "$_script" 2>/dev/null; then
                echo "$_name"
                break
            fi
        done
    done
}

# Re-enable GMS FontsProvider ONLY for users where it is currently disabled.
# Prints space-separated restored user IDs on stdout (empty if nothing needed repair).
gms_restore_fonts_provider() {
    _users="$(gms_list_disabled_provider_users)"
    [ -n "$_users" ] || return 0
    _restored=""
    for _uid in $_users; do
        if gms_guard_pm enable --user "$_uid" "$GMS_FONT_PROVIDER" >/dev/null 2>&1; then
            if [ -z "$_restored" ]; then
                _restored="$_uid"
            else
                _restored="$_restored $_uid"
            fi
        fi
    done
    [ -n "$_restored" ] && echo "$_restored"
    return 0
}
