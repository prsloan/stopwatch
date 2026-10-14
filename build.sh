#!/usr/bin/env bash
#
# Build / run helper for the Stopwatch Connect IQ app.
#
# Usage:
#   ./build.sh build   [device]   # compile a .prg (default device: instinct3solar45mm)
#   ./build.sh run     [device]   # compile and launch in the Connect IQ simulator
#   ./build.sh devices            # list installed device ids
#
# The Connect IQ SDK is auto-detected from the Garmin SDK manager config.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

# --- Locate the Connect IQ SDK -------------------------------------------------
SDK_CFG="$HOME/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg"
if [[ -n "${CONNECTIQ_HOME:-}" ]]; then
    SDK="$CONNECTIQ_HOME"
elif [[ -f "$SDK_CFG" ]]; then
    SDK="$(tr -d '\r\n' < "$SDK_CFG")"
else
    echo "error: Connect IQ SDK not found." >&2
    echo "       Set CONNECTIQ_HOME or install via the Garmin SDK Manager." >&2
    exit 1
fi

MONKEYC="$SDK/bin/monkeyc"
MONKEYDO="$SDK/bin/monkeydo"
if [[ ! -x "$MONKEYC" ]]; then
    echo "error: monkeyc not found at $MONKEYC" >&2
    exit 1
fi

# --- Resolve the signing key ---------------------------------------------------
# Create a developer key once with:
#   openssl genrsa -out developer_key.pem 4096
#   openssl pkcs8 -topk8 -inform PEM -outform DER -in developer_key.pem \
#           -out developer_key.der -nocrypt
KEY="${DEVELOPER_KEY:-$ROOT/developer_key.der}"

# --- Arguments -----------------------------------------------------------------
ACTION="${1:-build}"
DEVICE="${2:-instinct3solar45mm}"

OUT_DIR="$ROOT/bin"
mkdir -p "$OUT_DIR"
PRG="$OUT_DIR/stopwatch-$DEVICE.prg"

build_prg() {
    if [[ ! -f "$KEY" ]]; then
        echo "error: signing key not found at $KEY" >&2
        echo "       Generate one (see comments in this script) or set DEVELOPER_KEY." >&2
        exit 1
    fi
    echo ">> Building $DEVICE ..."
    "$MONKEYC" -f monkey.jungle -o "$PRG" -d "$DEVICE" -y "$KEY" -w
    echo ">> Built $PRG"
}

case "$ACTION" in
    build)
        build_prg
        ;;
    run)
        build_prg
        echo ">> Launching simulator ($DEVICE) ..."
        "$MONKEYDO" "$PRG" "$DEVICE"
        ;;
    devices)
        ls "$SDK/../Devices" 2>/dev/null || ls "$HOME/Library/Application Support/Garmin/ConnectIQ/Devices"
        ;;
    *)
        echo "usage: $0 {build|run|devices} [device]" >&2
        exit 2
        ;;
esac
