#!/system/bin/sh
# HyperOS-AppleFont-Adapter — Boot Service (GMS FontsProvider Compatibility Guard)
#
# Companion iOS Emoji modules (e.g. Magisk-iOS-Emoji) commonly disable
# com.google.android.gms/.fonts.provider.FontsProvider on every boot. That breaks
# Android Downloadable Fonts (Google Sans / Google Sans Flex / Google Sans Code),
# causing severe UI main-thread stutters (onFontRetrievalFailed, 100ms+ frame drops)
# in Gemini, Google App, and other Google/Material You apps.
#
# This lightweight guard re-enables ONLY FontsProvider when it detects that it was
# disabled — leaving UpdateSchedulerService untouched so systemless iOS Emoji stays
# intact. When GMS is absent or no conflicting module is installed, it exits at once.
#
# Opt-out: create an empty file named "skip_gms_font_guard" in this module directory.

MODDIR="${0%/*}"
LOGFILE="$MODDIR/service.log"

[ -f "$MODDIR/skip_gms_font_guard" ] && exit 0
[ -f "$MODDIR/common/gms_font_guard.sh" ] || exit 0
. "$MODDIR/common/gms_font_guard.sh"

log_msg() {
    echo "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null) - $1" >> "$LOGFILE"
}

# Start fresh log each boot (keeps file tiny)
: > "$LOGFILE" 2>/dev/null

# Wait for Android boot completion (bounded: max 180s)
_waited=0
while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ] && [ "$_waited" -lt 60 ]; do
    sleep 3
    _waited=$((_waited + 1))
done

# Exit immediately if Google Play Services (GMS) is not installed
if ! gms_is_installed; then
    log_msg "INFO: GMS not installed; exiting."
    exit 0
fi

# Detect active sibling modules (e.g. iOS_Emoji) that disable GMS FontsProvider
CONFLICTS="$(gms_find_conflicting_modules | tr '\n' ' ' | sed 's/ *$//')"

# Pass 1: immediately repair if FontsProvider was left disabled from a previous boot
RESTORED="$(gms_restore_fonts_provider)"
if [ -n "$RESTORED" ]; then
    log_msg "FIX: Re-enabled GMS FontsProvider on boot for user(s): $RESTORED"
fi

# If no conflicting sibling module is present, no further polling is needed
if [ -z "$CONFLICTS" ]; then
    log_msg "INFO: No conflicting module detected; GMS FontsProvider healthy."
    exit 0
fi

log_msg "INFO: Detected module(s) referencing GMS FontsProvider: $CONFLICTS"

# Conflicting emoji modules typically wait for /sdcard before running pm disable
_sd_wait=0
while [ ! -d /sdcard ] && [ "$_sd_wait" -lt 15 ]; do
    sleep 2
    _sd_wait=$((_sd_wait + 1))
done

# Staged post-boot checks to counter sibling service.sh scripts regardless of
# execution order or /data scan duration (total max window ~93s, exits early once caught).
for _delay in 8 15 25 45; do
    sleep "$_delay"
    RESTORED="$(gms_restore_fonts_provider)"
    if [ -n "$RESTORED" ]; then
        log_msg "FIX: Restored GMS FontsProvider for user(s): $RESTORED (countered: $CONFLICTS)"
        # One final confirmation pass in case another conflicting module ran later
        sleep 15
        RESTORED2="$(gms_restore_fonts_provider)"
        if [ -n "$RESTORED2" ]; then
            log_msg "FIX: Final pass restored GMS FontsProvider for user(s): $RESTORED2"
        fi
        log_msg "INFO: Guard completed cleanly."
        exit 0
    fi
done

log_msg "INFO: Guard finished; GMS FontsProvider remained enabled."
exit 0
