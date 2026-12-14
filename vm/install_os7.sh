#!/bin/bash
set -euo pipefail
# OS7 Gemini - Kalıcı Sistem Kurulumu (Standalone)

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_ROOT="${OS7_SRC_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"
if [ -f /usr/share/GNUstep/Makefiles/GNUstep.sh ]; then
    set +u
    . /usr/share/GNUstep/Makefiles/GNUstep.sh
    set -euo pipefail
fi

# OS7Auth (os7-askpass) kullanıldığı için lxpolkit artık kurulmaz.

if ! command -v picom >/dev/null 2>&1; then
    echo ">>> [0.5/5] Hafif X11 kompozitör (picom) kuruluyor..."
    [ -f /var/lib/apt/lists ] && rm -f /var/lib/apt/lists
    [ -f /var/cache/apt/archives ] && rm -f /var/cache/apt/archives
    mkdir -p /var/lib/apt/lists/partial /var/cache/apt/archives/partial
    apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y picom
fi

mkdir -p /usr/local/share/os7
cat > /usr/local/share/os7/picom.conf <<'EOF'
vsync = false;
use-damage = false;
unredir-if-possible = false;
detect-client-opacity = true;

shadow = true;
shadow-radius = 16;
shadow-offset-x = -12;
shadow-offset-y = -10;
shadow-opacity = 0.55;
shadow-exclude = [
    "class_g = 'MenuServer'",
    "class_g = 'OS7MenuServer'",
    "name = 'OS7Desktop'",
    "x = 0 && y = 0 && width >= 1000 && height >= 700",
    "_NET_WM_WINDOW_TYPE@:a = '_NET_WM_WINDOW_TYPE_DESKTOP'"
];

fading = false;
EOF

if ! command -v mpv >/dev/null 2>&1; then
    echo ">>> [0.6/5] Medya motoru (mpv) kuruluyor..."
    apt-get update -qq 2>/dev/null && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq mpv >/dev/null 2>&1 || true
fi

echo ">>> [1/5] os7wm derlenip /usr/local/bin/os7wm olarak kuruluyor..."
cd "$SRC_ROOT/os7wm" && make clean && make && make install

echo ">>> [1.5/5] OS7Auth (os7-askpass) derlenip kuruluyor..."
cd "$SRC_ROOT/OS7Auth" && make clean && make && make install

echo ">>> [2/5] OS7Theme derlenip kuruluyor..."
cd "$SRC_ROOT/OS7Theme" && make clean && make && make install

echo ">>> [3/5] Punta Temel Sistem Servisleri (/Library/CoreServices) ve Uygulamalar (/Applications) kuruluyor..."
mkdir -p /Applications /Library/CoreServices /usr/local/lib/GNUstep/Applications
for pair in OS7MenuServer:MenuServer OS7Dock:Dock OS7Finder:Lighthouse OS7Greeter:Greeter; do
    src_dir="${pair%%:*}"
    app="${pair##*:}"
    echo "  -> [CoreServices] $app ($src_dir)"
    cd "$SRC_ROOT/$src_dir"
    make clean
    make
    make GNUSTEP_INSTALLATION_DOMAIN=LOCAL GNUSTEP_LOCAL_APPS=/Library/CoreServices install
    if [ ! -x "/Library/CoreServices/$app.app/$app" ]; then
        echo "HATA: $app derlenemedi veya /Library/CoreServices/$app.app/$app kurulamadi!" >&2
        exit 1
    fi
    rm -rf "/Applications/$src_dir.app" "/Applications/$app.app" \
           "/Library/CoreServices/$src_dir.app" \
           "/usr/local/lib/GNUstep/Applications/$src_dir.app" \
           "/usr/local/lib/GNUstep/Applications/$app.app" 2>/dev/null || true
    ln -sfn "/Library/CoreServices/$app.app" "/usr/local/lib/GNUstep/Applications/$app.app"
done
for pair in OS7Web:Web OS7Activity:Activity OS7Notes:Notes OS7Terminal:Terminal OS7Settings:Settings OS7Preview:Preview OS7Screenshot:Screenshot OS7Archive:Archive OS7Player:Player OS7Software:Software OS7Calendar:Calendar OS7Installer:Installer OS7DiskUtility:DiskUtility; do
    src_dir="${pair%%:*}"
    app="${pair##*:}"
    echo "  -> [Applications] $app ($src_dir)"
    cd "$SRC_ROOT/$src_dir"
    make clean
    make
    make GNUSTEP_INSTALLATION_DOMAIN=LOCAL GNUSTEP_LOCAL_APPS=/Applications install
    if [ ! -x "/Applications/$app.app/$app" ]; then
        echo "HATA: $app derlenemedi veya /Applications/$app.app/$app kurulamadi!" >&2
        exit 1
    fi
    rm -rf "/Applications/$src_dir.app" \
           "/usr/local/lib/GNUstep/Applications/$src_dir.app" \
           "/usr/local/lib/GNUstep/Applications/$app.app" 2>/dev/null || true
    ln -sfn "/Applications/$app.app" "/usr/local/lib/GNUstep/Applications/$app.app"
done
if [ -f "$SRC_ROOT/OS7Installer/punta-install-backend" ]; then
    install -d /usr/local/sbin
    install -m 755 "$SRC_ROOT/OS7Installer/punta-install-backend" /usr/local/sbin/punta-install-backend
fi

echo ">>> [4/5] OS7PrefPanes (OS7Settings modülleri) derlenip kuruluyor..."
cd "$SRC_ROOT/OS7PrefPanes" && make clean && make && make install

echo ">>> [4.5/5] Punta dizin düzeni (/Applications, /Library, /Users, /Volumes) oluşturuluyor..."
mkdir -p /Applications /Library /Library/Preferences /Users /Volumes
chmod 0755 /Library/Preferences /Users 2>/dev/null || true
chmod 1777 /Volumes 2>/dev/null || true
ln -sfn / /Volumes/Punta 2>/dev/null || true
if [ -f /etc/default/useradd ]; then
    sed -i 's|^#*HOME=.*|HOME=/Users|' /etc/default/useradd
fi
for appdir in /usr/local/lib/GNUstep/Applications /usr/lib/GNUstep/Applications /usr/lib/x86_64-linux-gnu/GNUstep/Applications; do
    if [ -d "$appdir" ]; then
        for appbundle in "$appdir"/*.app; do
            [ -e "$appbundle" ] || continue
            bname=$(basename "$appbundle")
            case "$bname" in
                SystemPreferences.app|GSSpeechServer.app|GSSpeechRecognitionServer.app|Dock.app|Lighthouse.app|Greeter.app|MenuServer.app|OS7Dock.app|OS7Finder.app|OS7Greeter.app|OS7MenuServer.app)
                    continue ;;
            esac
            [ -e "/Applications/$bname" ] || ln -sfn "$appbundle" "/Applications/$bname"
        done
    fi
done
ln -sfn /usr/local/lib/GNUstep/Bundles /Library/PreferencePanes
ln -sfn /usr/local/lib/GNUstep/Themes /Library/Themes
mkdir -p /Library/Wallpapers
if [ -d "$SRC_ROOT/OS7PrefPanes/OS7Wallpaper/wallpapers" ]; then
    cp -f "$SRC_ROOT/OS7PrefPanes/OS7Wallpaper/wallpapers"/*.png /Library/Wallpapers/ 2>/dev/null || true
fi
mkdir -p /Library/Icons/symbols /Library/Icons/desktop /Library/UserPictures /Library/UserPictures/presets /Library/Fonts /Library/Localization
chmod 755 /Library/Icons /Library/Icons/symbols /Library/Icons/desktop /Library/UserPictures /Library/UserPictures/presets /Library/Fonts /Library/Localization 2>/dev/null || true
if [ -d "$SRC_ROOT/OS7Localization" ]; then
    cp -f "$SRC_ROOT/OS7Localization"/*.strings /Library/Localization/ 2>/dev/null || true
    chmod 644 /Library/Localization/*.strings 2>/dev/null || true
fi
if [ -d "$SRC_ROOT/user profile presets" ]; then
    cp -f "$SRC_ROOT/user profile presets"/*.png /Library/UserPictures/presets/ 2>/dev/null || true
    chmod 644 /Library/UserPictures/presets/*.png 2>/dev/null || true
fi
if [ -d "$SRC_ROOT/OS7Fonts" ]; then
    cp -f "$SRC_ROOT/OS7Fonts"/*.ttf /Library/Fonts/ 2>/dev/null || true
    [ -f "$SRC_ROOT/OS7Fonts/os7-fonts.conf" ] && cp -f "$SRC_ROOT/OS7Fonts/os7-fonts.conf" /etc/fonts/local.conf 2>/dev/null || true
    fc-cache -f /Library/Fonts 2>/dev/null || true
fi
if [ -d "$SRC_ROOT/OS7Icons/png" ]; then
    cp -f "$SRC_ROOT/OS7Icons/png"/*.png /Library/Icons/ 2>/dev/null || true
fi
if [ -d "$SRC_ROOT/OS7Icons/symbols" ]; then
    cp -f "$SRC_ROOT/OS7Icons/symbols"/*.png /Library/Icons/symbols/ 2>/dev/null || true
fi
if [ -d "$SRC_ROOT/OS7Icons/desktop" ]; then
    cp -f "$SRC_ROOT/OS7Icons/desktop"/*.png /Library/Icons/desktop/ 2>/dev/null || true
fi
if [ -d "$SRC_ROOT/Punta Icons" ]; then
    for _sz in 48x48 96x96 192x192 brand; do
        if [ -d "$SRC_ROOT/Punta Icons/$_sz" ]; then
            mkdir -p "/Library/Icons/$_sz"
            cp -f "$SRC_ROOT/Punta Icons/$_sz"/*.png "/Library/Icons/$_sz/" 2>/dev/null || true
            chmod 644 "/Library/Icons/$_sz"/*.png 2>/dev/null || true
        fi
    done
fi
for uh in /home/*; do
    [ -d "$uh" ] && [ ! -L "$uh" ] || continue
    [ ! -e "/Users/$(basename "$uh")" ] && ln -sfn "$uh" "/Users/$(basename "$uh")"
done
[ -d /mnt/os7share ] && ln -sfn /mnt/os7share /Users/Shared

echo ">>> [5/5] os7-session, os7-dm (Grafik Giriş), /etc/skel ve otomatik açılış ayarlanıyor..."
make_services 2>/dev/null || true
install -m 755 "$SRC_ROOT/vm/os7-session" /usr/local/bin/os7-session
install -m 755 "$SRC_ROOT/vm/os7-dm" /usr/local/bin/os7-dm
install -m 755 "$SRC_ROOT/vm/os7-automount" /usr/local/bin/os7-automount
install -m 755 "$SRC_ROOT/vm/os7-run-as-root" /usr/local/bin/os7-run-as-root

# Punta OS Geliştirici SDK (/Library/SDK + os7build / punta-build)
if [ -f "$SRC_ROOT/sdk/os7build" ]; then
    install -m 755 "$SRC_ROOT/sdk/os7build" /usr/local/bin/os7build
    ln -sf /usr/local/bin/os7build /usr/local/bin/punta-build
    mkdir -p /Library/SDK/include/OS7Kit /Library/SDK/include/OS7Icons /Library/SDK/templates
    cp -a "$SRC_ROOT/OS7Kit/"*.h /Library/SDK/include/OS7Kit/ 2>/dev/null || true
    cp -a "$SRC_ROOT/OS7Icons/"*.h /Library/SDK/include/OS7Icons/ 2>/dev/null || true
    if [ -d "$SRC_ROOT/sdk/templates" ]; then
        cp -a "$SRC_ROOT/sdk/templates/"* /Library/SDK/templates/ 2>/dev/null || true
    fi
fi

# XSession girişi (LightDM / Display Manager uyumluluğu için)
mkdir -p /usr/share/xsessions
cat > /usr/share/xsessions/os7-gemini.desktop <<'EOF'
[Desktop Entry]
Name=OS7 Gemini
Comment=Modernized Classic MacOS (System 7) GNUstep Desktop
Exec=/usr/local/bin/os7-session
Type=Application
EOF

# Xorg normal kullanıcı izinleri (startx için)
mkdir -p /etc/X11
cat > /etc/X11/Xwrapper.config <<'EOF'
allowed_users=console
needs_root_rights=yes
EOF

# Yeni kullanıcılar için /etc/skel şablonu
mkdir -p /etc/skel/Desktop /etc/skel/.local/share/Trash/files
printf "#!/bin/bash\nexec /usr/local/bin/os7-session\n" > /etc/skel/.xinitrc
chmod +x /etc/skel/.xinitrc
if ! grep -q "OS7 Gemini Auto-StartX" /etc/skel/.bash_profile 2>/dev/null; then
    cat >> /etc/skel/.bash_profile <<'EOF'

# OS7 Gemini Auto-StartX
if [ -z "$DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ]; then
    startx "$HOME/.xinitrc" -- vt1 >"/tmp/os7-startx-$USER.log" 2>&1 || echo "startx hatasi: /tmp/os7-startx-$USER.log dosyasini kontrol edin."
fi
EOF
fi

# Polkit kuralı: Yerel kullanıcıların Shut Down / Restart yapabilmesi için
mkdir -p /etc/polkit-1/rules.d
cat > /etc/polkit-1/rules.d/50-os7-power.rules <<'EOF'
polkit.addRule(function(action, subject) {
    if ((action.id == "org.freedesktop.login1.power-off" ||
         action.id == "org.freedesktop.login1.power-off-multiple-sessions" ||
         action.id == "org.freedesktop.login1.reboot" ||
         action.id == "org.freedesktop.login1.reboot-multiple-sessions") &&
        (subject.isInGroup("sudo") || subject.isInGroup("wheel"))) {
        return polkit.Result.YES;
    }
});
EOF

# Hedef otomatik giriş kullanıcısı (varsayılan: normal kullanıcı 'os7'; root yalnızca OS7_USER=root ile)
TARGET_USER="${OS7_USER:-os7}"
if [ "$TARGET_USER" != "root" ] && ! id "$TARGET_USER" >/dev/null 2>&1; then
    useradd -m -b /Users -s /bin/bash -G sudo,audio,video,input,tty "$TARGET_USER"
    ln -sfn "/Users/$TARGET_USER" "/home/$TARGET_USER" 2>/dev/null || true
elif [ "$TARGET_USER" != "root" ]; then
    usermod -aG sudo,audio,video,input,tty "$TARGET_USER" 2>/dev/null || true
fi
TARGET_HOME=$(eval echo "~$TARGET_USER")
mkdir -p "$TARGET_HOME/Desktop" "$TARGET_HOME/.local/share/Trash/files"
printf "#!/bin/bash\nexec /usr/local/bin/os7-session\n" > "$TARGET_HOME/.xinitrc"
chmod +x "$TARGET_HOME/.xinitrc"
sed -i '/# OS7 Gemini Auto-StartX/,/^fi$/d' "$TARGET_HOME/.bash_profile" 2>/dev/null || true
cat >> "$TARGET_HOME/.bash_profile" <<'EOF'

# OS7 Gemini Auto-StartX
if [ -z "$DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ]; then
    startx "$HOME/.xinitrc" -- vt1 >"/tmp/os7-startx-$USER.log" 2>&1 || echo "startx hatasi: /tmp/os7-startx-$USER.log dosyasini kontrol edin."
fi
EOF
[ "$TARGET_USER" != "root" ] && chown -R "$TARGET_USER:$TARGET_USER" "$TARGET_HOME"

if [ "${OS7_AUTOLOGIN:-0}" = "1" ]; then
    systemctl disable os7-dm.service 2>/dev/null || true
    systemctl enable getty@tty1.service 2>/dev/null || true
    mkdir -p /etc/systemd/system/getty@tty1.service.d
    cat > /etc/systemd/system/getty@tty1.service.d/autologin.conf <<EOF
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin $TARGET_USER --noclear %I \$TERM
EOF
else
    rm -f /etc/systemd/system/getty@tty1.service.d/autologin.conf
    cat > /etc/systemd/system/os7-dm.service <<'EOF'
[Unit]
Description=Punta OS Graphical Display Manager (OS7Greeter)
After=systemd-user-sessions.service plymouth-start.service
Conflicts=getty@tty1.service plymouth-quit.service

[Service]
Type=simple
Environment=HOME=/root
Environment=USER=root
ExecStartPre=-/usr/bin/plymouth deactivate
ExecStartPre=-/usr/bin/plymouth quit --retain-splash
ExecStart=/usr/bin/xinit /usr/local/bin/os7-dm -- :0 vt1 -keeptty
Restart=always
RestartSec=2
StandardInput=tty
TTYPath=/dev/tty1

[Install]
WantedBy=graphical.target
EOF
    systemctl daemon-reload 2>/dev/null || true
    systemctl disable getty@tty1.service 2>/dev/null || true
    systemctl enable os7-dm.service 2>/dev/null || true
    systemctl set-default graphical.target 2>/dev/null || true
fi

# Düşük RAM sistemler (512 MB - 2 GB) için otomatik zram sıkıştırılmış takas servisi
cat > /usr/local/sbin/punta-zram <<'ZEOF'
#!/bin/sh
set -e
modprobe zram num_devices=1 2>/dev/null || exit 0
[ -e /sys/block/zram0/disksize ] || exit 0
if swapon --show=NAME 2>/dev/null | grep -q '/dev/zram0'; then
    exit 0
fi
MEM_KB=$(awk '/^MemTotal:/ {print $2; exit}' /proc/meminfo 2>/dev/null || echo 1048576)
if [ "$MEM_KB" -le 1048576 ]; then
    ZRAM_BYTES=$((MEM_KB * 1024))
else
    ZRAM_BYTES=$((MEM_KB * 512))
fi
for alg in zstd lz4 lzo; do
    if echo "$alg" > /sys/block/zram0/comp_algorithm 2>/dev/null; then
        break
    fi
done
echo "$ZRAM_BYTES" > /sys/block/zram0/disksize
mkswap -L punta-zram /dev/zram0 >/dev/null 2>&1
swapon -p 100 /dev/zram0
sysctl -w vm.swappiness=100 >/dev/null 2>&1 || true
sysctl -w vm.page-cluster=0 >/dev/null 2>&1 || true
ZEOF
chmod 0755 /usr/local/sbin/punta-zram

cat > /etc/systemd/system/punta-zram.service <<'SEOF'
[Unit]
Description=Punta OS Compressed ZRAM Swap
DefaultDependencies=no
Before=swap.target
After=local-fs.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/punta-zram

[Install]
WantedBy=swap.target
SEOF
systemctl enable punta-zram.service 2>/dev/null || true
systemctl daemon-reload 2>/dev/null || true

# WirePlumber 0.5: os7-dm (logind seat olmadan) oturumlarında Bluetooth A2DP/HFP sesini etkinleştir
mkdir -p /etc/wireplumber/wireplumber.conf.d
cat > /etc/wireplumber/wireplumber.conf.d/50-punta-bluez.conf <<'WPEOF'
monitor.bluez.properties = {
  bluez5.enable-sbc-xq = true
  bluez5.enable-msbc = true
  bluez5.enable-hw-volume = true
}

wireplumber.profiles = {
  main = {
    monitor.bluez.seat-monitoring = disabled
  }
}
WPEOF
usermod -aG audio,video,bluetooth,netdev,plugdev,cdrom "$OS7_USER" 2>/dev/null || true

# Polkit kuralı: os7-dm (logind seat olmadan) oturumlarında USB / CD-ROM otomatik bağlama (udisks2)
mkdir -p /etc/polkit-1/rules.d
cat > /etc/polkit-1/rules.d/50-punta-udisks.rules <<'PEOF'
polkit.addRule(function(action, subject) {
    if ((action.id == "org.freedesktop.udisks2.filesystem-mount" ||
         action.id == "org.freedesktop.udisks2.filesystem-mount-system" ||
         action.id == "org.freedesktop.udisks2.filesystem-mount-other-seat" ||
         action.id == "org.freedesktop.udisks2.filesystem-unmount-others" ||
         action.id == "org.freedesktop.udisks2.eject-media" ||
         action.id == "org.freedesktop.udisks2.eject-media-other-seat" ||
         action.id == "org.freedesktop.udisks2.power-off-drive" ||
         action.id == "org.freedesktop.udisks2.power-off-drive-other-seat") &&
        (subject.isInGroup("plugdev") || subject.isInGroup("sudo") || subject.isInGroup("cdrom"))) {
        return polkit.Result.YES;
    }
});
PEOF
chmod 644 /etc/polkit-1/rules.d/50-punta-udisks.rules

echo "============================================================"
echo "  Punta OS Kalıcı Kurulum Tamamlandı!"
echo "  Artık 'startx' ile veya yeniden başlatarak doğrudan"
echo "  masaüstüne girebilirsin."
echo "============================================================"
