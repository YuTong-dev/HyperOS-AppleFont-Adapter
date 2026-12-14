#!/usr/bin/env sh
# Build HyperOS-AppleFont-Adapter flashable ZIP on Linux / macOS.
# Usage:
#   ./scripts/build.sh
#   ./scripts/build.sh --sffonts /path/to/SFFonts.zip
#   ./scripts/build.sh --fonts-dir /path/to/AppleFonts

set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"

if command -v python3 >/dev/null 2>&1; then
    exec python3 "$SCRIPT_DIR/build.py" "$@"
elif command -v python >/dev/null 2>&1; then
    exec python "$SCRIPT_DIR/build.py" "$@"
else
    echo "Error: Python 3 is required to run scripts/build.py." >&2
    exit 1
fi
