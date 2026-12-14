#!/usr/bin/env python3
"""
HyperOS-AppleFont-Adapter — Module ZIP Builder

Builds either:
  1. Companion Mode ZIP (default, pure open-source, ~8 KB):
     Works alongside an existing Apple font module (e.g. varieget/SFFonts) or
     fonts dropped into /sdcard/AppleFonts/.
  2. Standalone Mode ZIP (user supplies local fonts):
     Merges Apple font files from --sffonts <SFFonts.zip> or --fonts-dir <dir>
     into a single self-contained Magisk / KernelSU / APatch flashable ZIP.

Zero external dependencies (Python 3.8+ standard library only).
"""

from __future__ import annotations

import argparse
import fnmatch
import hashlib
import os
import pathlib
import struct
import sys
import zipfile
from typing import Iterable, Tuple

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
MODULE_DIR = REPO_ROOT / "module"
DEFAULT_DIST = REPO_ROOT / "dist"

ALLOWED_FONT_PATTERNS = (
    "PingFang.ttc",
    "SF-Pro-Display-*.otf",
    "SF-Mono-*.otf",
)

TEXT_EXTENSIONS = {".sh", ".awk", ".prop", ".txt", ".md", ".json"}
EXEC_NAMES = {"update-binary", "action.sh", "service.sh", "uninstall.sh"}


def read_module_version() -> str:
    prop_path = MODULE_DIR / "module.prop"
    for line in prop_path.read_text(encoding="utf-8").splitlines():
        if line.startswith("version="):
            return line.split("=", 1)[1].strip()
    return "v0.0.0"


def is_supported_font(filename: str) -> bool:
    return any(fnmatch.fnmatch(filename, pat) for pat in ALLOWED_FONT_PATTERNS)


def validate_ttc_header(name: str, data: bytes) -> str:
    if name == "PingFang.ttc" and len(data) >= 12:
        tag, _maj, _min, num_fonts = struct.unpack(">4sHHI", data[:12])
        if tag != b"ttcf":
            return f"WARNING: {name} does not start with TrueType Collection header (ttcf)"
        if num_fonts < 18:
            return f"WARNING: {name} has only {num_fonts} faces (expected 18 or 36 for SC/TC/HK)"
        return f"OK: {name} ({num_fonts} faces, {len(data) / (1024 * 1024):.1f} MB)"
    return ""


def write_zip_bytes(
    zf: zipfile.ZipFile,
    arcname: str,
    data: bytes,
    executable: bool = False,
    compress: bool = True,
) -> None:
    zi = zipfile.ZipInfo(arcname)
    zi.compress_type = zipfile.ZIP_DEFLATED if compress else zipfile.ZIP_STORED
    mode = 0o100755 if executable else 0o100644
    zi.external_attr = (mode & 0xFFFF) << 16
    zf.writestr(zi, data)


def iter_module_files() -> Iterable[Tuple[pathlib.Path, str]]:
    for path in sorted(MODULE_DIR.rglob("*")):
        if path.is_dir():
            continue
        rel = path.relative_to(MODULE_DIR).as_posix()
        yield path, rel


def sha256_file(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def build_zip(
    output_path: pathlib.Path,
    sffonts_zip: pathlib.Path | None = None,
    fonts_dir: pathlib.Path | None = None,
) -> pathlib.Path:
    if sffonts_zip and fonts_dir:
        raise ValueError("Specify only one of --sffonts or --fonts-dir, not both.")

    output_path.parent.mkdir(parents=True, exist_ok=True)
    added_fonts: list[str] = []

    with zipfile.ZipFile(output_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as out:
        # 1. Add all core module files (force LF line endings on text/script files)
        for src_path, arcname in iter_module_files():
            raw = src_path.read_bytes()
            is_text = src_path.suffix in TEXT_EXTENSIONS or src_path.name in (
                "update-binary",
                "updater-script",
            )
            if is_text:
                raw = raw.replace(b"\r\n", b"\n")
            is_exec = src_path.name in EXEC_NAMES
            write_zip_bytes(out, arcname, raw, executable=is_exec, compress=True)

        # 2. Optionally bundle user-supplied Apple fonts for Standalone mode
        if sffonts_zip:
            if not sffonts_zip.is_file():
                raise FileNotFoundError(f"SFFonts archive not found: {sffonts_zip}")
            print(f"[*] Reading fonts from {sffonts_zip} ...")
            with zipfile.ZipFile(sffonts_zip, "r") as sf:
                for info in sorted(sf.infolist(), key=lambda x: x.filename):
                    if info.is_dir():
                        continue
                    fname = pathlib.PurePosixPath(info.filename).name
                    if not is_supported_font(fname):
                        continue
                    data = sf.read(info.filename)
                    note = validate_ttc_header(fname, data)
                    if note:
                        print(f"    {note}")
                    # Store already-dense font blobs uncompressed or fast-deflated?
                    # OTF/TTC compress ~25-35% with deflate, saving ~40 MB on flashable ZIP.
                    write_zip_bytes(out, f"system/fonts/{fname}", data, executable=False, compress=True)
                    added_fonts.append(fname)

        elif fonts_dir:
            if not fonts_dir.is_dir():
                raise FileNotFoundError(f"Fonts directory not found: {fonts_dir}")
            print(f"[*] Scanning fonts in {fonts_dir} ...")
            for p in sorted(fonts_dir.rglob("*")):
                if not p.is_file():
                    continue
                if not is_supported_font(p.name):
                    continue
                if p.name in added_fonts:
                    continue
                data = p.read_bytes()
                note = validate_ttc_header(p.name, data)
                if note:
                    print(f"    {note}")
                write_zip_bytes(out, f"system/fonts/{p.name}", data, executable=False, compress=True)
                added_fonts.append(p.name)

    if (sffonts_zip or fonts_dir) and not added_fonts:
        output_path.unlink(missing_ok=True)
        raise RuntimeError(
            "No supported Apple font files found (expected PingFang.ttc, "
            "SF-Pro-Display-*.otf, or SF-Mono-*.otf)."
        )

    size_bytes = output_path.stat().st_size
    size_str = (
        f"{size_bytes / (1024 * 1024):.2f} MB"
        if size_bytes >= 1024 * 1024
        else f"{size_bytes / 1024:.1f} KB"
    )
    digest = sha256_file(output_path)

    mode_label = "Standalone" if added_fonts else "Companion (no font binaries)"
    print(f"[+] Built {mode_label} module:")
    print(f"    Output : {output_path}")
    print(f"    Size   : {size_str}")
    if added_fonts:
        print(f"    Fonts  : {len(added_fonts)} file(s)")
    print(f"    SHA256 : {digest}")
    return output_path


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Build HyperOS-AppleFont-Adapter flashable ZIP (Companion or Standalone)."
    )
    parser.add_argument(
        "--sffonts",
        type=pathlib.Path,
        default=None,
        help="Path to a local SFFonts.zip archive to merge into a Standalone ZIP.",
    )
    parser.add_argument(
        "--fonts-dir",
        type=pathlib.Path,
        default=None,
        help="Path to a local directory containing PingFang.ttc / SF-Pro-Display-*.otf / SF-Mono-*.otf.",
    )
    parser.add_argument(
        "-o",
        "--output",
        type=pathlib.Path,
        default=None,
        help="Custom output ZIP path (defaults to dist/HyperOS-AppleFont-Adapter-<ver>-<mode>.zip).",
    )
    args = parser.parse_args(argv)

    version = read_module_version()
    suffix = "standalone" if (args.sffonts or args.fonts_dir) else "companion"
    out = args.output or (DEFAULT_DIST / f"HyperOS-AppleFont-Adapter-{version}-{suffix}.zip")

    try:
        build_zip(out, sffonts_zip=args.sffonts, fonts_dir=args.fonts_dir)
    except Exception as exc:
        print(f"[!] Error: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
