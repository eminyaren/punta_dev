#!/bin/bash
# Install OS7 Gemini Plymouth Boot Splash Theme
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
THEME_DST="/usr/share/plymouth/themes/os7-gemini"

if [ ! -f "$SCRIPT_DIR/os7-gemini/logo.png" ] || [ ! -f "$SCRIPT_DIR/os7-gemini/bar_bg.png" ]; then
    python3 "$SCRIPT_DIR/generate_assets.py"
fi

mkdir -p "$THEME_DST"
cp -f "$SCRIPT_DIR/os7-gemini/os7-gemini.plymouth" "$THEME_DST/"
cp -f "$SCRIPT_DIR/os7-gemini/os7-gemini.script" "$THEME_DST/"
cp -f "$SCRIPT_DIR/os7-gemini/"*.png "$THEME_DST/"
chmod 644 "$THEME_DST/"*

if command -v plymouth-set-default-theme >/dev/null 2>&1; then
    plymouth-set-default-theme -R os7-gemini || true
fi

if [ -f /etc/default/grub ]; then
    if grep -q '^GRUB_CMDLINE_LINUX_DEFAULT=' /etc/default/grub; then
        grep -q 'splash' /etc/default/grub || \
            sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT="\(.*\)"/GRUB_CMDLINE_LINUX_DEFAULT="\1 quiet splash"/' /etc/default/grub
    else
        echo 'GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"' >> /etc/default/grub
    fi
    command -v update-grub >/dev/null 2>&1 && update-grub || true
fi

echo ">>> OS7 Gemini Plymouth boot splash installed."
