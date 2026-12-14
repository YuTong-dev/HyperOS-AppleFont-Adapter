# Changelog

## v1.1.0 (2026-12-15)

### New: GMS Downloadable Fonts (`FontsProvider`) Compatibility Guard
- Fixes severe UI main-thread stutters (`onFontRetrievalFailed`, 100ms+ P99 frame spikes) in **Gemini**, **Google App**, and other Material You apps when paired with companion **iOS Emoji** modules (e.g. `Magisk-iOS-Emoji`) that disable `com.google.android.gms/.fonts.provider.FontsProvider` on boot.
- Added shared POSIX/BusyBox helper [`module/common/gms_font_guard.sh`](module/common/gms_font_guard.sh) and lightweight boot guard [`module/service.sh`](module/service.sh):
  - Automatically detects active sibling modules disabling GMS `FontsProvider` and re-enables **only `FontsProvider`** per user after boot (with staged anti-race checks) while keeping `UpdateSchedulerService` untouched so systemless **iOS Emoji stays 100% intact**.
  - Zero overhead on devices without GMS or without conflicting emoji modules (exits immediately with zero sleeps and zero `pm` writes).
  - Supports opt-out via `/data/adb/modules/HyperOS_AppleFont_Adapter/skip_gms_font_guard`.
- Enhanced `action.sh` (`[4/4] GMS Downloadable Fonts Compatibility Check`) for one-tap status verification and instant repair, plus install-time detection/repair in `customize.sh`.
- Fixed `action.sh` XML verification regex (`grep -qE`) for Android Toybox `grep` compatibility (previously false-warned under BRE `\|`).
- Added automated unit tests and BusyBox/gawk CI coverage for multi-user `dumpsys package` parsing, sibling module detection, and selective `pm enable` restoration.

## v1.0.0 (2026-12-15)

### Initial Release
- Universal installation-time dynamic XML patcher (`common/patch_xml.awk`) for **HyperOS 2 / HyperOS 3 (Android 15 / 16)** as well as MIUI / AOSP fallback configs:
  - Patches `/system_ext/etc/hyper_font_fallback.xml`, `/system_ext/etc/hyper_fonts.xml`, and `/system_ext/etc/miui_font_fallback.xml`.
  - Strips `MiSans` OEM `operation="prepend"` overrides for `en`, `zh-Hans`, `zh-Hant,zh-Bopo` (and `zh-Hant-HK` / `zh-HK`) from `/product/etc/mi_fonts_customization.xml` while preserving all `miclock-*` lockscreen clock fonts and non-CJK scripts.
  - Preserves `MiSansVF` / `MiSansTCVF` / `MiSansL3` / `NotoSansCJK` right behind `PingFang.ttc` as automatic fallback for rare CJK / GB18030 glyphs.
  - Correctly maps `PingFang.ttc` TTC indices for **SC (`zh-Hans`)**, **TC (`zh-Hant,zh-Bopo`)**, and **HK (`zh-Hant-HK`)** across all weights (`100`–`950`).
  - Fully idempotent (safe to re-flash/upgrade over already-patched configs or after OTA).
- Three flexible usage modes (zero proprietary Apple font binaries distributed):
  1. **Companion Mode**: flash alongside `varieget/SFFonts` (or any existing module supplying Apple fonts).
  2. **Local Import Mode**: drop fonts into `/sdcard/AppleFonts/` on device and flash the companion ZIP — no PC needed.
  3. **Standalone Build**: cross-platform `scripts/build.py` / `build.ps1` / `build.sh` to merge local `SFFonts.zip` or macOS fonts into a single flashable ZIP.
- Full compatibility with **Magisk**, **KernelSU** (v1 / v2 / v3 + `meta-overlayfs` / `magic_mount`), and **APatch**.
- Added `action.sh` one-tap runtime verification (`dumpsys font`, overlay mount, XML status).
- Verified on real hardware: HyperOS 3 (`OS3.0.307.0`, Android 16) + KernelSU v3 + `meta-overlayfs` + SELinux Enforcing.
