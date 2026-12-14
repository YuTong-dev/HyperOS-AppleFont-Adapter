# HyperOS Apple Font Adapter

[English](README_EN.md) | **简体中文**

[![CI Tests](https://github.com/YuTong-dev/HyperOS-AppleFont-Adapter/actions/workflows/test.yml/badge.svg)](https://github.com/YuTong-dev/HyperOS-AppleFont-Adapter/actions/workflows/test.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

面向 **小米澎湃 OS 2 / 澎湃 OS 3（Android 15 / 16）** 的通用苹果字体动态适配模块，支持 **Apple 苹方（PingFang SC / TC / HK）+ SF Pro Display + SF Mono**，兼容 **Magisk / KernelSU（含 v3 `meta-overlayfs`）/ APatch**。

> **合规声明**：本仓库**仅包含纯开源动态适配脚本、构建工具与测试代码，不含任何 Apple 版权字体二进制文件**（`PingFang.ttc` / `SF-Pro-*.otf` / `SF-Mono-*.otf`）。请通过伴侣模式配合上游字体包，或使用您自有合法的 macOS / Apple 字体文件进行本地合成。

---

## 为什么传统苹果字体模块在澎湃 OS 2 / 3 上会失效？

社区现有的大多数 Magisk 苹方模块（例如 `varieget/SFFonts`）仅修补旧版 AOSP 的 `/system/etc/fonts.xml` 与 `/system_ext/etc/fonts_base.xml`。

但在 **澎湃 OS 2 / 澎湃 OS 3（Android 15 / 16）** 中，小米重构了系统字体加载链路，存在**两层覆盖**：

1. **新版主配置与回退链**：系统优先读取 `/system_ext/etc/hyper_font_fallback.xml`、`/system_ext/etc/hyper_fonts.xml` 与 `/system_ext/etc/miui_font_fallback.xml`，并将默认 `sans-serif` 与中日韩语言族直接指向 `MiSansVF_Overlay.ttf` / `MiSansVF.ttf` / `MiSansTCVF.ttf`。
2. **OEM 前置插队配置（最隐蔽的坑）**：`/product/etc/mi_fonts_customization.xml` 中包含多组 `customizationType="new-locale-family" operation="prepend"` 规则，会在运行时把 `MiSansLatinVF`（`en`）、`MiSansVF`（`zh-Hans`）和 `MiSansTCVF`（`zh-Hant,zh-Bopo`）**强行插队到字体回退链最前面**——即使只改了 `hyper_font_fallback.xml`，依然会被 MiSans 截胡。

### 本项目做了什么？

- **安装时动态修补（不写死单机型 XML）**：直接读取当前设备自身的 XML 并在安装阶段通过零依赖 POSIX/BusyBox `awk` 原地生成无系统 Overlay，适配全系澎湃 OS 2 / 3 手机与平板，不会丢失任何机型独有配置。
- **完整保留锁屏时钟与生僻字回退**：
  - 精确移除 `mi_fonts_customization.xml` 中的 `en` / `zh-Hans` / `zh-Hant` `prepend` 项，**100% 保留所有 `miclock-*` 锁屏艺术时钟字体**以及日/韩/阿拉伯等其他语言族。
  - 将 `PingFang.ttc` 插入在原 `MiSansVF` / `MiSansTCVF` / `MiSansL3` / `NotoSansCJK` **之前**而非删除它们，确保生僻字、GB18030 扩展字及 Emoji 完整回退不出现口口方框。
- **修正苹方 TTC 字面索引**：严格区分 **简体 `PingFang SC`**（`zh-Hans`：`17/14/11/2/5/8`）、**台湾繁体 `PingFang TC`**（`zh-Hant,zh-Bopo`：`16/13/10/1/4/7`）与 **香港繁体 `PingFang HK`**（`zh-Hant-HK`：`15/12/9/0/3/6`），并完整映射 100–950 字重与 SF Pro / SF Mono 斜体。
- **幂等安全升级**：重复刷入或 OTA 后重刷不会产生重复 `<family>` 节点，且内置 XML 完整性校验与防缺失保护。
- **内置 GMS 字体兼容守护 (`service.sh` + `action.sh`)**：搭配主流 **iOS Emoji 模块**（如 `Magisk-iOS-Emoji`）使用时，对方会在开机时禁用 `com.google.android.gms/.fonts.provider.FontsProvider`，导致 **Gemini / Google App** 吐字疯狂报 `onFontRetrievalFailed` 并出现 100ms+ 主线程掉帧。本模块开机自动仅恢复 `FontsProvider`（保留 `UpdateSchedulerService` 原状不破坏 iOS Emoji），未安装 GMS 或无冲突模块时零后台驻留、零开销。
- **一键诊断与修复 (`action.sh`)**：在 KernelSU / APatch / Magisk 28+ 模块页点击 **「操作 / Action」** 即可实时查看字体挂载、XML 生效、`dumpsys font` 及 GMS `FontsProvider` 状态并自动修复。

---

## 实机效果预览

测试环境：HyperOS 3（`OS3.0.307.0`，Android 16）+ KernelSU v3 + `meta-overlayfs` + SELinux Enforcing（搭配 iOS Emoji 模块互不冲突）。

<p align="center">
  <img src="docs/preview_hyperos3.jpg" alt="HyperOS 3 PingFang SC + SF Pro Preview" width="380" />
</p>

---

## 安装方式（任选其一）

> **KernelSU v2 / v3 用户必看**：新版 KernelSU 需要先安装官方挂载元模块（如 [`meta-overlayfs`](https://github.com/tiann/KernelSU) 或 `magic_mount`），系统分区的 Overlay 挂载才会生效。

### 方式一：伴侣模式（最省事，无需电脑）

适合已经刷入 [`varieget/SFFonts`](https://github.com/varieget/SFFonts)（或其他提供 `PingFang.ttc` / `SF-Pro-Display-*.otf` / `SF-Mono-*.otf` 的字体模块）的用户：

1. 先刷入原版 `SFFonts`（提供字体文件本体）。
2. 前往本仓库 [Releases](https://github.com/YuTong-dev/HyperOS-AppleFont-Adapter/releases) 下载轻量化伴侣包 `HyperOS-AppleFont-Adapter-vX.Y.Z-companion.zip`（约 8 KB）。
3. 在 Magisk / KernelSU / APatch 中刷入该伴侣包并重启。

> 两个模块职责完全分离、零文件冲突：`SFFonts` 提供 `/system/fonts/*`，本模块仅接管澎湃 OS 的 `/system_ext/etc/hyper_*` 与 `/product/etc/mi_fonts_customization.xml`。

### 方式二：手机本地目录自动导入（无需电脑、无需 SFFonts）

1. 将您合法获取的苹果字体文件放入手机内部存储的 **`/sdcard/AppleFonts/`**（或 `/sdcard/Download/AppleFonts/`）：
   - `PingFang.ttc`（可选，提供简繁中文）
   - `SF-Pro-Display-*.otf`（可选，至少需包含 `SF-Pro-Display-Regular.otf`，提供西文/数字）
   - `SF-Mono-*.otf`（可选，至少需包含 `SF-Mono-Regular.otf`，提供等宽字体）
2. 直接刷入 [Releases](https://github.com/YuTong-dev/HyperOS-AppleFont-Adapter/releases) 里的 `HyperOS-AppleFont-Adapter-vX.Y.Z-companion.zip`，安装脚本会自动导入字体并动态修补 XML，重启生效。

### 方式三：电脑端一键合成为单模块直刷包（Standalone）

需要 Python 3.8+（零第三方依赖）：

**从已有 `SFFonts.zip` 一键合成单包：**
```bash
# Linux / macOS
./scripts/build.sh --sffonts /path/to/SFFonts.zip

# Windows PowerShell
.\scripts\build.ps1 -SFFonts "F:\Downloads\SFFonts.zip"

# 或直接调用 Python
python scripts/build.py --sffonts /path/to/SFFonts.zip
```

**从本地 macOS 字体目录合成单包：**
```bash
python scripts/build.py --fonts-dir /path/to/AppleFonts
```

生成的单模块直刷包位于 `dist/HyperOS-AppleFont-Adapter-<version>-standalone.zip`，直接刷入并重启即可（无需再装 `SFFonts`）。

---

## 常见问题与排错

- **搭配 iOS Emoji 模块后 Gemini / Google App 文字生成卡顿？**
  许多 iOS Emoji 模块（如 `Magisk-iOS-Emoji`）会在 `service.sh` 中一刀切禁用 GMS `FontsProvider`，导致 Gemini 等依赖 Google Downloadable Fonts（`Google Sans`）的应用在主线程反复失败卡帧。
  - **v1.1.0 起已内置自动守护**：安装时、每次开机后及点击模块页 **「操作 / Action」** 都会自动检测并仅重新启用 `FontsProvider`，同时不动 `UpdateSchedulerService` 与 `/system/fonts/NotoColorEmoji.ttf`，兼顾 **Gemini 丝滑渲染 + iOS Emoji 完整生效**（首次修复后划掉重开一次 Gemini 即可）。
  - 如需手动关闭该守护，在 `/data/adb/modules/HyperOS_AppleFont_Adapter/` 下新建空文件 `skip_gms_font_guard` 即可。
- **系统 OTA 升级后字体失效？**
  OTA 会更新系统自带的 XML 配置，只需重新刷入一次本模块即可基于新版本 ROM 的 XML 重新动态生成补丁。
- **支持只替换中文（仅 PingFang）或只替换英文（仅 SF Pro）吗？**
  支持！安装脚本会按实际存在的字体文件动态启用对应规则，未提供的字体家族会原样保留系统默认字体，不会导致缺失或异常。
- **遇到意外卡开机怎么办？**
  - **KernelSU**：开机亮 LOGO 时连续按 3 次音量下键触发安全模式，自动禁用所有模块即可进桌面卸载。
  - **Magisk / APatch**：通过 Recovery 删除 `/data/adb/modules/HyperOS_AppleFont_Adapter` 即可 100% 无损恢复原厂 MiSans。
- **如何验证是否真正生效？**
  在模块页点击 **「操作 / Action」**，或在终端执行：
  ```sh
  su -c "dumpsys font | grep -E 'PingFang\.ttc|SF-Pro-Display-Regular|SF-Mono-Regular' | head -n 15"
  ```

---

## 本地开发与测试

```bash
# 运行完整单元测试（含 XML 语法、优先级、幂等性、部分字体安全与打包测试）
python tests/test_adapter.py

# 构建纯开源伴侣模块 ZIP
python scripts/build.py
```

---

## 致谢与版权声明

- 感谢 [`varieget/SFFonts`](https://github.com/varieget/SFFonts) 为 Android 社区整理的经典 Magisk 苹方字体方案。
- 本项目所有代码、脚本与文档采用 [MIT License](LICENSE) 开源。
- `Apple`、`PingFang`、`San Francisco`、`SF Pro`、`SF Mono` 为 Apple Inc. 的注册商标；`HyperOS`、`MIUI`、`MiSans` 为小米科技有限责任公司的注册商标。本项目与 Apple Inc. 或小米公司无任何隶属关系。
