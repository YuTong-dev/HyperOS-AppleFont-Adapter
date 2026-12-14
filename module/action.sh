#!/system/bin/sh
# HyperOS-AppleFont-Adapter — Action Script (KernelSU / APatch / Magisk 28+)
# Runs a live diagnostic verification of mounted fonts, patched XMLs, and Android FontManager state.

MODDIR="${0%/*}"

echo "=============================================="
echo "  HyperOS Apple Font Adapter — Live Status    "
echo "=============================================="

if [ -f "$MODDIR/install_info.txt" ]; then
    echo "[Install Info]"
    cat "$MODDIR/install_info.txt"
    echo ""
fi

echo "[1/4] Mounted Apple Fonts in /system/fonts/"
for f in PingFang.ttc SF-Pro-Display-Regular.otf SF-Mono-Regular.otf; do
    if [ -f "/system/fonts/$f" ]; then
        echo "  OK  : /system/fonts/$f"
    else
        echo "  MISS: /system/fonts/$f"
    fi
done
echo ""

echo "[2/4] Patched HyperOS XML Check"
for xml in \
    /system_ext/etc/hyper_font_fallback.xml \
    /system_ext/etc/hyper_fonts.xml \
    /system_ext/etc/miui_font_fallback.xml; do
    if [ -f "$xml" ]; then
        if grep -qE "PingFang\.ttc|SF-Pro-Display" "$xml" 2>/dev/null; then
            echo "  OK  : $xml (active)"
        else
            echo "  WARN: $xml (unpatched — check metamodule/overlay)"
        fi
    fi
done

if [ -f /product/etc/mi_fonts_customization.xml ]; then
    if grep -q 'operation="prepend".*lang="zh-Hans"' /product/etc/mi_fonts_customization.xml 2>/dev/null; then
        echo "  WARN: /product/etc/mi_fonts_customization.xml still has zh-Hans prepend"
    else
        echo "  OK  : /product/etc/mi_fonts_customization.xml (MiSans prepend cleared)"
    fi
fi
echo ""

echo "[3/4] Runtime FontManager Verification (dumpsys font)"
if command -v dumpsys >/dev/null 2>&1; then
    dumpsys font 2>/dev/null | grep -E "PingFang\.ttc|SF-Pro-Display-Regular|SF-Mono-Regular" | head -n 12
else
    echo "  (dumpsys unavailable)"
fi
echo ""

echo "[4/4] GMS Downloadable Fonts Compatibility Check"
if [ -f "$MODDIR/skip_gms_font_guard" ]; then
    echo "  SKIP: GMS font guard opted out (skip_gms_font_guard present)"
elif [ -f "$MODDIR/common/gms_font_guard.sh" ]; then
    . "$MODDIR/common/gms_font_guard.sh"
    if ! gms_is_installed; then
        echo "  SKIP: Google Play Services (GMS) not installed"
    else
        CONFLICTS="$(gms_find_conflicting_modules | tr '\n' ' ' | sed 's/ *$//')"
        if [ -n "$CONFLICTS" ]; then
            echo "  INFO: Sibling module(s) disabling GMS FontsProvider: $CONFLICTS"
        fi
        DISABLED_USERS="$(gms_list_disabled_provider_users | tr '\n' ' ' | sed 's/ *$//')"
        if [ -n "$DISABLED_USERS" ]; then
            RESTORED="$(gms_restore_fonts_provider)"
            if [ -n "$RESTORED" ]; then
                echo "  FIX : Re-enabled GMS FontsProvider for user(s): $RESTORED"
                echo "        (Fixes Gemini / Google App Google Sans streaming lag; iOS Emoji intact)"
                echo "        Tip: Swipe away & reopen Gemini / Google App to refresh fonts."
            else
                echo "  WARN: GMS FontsProvider disabled for user(s): $DISABLED_USERS (repair failed)"
            fi
        else
            echo "  OK  : GMS FontsProvider enabled (Gemini / Google Sans safe)"
        fi
    fi
else
    echo "  WARN: Missing common/gms_font_guard.sh"
fi

echo "=============================================="
echo "  Tip: After a HyperOS OTA update, re-flash   "
echo "  this module to re-patch the new ROM's XMLs. "
echo "=============================================="
