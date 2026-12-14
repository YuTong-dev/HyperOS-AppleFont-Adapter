# HyperOS Apple Font Adapter

**English** | [简体中文](README.md)

[![CI Tests](https://github.com/YuTong-dev/HyperOS-AppleFont-Adapter/actions/workflows/test.yml/badge.svg)](https://github.com/YuTong-dev/HyperOS-AppleFont-Adapter/actions/workflows/test.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

Universal installation-time dynamic font adapter for **Xiaomi HyperOS 2 / HyperOS 3 (Android 15 / 16)** supporting **Apple PingFang (SC / TC / HK) + SF Pro Display + SF Mono**, compatible with **Magisk, KernelSU (v1 / v2 / v3 + `meta-overlayfs`), and APatch**.

> **Copyright Notice**: This repository contains **ONLY open-source scripts, tooling, and tests**. It does **NOT** distribute proprietary Apple font binaries (`PingFang.ttc`, `SF-Pro-*.otf`, `SF-Mono-*.otf`). Use Companion Mode with an existing font module or supply your own lawfully obtained Apple font files locally.

---

## Why Legacy Android Font Modules Break on HyperOS 2 / 3

Most legacy Magisk font modules (e.g., `varieget/SFFonts`) only patch `/system/etc/fonts.xml` and `/system_ext/etc/fonts_base.xml`. On **HyperOS 2 / HyperOS 3 (Android 15 / 16)**, Xiaomi replaced the font stack with two override layers:

1. **HyperOS Font Fallback XMLs**: `/system_ext/etc/hyper_font_fallback.xml`, `/system_ext/etc/hyper_fonts.xml`, and `/system_ext/etc/miui_font_fallback.xml` route `sans-serif` and CJK families directly to `MiSansVF_Overlay.ttf` / `MiSansVF.ttf` / `MiSansTCVF.ttf`.
2. **OEM Prepend Override**: `/product/etc/mi_fonts_customization.xml` defines `customizationType="new-locale-family" operation="prepend"` entries for `en`, `zh-Hans`, and `zh-Hant,zh-Bopo`, forcing `MiSans` back to the front of the fallback chain at runtime unless those prepend blocks are stripped.

### Key Features

- **Universal Dynamic Patching**: Reads your device's own XML configs at flash time using pure POSIX/BusyBox `awk` — works across all HyperOS 2/3 phones and tablets without overwriting device-specific entries.
- **Preserves Lockscreen Clocks & Rare Glyph Fallbacks**:
  - Strips only `en` / `zh-Hans` / `zh-Hant*` prepend overrides in `mi_fonts_customization.xml` while keeping every `miclock-*` lockscreen font and non-CJK script untouched.
  - Prepends `PingFang.ttc` **ahead of** `MiSansVF` / `MiSansTCVF` / `MiSansL3` / `NotoSansCJK` so rare CJK / GB18030 characters and emojis fall back cleanly.
- **Accurate PingFang TTC Face Indices**: Properly maps **SC (`zh-Hans`)**, **TC (`zh-Hant,zh-Bopo`)**, and **HK (`zh-Hant-HK`)** across weights `100`–`950`, plus full `SF Pro Display` and `SF Mono` regular & italic weights.
- **Idempotent & OTA-Safe**: Safe to re-flash over an existing installation or after a HyperOS OTA update with built-in XML sanity checks.
- **Built-in GMS Downloadable Fonts Compatibility Guard (`service.sh`)**: Companion **iOS Emoji** modules (e.g. `Magisk-iOS-Emoji`) commonly disable `com.google.android.gms/.fonts.provider.FontsProvider` on boot, breaking `Google Sans` downloads and causing severe `onFontRetrievalFailed` UI-thread frame drops (100ms+) in **Gemini** and **Google App**. This module automatically restores **only `FontsProvider`** after boot while leaving `UpdateSchedulerService` untouched (preserving iOS Emoji), with zero overhead when GMS or conflicting modules are absent.
- **Built-in Live Diagnostics & One-Tap Repair (`action.sh`)**: Tap **Action** on the module card in KernelSU / APatch / Magisk 28+ to verify mounted fonts, patched XMLs, live `dumpsys font` output, and GMS `FontsProvider` health (auto-repaired if disabled).

---

## Real-Device Preview

Verified on HyperOS 3 (`OS3.0.307.0`, Android 16) + KernelSU v3 + `meta-overlayfs` + SELinux Enforcing.

<p align="center">
  <img src="docs/preview_hyperos3.jpg" alt="HyperOS 3 PingFang SC + SF Pro Preview" width="380" />
</p>

---

## Installation (3 Options)

> **KernelSU v2 / v3 users**: Ensure an overlay metamodule (such as `meta-overlayfs` or `magic_mount`) is installed so system/system_ext/product overlays are mounted.

### Option 1: Companion Mode (No PC Required)
1. Flash an Apple font provider module such as [`varieget/SFFonts`](https://github.com/varieget/SFFonts).
2. Download `HyperOS-AppleFont-Adapter-vX.Y.Z-companion.zip` (~8 KB) from [Releases](https://github.com/YuTong-dev/HyperOS-AppleFont-Adapter/releases).
3. Flash it in Magisk / KernelSU / APatch and reboot.

### Option 2: On-Device Local Import (No PC, No Extra Font Module)
1. Copy your font files (`PingFang.ttc`, `SF-Pro-Display-*.otf`, `SF-Mono-*.otf`) into `/sdcard/AppleFonts/` (or `/sdcard/Download/AppleFonts/`).
2. Flash `HyperOS-AppleFont-Adapter-vX.Y.Z-companion.zip` — the installer imports the fonts into the module automatically and patches your device XMLs. Reboot to apply.

### Option 3: Build a Standalone Single-ZIP on PC
Requires Python 3.8+ (standard library only):

```bash
# Merge from an existing SFFonts.zip
python3 scripts/build.py --sffonts /path/to/SFFonts.zip

# Or build from a local folder of Apple font files
python3 scripts/build.py --fonts-dir /path/to/AppleFonts

# Windows PowerShell shortcut
.\scripts\build.ps1 -SFFonts "F:\Downloads\SFFonts.zip"
```

Flash the generated `dist/HyperOS-AppleFont-Adapter-<version>-standalone.zip` and reboot.

---

## Troubleshooting

- **Gemini / Google App stutters during text streaming when paired with an iOS Emoji module?**
  Many iOS Emoji modules disable GMS `FontsProvider` on every boot, which stalls `Google Sans` font lookups on the UI thread (`onFontRetrievalFailed`). Starting in **v1.1.0**, `HyperOS-AppleFont-Adapter` automatically re-enables only `FontsProvider` (leaving `UpdateSchedulerService` and systemless `NotoColorEmoji.ttf` untouched) during install, after boot, and on **Action** tap. Swipe away and reopen Gemini once after repair. To opt out, create an empty file `/data/adb/modules/HyperOS_AppleFont_Adapter/skip_gms_font_guard`.
- **Fonts reverted after a HyperOS OTA update?**
  Re-flash this module to re-patch the new ROM's XML configurations.

---

## Testing

```bash
python3 tests/test_adapter.py
python3 scripts/build.py
```

---

## Credits & Disclaimer

- Inspired by [`varieget/SFFonts`](https://github.com/varieget/SFFonts) for Android Magisk PingFang/SF font integration.
- Released under the [MIT License](LICENSE).
- All third-party trademarks belong to their respective owners (Apple Inc., Xiaomi Inc.).
