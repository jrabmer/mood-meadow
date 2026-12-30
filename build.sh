#!/usr/bin/env bash
# Build PictureFace.
#   ./build.sh            -> bin/PictureFace.prg for the Forerunner 165 (debug build
#                            for simulator / sideloading)
#   ./build.sh release    -> optimized release build
#   ./build.sh iq         -> bin/PictureFace.iq for the store, with every watch in manifest.xml
#   DEVICE=fr745 ./build.sh [release]  -> bin/PictureFace-fr745.prg, same for fr165m
# The built-in ("Standard") pictures are the defaults from assets/source/.
# PICTURES=private ./build.sh uses your own pictures from assets/private/ instead.
# Environment:
#   CIQ_KEY   path to developer_key.der (default: ~/.garmin-keys/developer_key.der)
#   MONKEYC   path to monkeyc (default: first one on PATH)
set -euo pipefail
cd "$(dirname "$0")"

KEY="${CIQ_KEY:-$HOME/.garmin-keys/developer_key.der}"
MONKEYC="${MONKEYC:-monkeyc}"
DEVICE="${DEVICE:-fr165}"

if [[ ! -f "$KEY" ]]; then
    echo "Developer key not found at $KEY. Run tools/gen_key.sh or set CIQ_KEY." >&2
    exit 1
fi
if ! command -v "$MONKEYC" >/dev/null 2>&1; then
    echo "monkeyc not found. Add the Connect IQ SDK bin/ folder to PATH or set MONKEYC." >&2
    exit 1
fi

# Pictures and the files listing them are generated, not tracked in git.
# Default pictures from assets/source/, or assets/private/ with PICTURES=private.
# (On Windows "python3" can be a Microsoft Store stub, so check that it really runs.)
if [[ -z "${PYTHON:-}" ]]; then
    for candidate in python3 python py; do
        if command -v "$candidate" >/dev/null 2>&1 && "$candidate" -c "import PIL" >/dev/null 2>&1; then
            PYTHON="$candidate"
            break
        fi
    done
fi
if [[ -z "${PYTHON:-}" ]]; then
    echo "Python 3 with Pillow is needed to prepare the pictures (or set PYTHON)." >&2
    exit 1
fi
PREP=()
if [[ "${PICTURES:-}" == "private" ]]; then
    PREP+=(--private)
fi
"$PYTHON" tools/prepare_images.py "${PREP[@]}"

mkdir -p bin
EXTRA=()
if [[ "${1:-}" == "release" ]]; then
    EXTRA+=(-r)
fi
if [[ "${1:-}" == "iq" ]]; then
    "$MONKEYC" -e -r -f monkey.jungle -o bin/PictureFace.iq -y "$KEY" -w
    echo "Built bin/PictureFace.iq"
    exit 0
fi
OUT="bin/PictureFace.prg"
if [[ "$DEVICE" != "fr165" ]]; then
    OUT="bin/PictureFace-$DEVICE.prg"
fi
"$MONKEYC" -d "$DEVICE" -f monkey.jungle -o "$OUT" -y "$KEY" -w "${EXTRA[@]}"
echo "Built $OUT"
