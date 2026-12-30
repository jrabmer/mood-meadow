#!/usr/bin/env bash
# Build PictureFace.
#   ./build.sh            -> bin/PictureFace.prg for the Forerunner 165 (debug build
#                            for simulator / sideloading)
#   ./build.sh release    -> optimized release build
#   ./build.sh iq         -> bin/PictureFace.iq for the store, with every watch in manifest.xml
#   DEVICE=fr745 ./build.sh [release]  -> bin/PictureFace-fr745.prg, same for fr165m
#   VARIANT=store ./build.sh [...]     -> the public store app instead of the private beta
#                            (own app id, name and settings), in bin/Store*.prg / .iq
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
VARIANT="${VARIANT:-beta}"
JUNGLE="monkey.jungle"
NAME="PictureFace"
if [[ "$VARIANT" == "store" ]]; then
    JUNGLE="monkey.jungle;store.jungle"
    NAME="Store"
    if [[ "${PICTURES:-}" == "private" ]]; then
        echo "The public store app must not contain private pictures." >&2
        exit 1
    fi
elif [[ "$VARIANT" != "beta" ]]; then
    echo "VARIANT must be beta or store." >&2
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
    "$MONKEYC" -e -r -f "$JUNGLE" -o "bin/$NAME.iq" -y "$KEY" -w
    echo "Built bin/$NAME.iq"
    exit 0
fi
OUT="bin/$NAME.prg"
if [[ "$DEVICE" != "fr165" ]]; then
    OUT="bin/$NAME-$DEVICE.prg"
fi
"$MONKEYC" -d "$DEVICE" -f "$JUNGLE" -o "$OUT" -y "$KEY" -w "${EXTRA[@]}"
echo "Built $OUT"
