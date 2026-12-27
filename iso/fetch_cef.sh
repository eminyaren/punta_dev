#!/bin/bash
# Punta OS — Fetch Official CEF (Chromium Embedded Framework) Linux64 Minimal SDK
# Downloads once into iso/cef-sdk/ (gitignored) and verifies SHA-1 checksum.
#
# Usage:
#   bash iso/fetch_cef.sh            # Download latest stable linux64 minimal
#   bash iso/fetch_cef.sh --clean    # Re-download cleanly
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="$SCRIPT_DIR/cef-sdk"

if [ "${1:-}" = "--clean" ]; then
    rm -rf "$OUT_DIR"
fi

if [ -f "$OUT_DIR/Release/libcef.so" ] && [ -f "$OUT_DIR/include/capi/cef_app_capi.h" ]; then
    echo ">>> CEF SDK zaten hazir: $OUT_DIR"
    ls -lh "$OUT_DIR/Release/libcef.so"
    exit 0
fi

for tool in curl python3 tar xz sha1sum; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "HATA: Gerekli arac eksik: $tool" >&2
        exit 1
    fi
done

echo ">>> [1/3] En guncel kararli CEF Linux64 Minimal surumu sorgulaniyor..."
INDEX_JSON="$(curl -fsSL https://cef-builds.spotifycdn.com/index.json)"
read -r CEF_VER CEF_FILE CEF_SHA1 < <(python3 -c '
import json, sys
data = json.load(sys.stdin)
for v in data["linux64"]["versions"]:
    if v.get("channel") != "stable":
        continue
    for f in v.get("files", []):
        if f.get("type") == "minimal":
            print(v["cef_version"], f["name"], f["sha1"])
            sys.exit(0)
sys.exit(1)
' <<< "$INDEX_JSON")

URL="https://cef-builds.spotifycdn.com/${CEF_FILE}"
TMP_DIR="$SCRIPT_DIR/work-cef-dl"
rm -rf "$TMP_DIR"
mkdir -p "$TMP_DIR"

echo ">>> [2/3] Indiriliyor: $CEF_VER"
echo "    URL: $URL"
curl -fL --progress-bar -o "$TMP_DIR/$CEF_FILE" "$URL"

echo ">>> SHA-1 dogrulaniyor..."
echo "${CEF_SHA1}  $TMP_DIR/$CEF_FILE" | sha1sum -c -

echo ">>> [3/3] Arsive aciliyor: $OUT_DIR"
tar -xf "$TMP_DIR/$CEF_FILE" -C "$TMP_DIR"
EXTRACTED="$(find "$TMP_DIR" -maxdepth 1 -mindepth 1 -type d -name 'cef_binary_*' | head -n 1)"
if [ -z "$EXTRACTED" ] || [ ! -f "$EXTRACTED/Release/libcef.so" ]; then
    echo "HATA: CEF arsivi beklenen yapida degil." >&2
    exit 1
fi

rm -rf "$OUT_DIR"
mv "$EXTRACTED" "$OUT_DIR"
rm -rf "$TMP_DIR"

if command -v strip >/dev/null 2>&1; then
    echo ">>> Debug sembolleri temizleniyor (strip)..."
    strip --strip-unneeded "$OUT_DIR"/Release/*.so "$OUT_DIR"/Release/*.so.* 2>/dev/null || true
fi

echo "============================================================"
echo ">>> CEF SDK HAZIR: $OUT_DIR ($CEF_VER)"
ls -lh "$OUT_DIR/Release/libcef.so"
echo "============================================================"
