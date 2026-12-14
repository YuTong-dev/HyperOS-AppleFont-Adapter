#!/system/bin/sh
# HyperOS-AppleFont-Adapter — Universal HyperOS 2/3 (Android 15/16) Installer
# Supports Magisk, KernelSU (v1/v2/v3 + meta-overlayfs / magic_mount), and APatch.
#
# Dual-Mode Operation:
#   1. Standalone Mode : Apple fonts are bundled in $MODPATH/system/fonts/ (built via scripts/build.*)
#                        OR imported automatically from /sdcard/AppleFonts/ (or /sdcard/Download/AppleFonts/).
#   2. Companion Mode  : Reuses Apple fonts already installed by an external font module (e.g. varieget/SFFonts)
#                        and ONLY overlays the dynamically patched HyperOS XML configurations.

SKIPUNZIP=0

ui_print "=============================================="
ui_print "  HyperOS Apple Font Adapter (PingFang + SF)  "
ui_print "=============================================="

# 1. Locate a reliable AWK binary (BusyBox preferred)
BUSYBOX_BIN=""
for candidate in \
    /data/adb/ksu/bin/busybox \
    /data/adb/magisk/busybox \
    /data/adb/ap/bin/busybox; do
    if [ -x "$candidate" ]; then
        BUSYBOX_BIN="$candidate"
        break
    fi
done
if [ -z "$BUSYBOX_BIN" ] && ! command -v awk >/dev/null 2>&1; then
    abort "! Cannot find awk/busybox. Please update Magisk / KernelSU / APatch."
fi

run_awk() {
    if [ -n "$BUSYBOX_BIN" ]; then
        "$BUSYBOX_BIN" awk "$@"
    else
        awk "$@"
    fi
}

PATCH_AWK="$MODPATH/common/patch_xml.awk"
[ -f "$PATCH_AWK" ] || abort "! Missing $PATCH_AWK in module archive."

# 2. Detect root framework & Magisk mirror (if available)
MIRROR=""
if [ "$KSU" = "true" ]; then
    ui_print "- Root framework : KernelSU (ver=$KSU_VER_CODE)"
    if [ -d /data/adb/metamodule ]; then
        ui_print "- Metamodule     : detected"
    elif [ "${KSU_VER_CODE:-0}" -ge 20000 ]; then
        ui_print "! Notice: KernelSU v2+/v3+ requires a mount metamodule (e.g. meta-overlayfs)"
        ui_print "  for system/system_ext/product overlays to take effect."
    fi
elif [ "$APATCH" = "true" ]; then
    ui_print "- Root framework : APatch"
else
    ui_print "- Root framework : Magisk"
    if command -v magisk >/dev/null 2>&1; then
        M_PATH="$(magisk --path 2>/dev/null)"
        if [ -n "$M_PATH" ] && [ -d "$M_PATH/.magisk/mirror" ]; then
            MIRROR="$M_PATH/.magisk/mirror"
        fi
    fi
fi

API_LEVEL="$(getprop ro.build.version.sdk 2>/dev/null)"
MIUI_VER="$(getprop ro.mi.os.version.name 2>/dev/null)"
[ -z "$MIUI_VER" ] && MIUI_VER="$(getprop ro.miui.ui.version.name 2>/dev/null)"
ui_print "- Device SDK     : API ${API_LEVEL:-unknown} (${MIUI_VER:-AOSP/MIUI})"

# 3. Helper: check if a directory contains at least one supported Apple font
has_apple_fonts() {
    dir="$1"
    [ -d "$dir" ] || return 1
    [ -f "$dir/PingFang.ttc" ] && return 0
    [ -f "$dir/SF-Pro-Display-Regular.otf" ] && return 0
    [ -f "$dir/SF-Mono-Regular.otf" ] && return 0
    return 1
}

# 4. Determine mode & locate Apple font source directory
MODE=""
FONT_SRC=""

if has_apple_fonts "$MODPATH/system/fonts"; then
    MODE="standalone"
    FONT_SRC="$MODPATH/system/fonts"
    ui_print "- Install mode   : Standalone (bundled fonts)"
else
    # Check user drop-in folders on internal storage first (no-PC self-packaging!)
    for drop_dir in \
        /sdcard/AppleFonts \
        /sdcard/Download/AppleFonts \
        /storage/emulated/0/AppleFonts \
        /storage/emulated/0/Download/AppleFonts; do
        if has_apple_fonts "$drop_dir"; then
            MODE="standalone-import"
            ui_print "- Install mode   : Local import from $drop_dir"
            mkdir -p "$MODPATH/system/fonts"
            for f in \
                "$drop_dir"/PingFang.ttc \
                "$drop_dir"/SF-Pro-Display-*.otf \
                "$drop_dir"/SF-Mono-*.otf; do
                if [ -f "$f" ]; then
                    cp -f "$f" "$MODPATH/system/fonts/" || abort "! Failed to copy $(basename "$f")"
                fi
            done
            FONT_SRC="$MODPATH/system/fonts"
            break
        fi
    done

    # Otherwise search for an existing Companion font module (e.g. varieget/SFFonts)
    if [ -z "$FONT_SRC" ]; then
        for comp_dir in \
            /data/adb/modules/SFFonts/system/fonts \
            /data/adb/modules_update/SFFonts/system/fonts \
            /data/adb/metamodule/mnt/SFFonts/system/fonts; do
            if has_apple_fonts "$comp_dir"; then
                MODE="companion"
                FONT_SRC="$comp_dir"
                ui_print "- Install mode   : Companion (using fonts from $comp_dir)"
                break
            fi
        done
    fi

    # Scan any other installed module providing Apple fonts (skip our own previous install)
    if [ -z "$FONT_SRC" ]; then
        for base in /data/adb/modules /data/adb/modules_update /data/adb/metamodule/mnt; do
            [ -d "$base" ] || continue
            for mod_dir in "$base"/*; do
                [ -d "$mod_dir/system/fonts" ] || continue
                case "$(basename "$mod_dir")" in
                    HyperOS_AppleFont_Adapter) continue ;;
                esac
                if has_apple_fonts "$mod_dir/system/fonts"; then
                    MODE="companion"
                    FONT_SRC="$mod_dir/system/fonts"
                    ui_print "- Install mode   : Companion (using fonts from $FONT_SRC)"
                    break 2
                fi
            done
        done
    fi

    # Final fallback: check mounted /system/fonts only if not solely provided by our own prior standalone install
    if [ -z "$FONT_SRC" ] && has_apple_fonts "/system/fonts"; then
        if ! has_apple_fonts "/data/adb/modules/HyperOS_AppleFont_Adapter/system/fonts" && \
           ! has_apple_fonts "/data/adb/metamodule/mnt/HyperOS_AppleFont_Adapter/system/fonts"; then
            MODE="companion"
            FONT_SRC="/system/fonts"
            ui_print "- Install mode   : Companion (using mounted /system/fonts)"
        fi
    fi
fi

if [ -z "$FONT_SRC" ]; then
    ui_print "!"
    ui_print "! ERROR: No Apple font files found (PingFang.ttc / SF-Pro-Display / SF-Mono)."
    ui_print "!"
    ui_print "! This open-source adapter does not bundle proprietary Apple font binaries."
    ui_print "! Choose ONE of the following before flashing:"
    ui_print "!   1. Companion Mode : Flash varieget/SFFonts first, then flash this ZIP."
    ui_print "!   2. Local Import   : Put PingFang.ttc & SF-*.otf into /sdcard/AppleFonts/,"
    ui_print "!                       then flash this ZIP."
    ui_print "!   3. Standalone ZIP : Run scripts/build.py (or build.ps1 / build.sh) on PC"
    ui_print "!                       to build a single flashable ZIP with your font files."
    abort "! Aborted safely — system untouched."
fi

# Warn if Standalone mode coexists with SFFonts (redundant)
if [ "$MODE" = "standalone" ] || [ "$MODE" = "standalone-import" ]; then
    if [ -d /data/adb/modules/SFFonts ] && [ ! -f /data/adb/modules/SFFonts/disable ]; then
        ui_print "! Tip: Standalone mode already includes fonts; you can disable/remove"
        ui_print "  the separate SFFonts module to save space."
    fi
fi

# 5. Inventory available font files and resolve exact fallback weights
ENABLE_PINGFANG=0
ENABLE_SFPRO=0
ENABLE_SFMONO=0
SFPRO_ITALIC=0
SFMONO_ITALIC=0

if [ -f "$FONT_SRC/PingFang.ttc" ]; then
    ENABLE_PINGFANG=1
    ui_print "- Detected font  : PingFang.ttc (SC / TC / HK)"
fi

pick_font() {
    for candidate in "$@"; do
        if [ -f "$FONT_SRC/$candidate" ]; then
            echo "$candidate"
            return 0
        fi
    done
    echo "$1"
}

if [ -f "$FONT_SRC/SF-Pro-Display-Regular.otf" ]; then
    ENABLE_SFPRO=1
    SF_100="$(pick_font SF-Pro-Display-Ultralight.otf SF-Pro-Display-Thin.otf SF-Pro-Display-Light.otf SF-Pro-Display-Regular.otf)"
    SF_200="$(pick_font SF-Pro-Display-Thin.otf SF-Pro-Display-Light.otf SF-Pro-Display-Regular.otf)"
    SF_300="$(pick_font SF-Pro-Display-Light.otf SF-Pro-Display-Regular.otf)"
    SF_400="SF-Pro-Display-Regular.otf"
    SF_500="$(pick_font SF-Pro-Display-Medium.otf SF-Pro-Display-Regular.otf)"
    SF_600="$(pick_font SF-Pro-Display-Semibold.otf SF-Pro-Display-Bold.otf SF-Pro-Display-Medium.otf SF-Pro-Display-Regular.otf)"
    SF_700="$(pick_font SF-Pro-Display-Bold.otf SF-Pro-Display-Semibold.otf SF-Pro-Display-Regular.otf)"
    SF_800="$(pick_font SF-Pro-Display-Heavy.otf SF-Pro-Display-Bold.otf SF-Pro-Display-Regular.otf)"
    SF_900="$(pick_font SF-Pro-Display-Black.otf SF-Pro-Display-Heavy.otf SF-Pro-Display-Bold.otf SF-Pro-Display-Regular.otf)"
    if [ -f "$FONT_SRC/SF-Pro-Display-RegularItalic.otf" ]; then
        SFPRO_ITALIC=1
        SFI_100="$(pick_font SF-Pro-Display-UltralightItalic.otf SF-Pro-Display-ThinItalic.otf SF-Pro-Display-LightItalic.otf SF-Pro-Display-RegularItalic.otf)"
        SFI_200="$(pick_font SF-Pro-Display-ThinItalic.otf SF-Pro-Display-LightItalic.otf SF-Pro-Display-RegularItalic.otf)"
        SFI_300="$(pick_font SF-Pro-Display-LightItalic.otf SF-Pro-Display-RegularItalic.otf)"
        SFI_400="SF-Pro-Display-RegularItalic.otf"
        SFI_500="$(pick_font SF-Pro-Display-MediumItalic.otf SF-Pro-Display-RegularItalic.otf)"
        SFI_600="$(pick_font SF-Pro-Display-SemiboldItalic.otf SF-Pro-Display-BoldItalic.otf SF-Pro-Display-RegularItalic.otf)"
        SFI_700="$(pick_font SF-Pro-Display-BoldItalic.otf SF-Pro-Display-SemiboldItalic.otf SF-Pro-Display-RegularItalic.otf)"
        SFI_800="$(pick_font SF-Pro-Display-HeavyItalic.otf SF-Pro-Display-BoldItalic.otf SF-Pro-Display-RegularItalic.otf)"
        SFI_900="$(pick_font SF-Pro-Display-BlackItalic.otf SF-Pro-Display-HeavyItalic.otf SF-Pro-Display-BoldItalic.otf SF-Pro-Display-RegularItalic.otf)"
    fi
    ui_print "- Detected font  : SF Pro Display (italic=$SFPRO_ITALIC)"
fi

if [ -f "$FONT_SRC/SF-Mono-Regular.otf" ]; then
    ENABLE_SFMONO=1
    SM_100="$(pick_font SF-Mono-Light.otf SF-Mono-Regular.otf)"
    SM_300="$(pick_font SF-Mono-Light.otf SF-Mono-Regular.otf)"
    SM_400="SF-Mono-Regular.otf"
    SM_500="$(pick_font SF-Mono-Medium.otf SF-Mono-Regular.otf)"
    SM_600="$(pick_font SF-Mono-Semibold.otf SF-Mono-Bold.otf SF-Mono-Medium.otf SF-Mono-Regular.otf)"
    SM_700="$(pick_font SF-Mono-Bold.otf SF-Mono-Semibold.otf SF-Mono-Regular.otf)"
    SM_900="$(pick_font SF-Mono-Heavy.otf SF-Mono-Bold.otf SF-Mono-Regular.otf)"
    if [ -f "$FONT_SRC/SF-Mono-RegularItalic.otf" ]; then
        SFMONO_ITALIC=1
        SMI_100="$(pick_font SF-Mono-LightItalic.otf SF-Mono-RegularItalic.otf)"
        SMI_300="$(pick_font SF-Mono-LightItalic.otf SF-Mono-RegularItalic.otf)"
        SMI_400="SF-Mono-RegularItalic.otf"
        SMI_500="$(pick_font SF-Mono-MediumItalic.otf SF-Mono-RegularItalic.otf)"
        SMI_600="$(pick_font SF-Mono-SemiboldItalic.otf SF-Mono-BoldItalic.otf SF-Mono-RegularItalic.otf)"
        SMI_700="$(pick_font SF-Mono-BoldItalic.otf SF-Mono-SemiboldItalic.otf SF-Mono-RegularItalic.otf)"
        SMI_900="$(pick_font SF-Mono-HeavyItalic.otf SF-Mono-BoldItalic.otf SF-Mono-RegularItalic.otf)"
    fi
    ui_print "- Detected font  : SF Mono (italic=$SFMONO_ITALIC)"
fi

# 6. Dynamic XML patching helper
# Always place targets under $MODPATH/system/... :
#   - Magisk mounts $MODPATH/system/system_ext -> /system_ext and $MODPATH/system/product -> /product
#   - KernelSU / APatch installer.sh handle_partition automatically promotes
#     $MODPATH/system/system_ext -> $MODPATH/system_ext and $MODPATH/system/product -> $MODPATH/product
#     while preserving $MODPATH/system/ so meta-overlayfs always mounts the module.
PATCHED_COUNT=0
mkdir -p "$MODPATH/system"

resolve_src_xml() {
    rel="$1"
    if [ -n "$MIRROR" ] && [ -f "$MIRROR/$rel" ]; then
        echo "$MIRROR/$rel"
    elif [ -f "/$rel" ]; then
        echo "/$rel"
    else
        echo ""
    fi
}

patch_one_xml() {
    rel="$1"       # e.g. system_ext/etc/hyper_font_fallback.xml
    xml_mode="$2"  # familyset | customization

    src="$(resolve_src_xml "$rel")"
    [ -n "$src" ] || return 0

    case "$rel" in
        system/*) dst="$MODPATH/$rel" ;;
        *)        dst="$MODPATH/system/$rel" ;;
    esac

    mkdir -p "$(dirname "$dst")"
    tmp="$dst.tmp"

    run_awk \
        -v mode="$xml_mode" \
        -v enable_sfpro="$ENABLE_SFPRO" \
        -v enable_sfmono="$ENABLE_SFMONO" \
        -v enable_pingfang="$ENABLE_PINGFANG" \
        -v sfpro_italic="$SFPRO_ITALIC" \
        -v sfmono_italic="$SFMONO_ITALIC" \
        -v sf_100="${SF_100:-}" -v sf_200="${SF_200:-}" -v sf_300="${SF_300:-}" \
        -v sf_400="${SF_400:-}" -v sf_500="${SF_500:-}" -v sf_600="${SF_600:-}" \
        -v sf_700="${SF_700:-}" -v sf_800="${SF_800:-}" -v sf_900="${SF_900:-}" \
        -v sfi_100="${SFI_100:-}" -v sfi_200="${SFI_200:-}" -v sfi_300="${SFI_300:-}" \
        -v sfi_400="${SFI_400:-}" -v sfi_500="${SFI_500:-}" -v sfi_600="${SFI_600:-}" \
        -v sfi_700="${SFI_700:-}" -v sfi_800="${SFI_800:-}" -v sfi_900="${SFI_900:-}" \
        -v sm_100="${SM_100:-}" -v sm_300="${SM_300:-}" -v sm_400="${SM_400:-}" \
        -v sm_500="${SM_500:-}" -v sm_600="${SM_600:-}" -v sm_700="${SM_700:-}" \
        -v sm_900="${SM_900:-}" \
        -v smi_100="${SMI_100:-}" -v smi_300="${SMI_300:-}" -v smi_400="${SMI_400:-}" \
        -v smi_500="${SMI_500:-}" -v smi_600="${SMI_600:-}" -v smi_700="${SMI_700:-}" \
        -v smi_900="${SMI_900:-}" \
        -f "$PATCH_AWK" "$src" > "$tmp" || {
        rm -f "$tmp"
        abort "! Failed to patch /$rel"
    }

    # Sanity verification: non-empty and properly closed XML root
    if [ ! -s "$tmp" ]; then
        rm -f "$tmp"
        abort "! Patched output empty for /$rel"
    fi
    if [ "$xml_mode" = "familyset" ]; then
        grep -q "</familyset>" "$tmp" || {
            rm -f "$tmp"
            abort "! Sanity check failed (missing </familyset>) for /$rel"
        }
    else
        grep -q "</fonts-modification>" "$tmp" || {
            rm -f "$tmp"
            abort "! Sanity check failed (missing </fonts-modification>) for /$rel"
        }
    fi

    mv -f "$tmp" "$dst"
    PATCHED_COUNT=$((PATCHED_COUNT + 1))
    ui_print "- Patched        : /$rel"
}

ui_print "- Patching device font configurations..."

# HyperOS 2 / HyperOS 3 primary font configs
for f in \
    system_ext/etc/hyper_font_fallback.xml \
    system_ext/etc/hyper_fonts.xml \
    system_ext/etc/miui_font_fallback.xml; do
    patch_one_xml "$f" "familyset"
done

# HyperOS OEM locale prepend overrides (critical on HyperOS 2/3!)
for f in \
    product/etc/mi_fonts_customization.xml \
    system_ext/etc/mi_fonts_customization.xml; do
    patch_one_xml "$f" "customization"
done

# Standalone mode also patches standard AOSP font configs for broader MIUI/AOSP fallback compatibility
if [ "$MODE" = "standalone" ] || [ "$MODE" = "standalone-import" ]; then
    for f in \
        system/etc/font_fallback.xml \
        system/etc/fonts.xml \
        system_ext/etc/fonts_base.xml; do
        patch_one_xml "$f" "familyset"
    done
else
    # In Companion mode, also patch /system/etc/font_fallback.xml if it exists (Android 15/16 AOSP fallback),
    # without touching /system/etc/fonts.xml or /system_ext/etc/fonts_base.xml owned by SFFonts.
    patch_one_xml "system/etc/font_fallback.xml" "familyset"
fi

if [ "$PATCHED_COUNT" -eq 0 ]; then
    abort "! No supported HyperOS/Android font XML files were found on this device."
fi

# 7. Permissions & SELinux contexts
set_perm_recursive "$MODPATH/system" 0 0 0755 0644
chcon -R u:object_r:system_file:s0 "$MODPATH/system" 2>/dev/null || true

if [ -f "$MODPATH/action.sh" ]; then
    set_perm "$MODPATH/action.sh" 0 0 0755
fi
if [ -f "$MODPATH/service.sh" ]; then
    set_perm "$MODPATH/service.sh" 0 0 0755
fi

# 8. GMS Downloadable Fonts compatibility check (prevents Gemini/Google Sans lag
#    when paired with iOS Emoji modules that disable GMS FontsProvider)
if [ -f "$MODPATH/common/gms_font_guard.sh" ]; then
    . "$MODPATH/common/gms_font_guard.sh"
    if gms_is_installed; then
        GMS_CONFLICTS="$(gms_find_conflicting_modules | tr '\n' ' ' | sed 's/ *$//')"
        GMS_RESTORED="$(gms_restore_fonts_provider)"
        if [ -n "$GMS_RESTORED" ]; then
            ui_print "- GMS Font Guard : re-enabled FontsProvider for user(s) $GMS_RESTORED"
        fi
        if [ -n "$GMS_CONFLICTS" ]; then
            ui_print "- GMS Font Guard : active for companion module(s): $GMS_CONFLICTS"
            ui_print "                   (keeps Google Sans / Gemini smooth & iOS Emoji intact)"
        fi
    fi
fi

# Save install summary for action.sh diagnostics
cat > "$MODPATH/install_info.txt" <<EOF
mode=$MODE
font_src=$FONT_SRC
pingfang=$ENABLE_PINGFANG
sfpro=$ENABLE_SFPRO
sfmono=$ENABLE_SFMONO
patched_count=$PATCHED_COUNT
api=${API_LEVEL:-unknown}
rom=${MIUI_VER:-unknown}
EOF

ui_print "=============================================="
ui_print "  Done! Patched $PATCHED_COUNT XML config(s)."
ui_print "  Reboot to enjoy Apple PingFang + SF Pro."
ui_print "=============================================="
