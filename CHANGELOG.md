# Changelog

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
