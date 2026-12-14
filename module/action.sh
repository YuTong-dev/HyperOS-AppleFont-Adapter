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

echo "[1/3] Mounted Apple Fonts in /system/fonts/"
for f in PingFang.ttc SF-Pro-Display-Regular.otf SF-Mono-Regular.otf; do
    if [ -f "/system/fonts/$f" ]; then
        echo "  OK  : /system/fonts/$f"
    else
        echo "  MISS: /system/fonts/$f"
    fi
done
echo ""

echo "[2/3] Patched HyperOS XML Check"
for xml in \
    /system_ext/etc/hyper_font_fallback.xml \
    /system_ext/etc/hyper_fonts.xml \
    /system_ext/etc/miui_font_fallback.xml; do
    if [ -f "$xml" ]; then
        if grep -q "PingFang.ttc\|SF-Pro-Display" "$xml" 2>/dev/null; then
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

echo "[3/3] Runtime FontManager Verification (dumpsys font)"
if command -v dumpsys >/dev/null 2>&1; then
    dumpsys font 2>/dev/null | grep -E "PingFang\.ttc|SF-Pro-Display-Regular|SF-Mono-Regular" | head -n 12
else
    echo "  (dumpsys unavailable)"
fi

echo "=============================================="
echo "  Tip: After a HyperOS OTA update, re-flash   "
echo "  this module to re-patch the new ROM's XMLs. "
echo "=============================================="
