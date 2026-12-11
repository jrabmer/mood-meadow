#!/usr/bin/env bash
# Build PictureFace for the Forerunner 165.
#   ./build.sh            -> bin/PictureFace.prg (debug build for simulator / sideloading)
#   ./build.sh release    -> optimized release build
# The built-in ("Standard") pictures are the defaults from assets/source/.
# PICTURES=private ./build.sh uses your own pictures from assets/private/ instead.
# Environment:
#   CIQ_KEY   path to developer_key.der (default: ~/.garmin-keys/developer_key.der)
#   MONKEYC   path to monkeyc (default: first one on PATH)
set -euo pipefail
cd "$(dirname "$0")"

KEY="${CIQ_KEY:-$HOME/.garmin-keys/developer_key.der}"
MONKEYC="${MONKEYC:-monkeyc}"
DEVICE="fr165"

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
"$MONKEYC" -d "$DEVICE" -f monkey.jungle -o bin/PictureFace.prg -y "$KEY" -w "${EXTRA[@]}"
echo "Built bin/PictureFace.prg"
