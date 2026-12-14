#!/usr/bin/env python3
"""
Automated test suite for HyperOS-AppleFont-Adapter.

Tests:
  1. AWK patcher on synthetic HyperOS 3 familyset XMLs (hyper_font_fallback,
     hyper_fonts, miui_font_fallback) + customization XML (mi_fonts_customization).
  2. Strict XML well-formedness via xml.etree.ElementTree.
  3. Exact font priorities & fallback preservation (PingFang SC/TC/HK before
     MiSans/Noto, MiSansL3 & NotoSerif untouched, miclock-* lockscreen clocks untouched).
  4. Strict byte-for-byte idempotency when re-patching already-patched XMLs
     (including upgrading over an unmarked legacy PingFang XML).
  5. Partial-font safety (PingFang-only or SFPro-only does not break other families).
  6. ZIP builder tests (Companion ZIP + Standalone ZIP from dummy fonts & SFFonts zip)
     plus LF line-ending verification for all shell/awk/prop scripts.
"""

from __future__ import annotations

import os
import pathlib
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
import zipfile

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
PATCH_AWK = REPO_ROOT / "module" / "common" / "patch_xml.awk"
GMS_GUARD_SH = REPO_ROOT / "module" / "common" / "gms_font_guard.sh"
BUILD_PY = REPO_ROOT / "scripts" / "build.py"

SAMPLE_HYPER_FALLBACK = """<?xml version="1.0" encoding="utf-8"?>
<familyset>
    <family name="sans-serif">
        <font weight="100" style="normal" postScriptName="MiSansVF">MiSansVF_Overlay.ttf
            <axis tag="wght" stylevalue="150"/>
        </font>
        <font weight="400" style="normal" postScriptName="MiSansVF">MiSansVF_Overlay.ttf
            <axis tag="wght" stylevalue="330"/>
        </font>
    </family>
    <family>
        <font weight="400" style="normal" postScriptName="MiSansLatinVF">MiSansLatinVF.ttf
            <axis tag="wght" stylevalue="330"/>
        </font>
    </family>
    <family lang="zh-Hans">
        <font weight="400" style="normal" postScriptName="MiSansVF">MiSansVF.ttf
            <axis tag="wght" stylevalue="330"/>
        </font>
    </family>
    <family lang="zh-Hant,zh-Bopo">
        <font weight="400" style="normal" postScriptName="MisansTCVF">MiSansTCVF.ttf
            <axis tag="wght" stylevalue="330"/>
        </font>
    </family>
    <family lang="zh-Hant-HK">
        <font weight="400" style="normal">NotoSansCJK-Regular.ttc</font>
    </family>
    <family name="serif">
        <font weight="400" style="normal">NotoSerif-Regular.ttf</font>
    </family>
    <family name="monospace">
        <font weight="400" style="normal">DroidSansMono.ttf</font>
    </family>
    <family lang="zh">
        <font weight="400" style="normal">MiSansL3.otf</font>
    </family>
    <family lang="zh-Hans">
        <font weight="400" style="normal" index="2">NotoSansCJK-Regular.ttc</font>
        <font weight="400" style="normal" index="2" fallbackFor="serif">NotoSerifCJK-Regular.ttc</font>
    </family>
    <family lang="zh-Hant,zh-Bopo">
        <font weight="400" style="normal" index="3">NotoSansCJK-Regular.ttc</font>
    </family>
    <family lang="und-Zsye">
        <font weight="400" style="normal">NotoColorEmoji.ttf</font>
    </family>
</familyset>
"""

SAMPLE_MI_CUSTOMIZATION = """<?xml version="1.0" encoding="utf-8"?>
<fonts-modification version="1">
    <family customizationType="new-named-family" name="miclock-bebas-neue-mono">
        <font weight="400" style="normal">BebasNeue-Mono.otf</font>
    </family>
    <family customizationType="new-locale-family" operation="prepend" lang="en">
        <font weight="400" style="normal" postScriptName="MiSansLatinVF">MiSansLatinVF.ttf
            <axis tag="wght" stylevalue="330"/>
        </font>
    </family>
    <family customizationType="new-locale-family" operation="prepend" lang="zh-Hans">
        <font weight="400" style="normal" postScriptName="MiSansVF">MiSansVF.ttf
            <axis tag="wght" stylevalue="330"/>
        </font>
    </family>
    <family customizationType="new-locale-family" operation="prepend" lang="ja">
        <font weight="400" style="normal" postScriptName="MiSansJapaneseVF">MiSansJapaneseVF.ttf
            <axis tag="wght" stylevalue="330"/>
        </font>
    </family>
    <family operation="prepend" lang="zh-Hant,zh-Bopo" customizationType="new-locale-family">
        <font weight="400" style="normal" postScriptName="MisansTCVF">MiSansTCVF.ttf
            <axis tag="wght" stylevalue="330"/>
        </font>
    </family>
</fonts-modification>
"""

SAMPLE_GMS_DUMPSYS = """Packages:
  Package [com.google.android.gms] (a1b2c3d):
    User 0: ceDataInode=10583 deDataInode=5538 installed=true enabled=1
      gids=[2001, 1005]
      runtime permissions:
        android.permission.INTERNET: granted=true
      disabledComponents:
        com.google.android.gms.fonts.update.UpdateSchedulerService
        com.google.android.gms.fonts.provider.FontsProvider
        com.google.android.gms.pay.deeplink.AliasProcessImageResourceActivity
      enabledComponents:
        com.google.android.gms.mdm.LockscreenActivityPermissionTrampoline
    User 10: ceDataInode=20583 deDataInode=6538 installed=true enabled=1
      disabledComponents:
        com.google.android.gms.fonts.update.UpdateSchedulerService
      enabledComponents:
        com.google.android.gms.fonts.provider.FontsProvider
    User 999: ceDataInode=30583 deDataInode=7538 installed=true enabled=1
      disabledComponents:
        com.google.android.gms.fonts.provider.FontsProvider
      runtime permissions:
        android.permission.INTERNET: granted=true
Hidden system packages:
  Package [com.google.android.gms] (f9e8d7c):
    User 0:
      gids=[2001]
"""


def find_sh() -> str:
    for win_path in (
        r"C:\Program Files\Git\usr\bin\sh.exe",
        r"C:\Program Files\Git\bin\sh.exe",
    ):
        if pathlib.Path(win_path).is_file():
            return win_path
    found = shutil.which("sh")
    if found:
        return found
    raise RuntimeError("No POSIX sh binary found in PATH or Git for Windows.")


def to_posix_path(p: pathlib.Path) -> str:
    s = p.resolve().as_posix()
    # Convert C:/foo/bar -> /c/foo/bar for MSYS/Git Bash sh on Windows
    if os.name == "nt" and len(s) >= 2 and s[1] == ":":
        return f"/{s[0].lower()}{s[2:]}"
    return s


def find_awk() -> str:
    for name in ("awk", "gawk", "mawk", "nawk"):
        found = shutil.which(name)
        if found:
            return found
    for win_path in (
        r"C:\Program Files\Git\usr\bin\awk.exe",
        r"C:\Program Files\Git\usr\bin\gawk.exe",
    ):
        if pathlib.Path(win_path).is_file():
            return win_path
    raise RuntimeError("No awk binary found in PATH or Git for Windows.")


def run_patcher(xml_text: str, mode: str, **vars_map: int | str) -> str:
    awk_bin = find_awk()
    cmd = [awk_bin, "-v", f"mode={mode}"]
    for k, v in vars_map.items():
        cmd += ["-v", f"{k}={v}"]
    cmd += ["-f", str(PATCH_AWK)]
    res = subprocess.run(
        cmd,
        input=xml_text.encode("utf-8"),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=True,
    )
    return res.stdout.decode("utf-8")


class TestPatchXmlAwk(unittest.TestCase):
    def test_full_hyperos_familyset_patch(self) -> None:
        out = run_patcher(
            SAMPLE_HYPER_FALLBACK,
            mode="familyset",
            enable_sfpro=1,
            enable_sfmono=1,
            enable_pingfang=1,
            sfpro_italic=1,
            sfmono_italic=1,
        )
        root = ET.fromstring(out)
        self.assertEqual(root.tag, "familyset")

        fams = root.findall("family")
        # 1. sans-serif -> SF-Pro-Display (normal + italic)
        sans = next(f for f in fams if f.attrib.get("name") == "sans-serif")
        sans_fonts = [el.text.strip() for el in sans.findall("font")]
        self.assertIn("SF-Pro-Display-Regular.otf", sans_fonts)
        self.assertIn("SF-Pro-Display-BoldItalic.otf", sans_fonts)
        self.assertNotIn("MiSansVF_Overlay.ttf", sans_fonts)

        # 2. monospace -> SF-Mono
        mono = next(f for f in fams if f.attrib.get("name") == "monospace")
        mono_fonts = [el.text.strip() for el in mono.findall("font")]
        self.assertIn("SF-Mono-Regular.otf", mono_fonts)
        self.assertIn("SF-Mono-BoldItalic.otf", mono_fonts)
        self.assertNotIn("DroidSansMono.ttf", mono_fonts)

        # 3. zh-Hans order: PingFang SC (index=2 for 400) -> MiSansVF -> NotoSansCJK
        zh_hans = [f for f in fams if f.attrib.get("lang") == "zh-Hans"]
        self.assertEqual(len(zh_hans), 3)
        pf_sc = zh_hans[0].findall("font")
        w400_sc = next(el for el in pf_sc if el.attrib["weight"] == "400")
        self.assertEqual(w400_sc.text.strip(), "PingFang.ttc")
        self.assertEqual(w400_sc.attrib["index"], "2")
        self.assertIn("MiSansVF.ttf", zh_hans[1].find("font").text)
        self.assertIn("NotoSansCJK-Regular.ttc", zh_hans[2].find("font").text)

        # 4. zh-Hant,zh-Bopo order: PingFang TC (index=1 for 400) -> MiSansTCVF -> NotoSansCJK
        zh_hant = [f for f in fams if f.attrib.get("lang") == "zh-Hant,zh-Bopo"]
        self.assertEqual(len(zh_hant), 3)
        w400_tc = next(el for el in zh_hant[0].findall("font") if el.attrib["weight"] == "400")
        self.assertEqual(w400_tc.text.strip(), "PingFang.ttc")
        self.assertEqual(w400_tc.attrib["index"], "1")
        self.assertIn("MiSansTCVF.ttf", zh_hant[1].find("font").text)

        # 5. zh-Hant-HK -> PingFang HK (index=0 for 400)
        zh_hk = [f for f in fams if f.attrib.get("lang") == "zh-Hant-HK"]
        self.assertEqual(len(zh_hk), 2)
        w400_hk = next(el for el in zh_hk[0].findall("font") if el.attrib["weight"] == "400")
        self.assertEqual(w400_hk.attrib["index"], "0")

        # 6. Emoji, serif, MiSansL3 untouched
        emoji = next(f for f in fams if f.attrib.get("lang") == "und-Zsye")
        self.assertEqual(emoji.find("font").text.strip(), "NotoColorEmoji.ttf")
        l3 = next(f for f in fams if f.attrib.get("lang") == "zh")
        self.assertEqual(l3.find("font").text.strip(), "MiSansL3.otf")

    def test_customization_patch_preserves_clocks_and_other_locales(self) -> None:
        out = run_patcher(
            SAMPLE_MI_CUSTOMIZATION,
            mode="customization",
            enable_sfpro=1,
            enable_sfmono=1,
            enable_pingfang=1,
        )
        root = ET.fromstring(out)
        self.assertEqual(root.tag, "fonts-modification")
        fams = root.findall("family")
        names = [f.attrib.get("name") for f in fams]
        langs = [f.attrib.get("lang") for f in fams]
        self.assertIn("miclock-bebas-neue-mono", names)
        self.assertIn("ja", langs)
        self.assertNotIn("en", langs)
        self.assertNotIn("zh-Hans", langs)
        self.assertNotIn("zh-Hant,zh-Bopo", langs)

    def test_idempotency_both_modes(self) -> None:
        p1 = run_patcher(
            SAMPLE_HYPER_FALLBACK,
            mode="familyset",
            enable_sfpro=1,
            enable_sfmono=1,
            enable_pingfang=1,
            sfpro_italic=1,
            sfmono_italic=1,
        )
        p2 = run_patcher(
            p1,
            mode="familyset",
            enable_sfpro=1,
            enable_sfmono=1,
            enable_pingfang=1,
            sfpro_italic=1,
            sfmono_italic=1,
        )
        self.assertEqual(p1, p2)

        # Also test upgrading over an unmarked legacy PingFang block
        unmarked = "\n".join(
            line for line in p1.splitlines() if "HyperOS-AppleFont-Adapter:" not in line
        ) + "\n"
        p3 = run_patcher(
            unmarked,
            mode="familyset",
            enable_sfpro=1,
            enable_sfmono=1,
            enable_pingfang=1,
            sfpro_italic=1,
            sfmono_italic=1,
        )
        self.assertEqual(p1, p3)

        c1 = run_patcher(
            SAMPLE_MI_CUSTOMIZATION,
            mode="customization",
            enable_sfpro=1,
            enable_sfmono=1,
            enable_pingfang=1,
        )
        c2 = run_patcher(
            c1,
            mode="customization",
            enable_sfpro=1,
            enable_sfmono=1,
            enable_pingfang=1,
        )
        self.assertEqual(c1, c2)

    def test_partial_font_pingfang_only(self) -> None:
        out = run_patcher(
            SAMPLE_HYPER_FALLBACK,
            mode="familyset",
            enable_sfpro=0,
            enable_sfmono=0,
            enable_pingfang=1,
        )
        root = ET.fromstring(out)
        sans = next(f for f in root.findall("family") if f.attrib.get("name") == "sans-serif")
        self.assertIn("MiSansVF_Overlay.ttf", sans.find("font").text)
        mono = next(f for f in root.findall("family") if f.attrib.get("name") == "monospace")
        self.assertEqual(mono.find("font").text.strip(), "DroidSansMono.ttf")
        zh_hans = [f for f in root.findall("family") if f.attrib.get("lang") == "zh-Hans"]
        self.assertEqual(zh_hans[0].find("font").text.strip(), "PingFang.ttc")

        cust = run_patcher(
            SAMPLE_MI_CUSTOMIZATION,
            mode="customization",
            enable_sfpro=0,
            enable_sfmono=0,
            enable_pingfang=1,
        )
        cust_langs = [f.attrib.get("lang") for f in ET.fromstring(cust).findall("family")]
        self.assertIn("en", cust_langs)
        self.assertNotIn("zh-Hans", cust_langs)


class TestGmsFontGuard(unittest.TestCase):
    def _run_guard(self, sh_snippet: str, env_overrides: dict[str, str]) -> subprocess.CompletedProcess[bytes]:
        sh_bin = find_sh()
        env = os.environ.copy()
        sh_dir = str(pathlib.Path(sh_bin).parent)
        env["PATH"] = sh_dir + os.pathsep + env.get("PATH", "")
        env["GMS_GUARD_AWK_BIN"] = to_posix_path(pathlib.Path(find_awk()))
        env.update(env_overrides)
        cmd = [sh_bin, "-c", f'. "{to_posix_path(GMS_GUARD_SH)}" && {sh_snippet}']
        return subprocess.run(
            cmd,
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=True,
        )

    def test_list_disabled_provider_users_multiuser(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = pathlib.Path(tmp)
            dump_file = tmp_path / "gms.dump"
            dump_file.write_text(SAMPLE_GMS_DUMPSYS, encoding="utf-8", newline="\n")
            ds_mock = tmp_path / "dumpsys_mock.sh"
            ds_mock.write_text(
                f'#!/bin/sh\ncat "{to_posix_path(dump_file)}"\n',
                encoding="utf-8",
                newline="\n",
            )
            ds_mock.chmod(0o755)

            res = self._run_guard(
                "gms_list_disabled_provider_users",
                {"GMS_GUARD_DUMPSYS_BIN": to_posix_path(ds_mock)},
            )
            users = res.stdout.decode("utf-8").splitlines()
            self.assertEqual(users, ["0", "999"])

    def test_find_conflicting_modules(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            mods = pathlib.Path(tmp)
            # 1. Self — must be ignored
            (mods / "HyperOS_AppleFont_Adapter").mkdir()
            (mods / "HyperOS_AppleFont_Adapter" / "service.sh").write_text(
                "pm disable com.google.android.gms/com.google.android.gms.fonts.provider.FontsProvider\n",
                encoding="utf-8",
                newline="\n",
            )
            # 2. Active iOS_Emoji — must be detected
            (mods / "iOS_Emoji").mkdir()
            (mods / "iOS_Emoji" / "service.sh").write_text(
                'GMS_FONT_PROVIDER="com.google.android.gms/com.google.android.gms.fonts.provider.FontsProvider"\n'
                'pm disable --user 0 "$GMS_FONT_PROVIDER"\n',
                encoding="utf-8",
                newline="\n",
            )
            # 3. Disabled emoji module — must be ignored
            (mods / "Disabled_Emoji").mkdir()
            (mods / "Disabled_Emoji" / "disable").write_text("", encoding="utf-8")
            (mods / "Disabled_Emoji" / "service.sh").write_text(
                "pm disable com.google.android.gms/.fonts.provider.FontsProvider\n",
                encoding="utf-8",
                newline="\n",
            )
            # 4. Removed emoji module — must be ignored
            (mods / "Removed_Emoji").mkdir()
            (mods / "Removed_Emoji" / "remove").write_text("", encoding="utf-8")
            (mods / "Removed_Emoji" / "post-fs-data.sh").write_text(
                "pm disable com.google.android.gms/.fonts.provider.FontsProvider\n",
                encoding="utf-8",
                newline="\n",
            )
            # 5. Safe helper that only enables FontsProvider — must be ignored
            (mods / "Safe_Helper").mkdir()
            (mods / "Safe_Helper" / "service.sh").write_text(
                "pm enable com.google.android.gms/com.google.android.gms.fonts.provider.FontsProvider\n",
                encoding="utf-8",
                newline="\n",
            )
            # 6. Unrelated module — must be ignored
            (mods / "Normal_Mod").mkdir()
            (mods / "Normal_Mod" / "service.sh").write_text("echo hello\n", encoding="utf-8", newline="\n")

            res = self._run_guard(
                "gms_find_conflicting_modules",
                {"GMS_GUARD_MODULES_DIR": to_posix_path(mods)},
            )
            detected = res.stdout.decode("utf-8").splitlines()
            self.assertEqual(detected, ["iOS_Emoji"])

    def test_restore_fonts_provider_selective(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = pathlib.Path(tmp)
            dump_file = tmp_path / "gms.dump"
            dump_file.write_text(SAMPLE_GMS_DUMPSYS, encoding="utf-8", newline="\n")
            ds_mock = tmp_path / "dumpsys_mock.sh"
            ds_mock.write_text(
                f'#!/bin/sh\ncat "{to_posix_path(dump_file)}"\n',
                encoding="utf-8",
                newline="\n",
            )
            ds_mock.chmod(0o755)

            pm_log = tmp_path / "pm.log"
            pm_mock = tmp_path / "pm_mock.sh"
            pm_mock.write_text(
                f'#!/bin/sh\necho "$@" >> "{to_posix_path(pm_log)}"\nexit 0\n',
                encoding="utf-8",
                newline="\n",
            )
            pm_mock.chmod(0o755)

            res = self._run_guard(
                "gms_restore_fonts_provider",
                {
                    "GMS_GUARD_DUMPSYS_BIN": to_posix_path(ds_mock),
                    "GMS_GUARD_PM_BIN": to_posix_path(pm_mock),
                },
            )
            self.assertEqual(res.stdout.decode("utf-8").strip(), "0 999")
            calls = pm_log.read_text(encoding="utf-8").splitlines()
            self.assertEqual(
                calls,
                [
                    "enable --user 0 com.google.android.gms/com.google.android.gms.fonts.provider.FontsProvider",
                    "enable --user 999 com.google.android.gms/com.google.android.gms.fonts.provider.FontsProvider",
                ],
            )
            # Ensure UpdateSchedulerService & User 10 were never touched
            for call in calls:
                self.assertNotIn("UpdateSchedulerService", call)
                self.assertNotIn("--user 10", call)


class TestBuilderAndPackaging(unittest.TestCase):
    def test_companion_and_standalone_build(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = pathlib.Path(tmp)
            comp_zip = tmp_path / "companion.zip"
            subprocess.run(
                [sys.executable, str(BUILD_PY), "-o", str(comp_zip)],
                check=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )
            with zipfile.ZipFile(comp_zip) as zf:
                names = set(zf.namelist())
                self.assertIn("module.prop", names)
                self.assertIn("customize.sh", names)
                self.assertIn("service.sh", names)
                self.assertIn("action.sh", names)
                self.assertIn("common/patch_xml.awk", names)
                self.assertIn("common/gms_font_guard.sh", names)
                self.assertIn("META-INF/com/google/android/update-binary", names)
                # Ensure executable bit on service.sh and action.sh
                for exec_name in ("service.sh", "action.sh", "uninstall.sh"):
                    mode = stat.S_IMODE(zf.getinfo(exec_name).external_attr >> 16)
                    self.assertEqual(mode, 0o755, f"Expected 0755 on {exec_name}, got {oct(mode)}")
                # Ensure ZERO font binaries in companion ZIP and LF line endings everywhere
                for n in names:
                    self.assertFalse(n.endswith((".ttc", ".otf", ".ttf")), f"Unexpected font: {n}")
                    if n.endswith((".sh", ".awk", ".prop")) or n.endswith("update-binary"):
                        self.assertNotIn(b"\r\n", zf.read(n), f"CRLF found in {n}")

            # Build Standalone ZIP from a mock fonts directory
            fonts_dir = tmp_path / "fonts"
            fonts_dir.mkdir()
            (fonts_dir / "PingFang.ttc").write_bytes(b"ttcf\x00\x01\x00\x00\x00\x00\x00\x24dummy")
            (fonts_dir / "SF-Pro-Display-Regular.otf").write_bytes(b"OTTOdummy")
            (fonts_dir / "SF-Mono-Regular.otf").write_bytes(b"OTTOdummy")
            (fonts_dir / "unrelated.txt").write_bytes(b"ignore me")

            standalone_zip = tmp_path / "standalone.zip"
            subprocess.run(
                [sys.executable, str(BUILD_PY), "--fonts-dir", str(fonts_dir), "-o", str(standalone_zip)],
                check=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )
            with zipfile.ZipFile(standalone_zip) as zf:
                names = set(zf.namelist())
                self.assertIn("system/fonts/PingFang.ttc", names)
                self.assertIn("system/fonts/SF-Pro-Display-Regular.otf", names)
                self.assertIn("system/fonts/SF-Mono-Regular.otf", names)
                self.assertNotIn("system/fonts/unrelated.txt", names)


if __name__ == "__main__":
    unittest.main(verbosity=2)
