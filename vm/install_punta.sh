#!/bin/bash
set -euo pipefail
# Punta OS - Kalıcı Sistem Kurulumu (Standalone)

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_ROOT="${Punta_SRC_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"

# Punta OS: Kullanıcı dizininde ~/GNUstep yerine doğrudan ~/Library ve ~/Library/Preferences kullan
if [ -f /etc/GNUstep/GNUstep.conf ]; then
    sed -i \
        -e 's|^GNUSTEP_USER_DEFAULTS_DIR=.*|GNUSTEP_USER_DEFAULTS_DIR=Library/Preferences|' \
        -e 's|^GNUSTEP_SYSTEM_USERS_DIR=.*|GNUSTEP_SYSTEM_USERS_DIR=/Users|' \
        -e 's|^GNUSTEP_NETWORK_USERS_DIR=.*|GNUSTEP_NETWORK_USERS_DIR=/Users|' \
        -e 's|^GNUSTEP_LOCAL_USERS_DIR=.*|GNUSTEP_LOCAL_USERS_DIR=/Users|' \
        -e 's|^GNUSTEP_USER_DIR_APPS=.*|GNUSTEP_USER_DIR_APPS=Library/Applications|' \
        -e 's|^GNUSTEP_USER_DIR_ADMIN_APPS=.*|GNUSTEP_USER_DIR_ADMIN_APPS=Library/Applications/Admin|' \
        -e 's|^GNUSTEP_USER_DIR_WEB_APPS=.*|GNUSTEP_USER_DIR_WEB_APPS=Library/WebApplications|' \
        -e 's|^GNUSTEP_USER_DIR_TOOLS=.*|GNUSTEP_USER_DIR_TOOLS=Library/Tools|' \
        -e 's|^GNUSTEP_USER_DIR_ADMIN_TOOLS=.*|GNUSTEP_USER_DIR_ADMIN_TOOLS=Library/Tools/Admin|' \
        -e 's|^GNUSTEP_USER_DIR_LIBRARY=.*|GNUSTEP_USER_DIR_LIBRARY=Library|' \
        -e 's|^GNUSTEP_USER_DIR_HEADERS=.*|GNUSTEP_USER_DIR_HEADERS=Library/Headers|' \
        -e 's|^GNUSTEP_USER_DIR_LIBRARIES=.*|GNUSTEP_USER_DIR_LIBRARIES=Library/Libraries|' \
        -e 's|^GNUSTEP_USER_DIR_DOC=.*|GNUSTEP_USER_DIR_DOC=Library/Documentation|' \
        -e 's|^GNUSTEP_USER_DIR_DOC_MAN=.*|GNUSTEP_USER_DIR_DOC_MAN=Library/Documentation/man|' \
        -e 's|^GNUSTEP_USER_DIR_DOC_INFO=.*|GNUSTEP_USER_DIR_DOC_INFO=Library/Documentation/info|' \
        /etc/GNUstep/GNUstep.conf
fi

if [ -f /usr/share/GNUstep/Makefiles/GNUstep.sh ]; then
    set +u
    . /usr/share/GNUstep/Makefiles/GNUstep.sh
    set -euo pipefail
fi

# PuntaAuth (punta-askpass) kullanıldığı için lxpolkit artık kurulmaz.

if ! command -v picom >/dev/null 2>&1; then
    echo ">>> [0.5/5] Hafif X11 kompozitör (picom) kuruluyor..."
    [ -f /var/lib/apt/lists ] && rm -f /var/lib/apt/lists
    [ -f /var/cache/apt/archives ] && rm -f /var/cache/apt/archives
    mkdir -p /var/lib/apt/lists/partial /var/cache/apt/archives/partial
    apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y picom
fi

mkdir -p /usr/local/share/punta
cat > /usr/local/share/punta/picom.conf <<'EOF'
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
    "class_g = 'PuntaMenuServer'",
    "name = 'PuntaDesktop'",
    "x = 0 && y = 0 && width >= 1000 && height >= 700",
    "_NET_WM_WINDOW_TYPE@:a = '_NET_WM_WINDOW_TYPE_DESKTOP'"
];

fading = false;
EOF

if ! command -v mpv >/dev/null 2>&1; then
    echo ">>> [0.6/5] Medya motoru (mpv) kuruluyor..."
    apt-get update -qq 2>/dev/null && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq mpv >/dev/null 2>&1 || true
fi

echo ">>> [1/5] puntawm derlenip /usr/local/bin/puntawm olarak kuruluyor..."
cd "$SRC_ROOT/puntawm" && make clean && make && make install

echo ">>> [1.5/5] PuntaAuth (punta-askpass) derlenip kuruluyor..."
cd "$SRC_ROOT/PuntaAuth" && make clean && make && make install

echo ">>> [2/5] PuntaTheme derlenip kuruluyor..."
cd "$SRC_ROOT/PuntaTheme" && make clean && make && make install

echo ">>> [3/5] Punta Temel Sistem Servisleri (/Library/CoreServices) ve Uygulamalar (/Applications) kuruluyor..."
mkdir -p /Applications /Library/CoreServices /usr/local/lib/GNUstep/Applications
for pair in PuntaMenuServer:MenuServer PuntaDock:Dock PuntaFinder:Lighthouse PuntaGreeter:Greeter; do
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
for pair in PuntaWeb:Web PuntaActivity:Activity PuntaNotes:Notes PuntaTerminal:Terminal PuntaSettings:Settings PuntaPreview:Preview PuntaScreenshot:Screenshot PuntaArchive:Archive PuntaPlayer:Player PuntaSoftware:Software PuntaCalendar:Calendar PuntaInstaller:Installer PuntaDiskUtility:DiskUtility; do
    src_dir="${pair%%:*}"
    app="${pair##*:}"
    echo "  -> [Applications] $app ($src_dir)"
    cd "$SRC_ROOT/$src_dir"
    CEF_MAKE_ARGS=""
    CEF_SRC=""
    if [ "$app" = "Web" ]; then
        for cand in "${CEF_DIR:-}" /tmp/punta-cef-sdk "$SRC_ROOT/iso/cef-sdk"; do
            [ -n "$cand" ] || continue
            if [ -f "$cand/include/cef_api_hash.h" ] && [ -f "$cand/Release/libcef.so" ] && [ -f "$cand/Resources/icudtl.dat" ]; then
                CEF_SRC="$cand"
                break
            fi
        done
        if [ -z "$CEF_SRC" ]; then
            echo "HATA: Tam CEF SDK bulunamadi (include/cef_api_hash.h + Release/libcef.so + Resources/icudtl.dat)!" >&2
            exit 1
        fi
        CEF_MAKE_ARGS="CEF_DIR=$CEF_SRC"
    fi
    make $CEF_MAKE_ARGS clean
    make $CEF_MAKE_ARGS
    make $CEF_MAKE_ARGS GNUSTEP_INSTALLATION_DOMAIN=LOCAL GNUSTEP_LOCAL_APPS=/Applications install
    if [ ! -x "/Applications/$app.app/$app" ]; then
        echo "HATA: $app derlenemedi veya /Applications/$app.app/$app kurulamadi!" >&2
        exit 1
    fi
    if [ "$app" = "Web" ]; then
        mkdir -p "/Applications/Web.app/Resources/cef"
        cp -a "$CEF_SRC/Release/"* "/Applications/Web.app/Resources/cef/"
        cp -a "$CEF_SRC/Resources/"* "/Applications/Web.app/Resources/cef/"
        if [ -f "/Applications/Web.app/Resources/cef/chrome-sandbox" ]; then
            chown root:root "/Applications/Web.app/Resources/cef/chrome-sandbox" 2>/dev/null || true
            chmod 4755 "/Applications/Web.app/Resources/cef/chrome-sandbox" 2>/dev/null || true
        fi
    fi
    rm -rf "/Applications/$src_dir.app" \
           "/usr/local/lib/GNUstep/Applications/$src_dir.app" \
           "/usr/local/lib/GNUstep/Applications/$app.app" 2>/dev/null || true
    ln -sfn "/Applications/$app.app" "/usr/local/lib/GNUstep/Applications/$app.app"
done
if [ -f "$SRC_ROOT/PuntaInstaller/punta-install-backend" ]; then
    install -d /usr/local/sbin
    install -m 755 "$SRC_ROOT/PuntaInstaller/punta-install-backend" /usr/local/sbin/punta-install-backend
fi

echo ">>> [4/5] PuntaPrefPanes (PuntaSettings modülleri) derlenip kuruluyor..."
cd "$SRC_ROOT/PuntaPrefPanes" && make clean && make && make install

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
                SystemPreferences.app|GSSpeechServer.app|GSSpeechRecognitionServer.app|Dock.app|Lighthouse.app|Greeter.app|MenuServer.app|PuntaDock.app|PuntaFinder.app|PuntaGreeter.app|PuntaMenuServer.app)
                    continue ;;
            esac
            [ -e "/Applications/$bname" ] || ln -sfn "$appbundle" "/Applications/$bname"
        done
    fi
done
ln -sfn /usr/local/lib/GNUstep/Bundles /Library/PreferencePanes
ln -sfn /usr/local/lib/GNUstep/Themes /Library/Themes
mkdir -p /Library/Wallpapers
if [ -d "$SRC_ROOT/PuntaPrefPanes/PuntaWallpaper/wallpapers" ]; then
    cp -f "$SRC_ROOT/PuntaPrefPanes/PuntaWallpaper/wallpapers"/*.png /Library/Wallpapers/ 2>/dev/null || true
fi
mkdir -p /Library/Icons/symbols /Library/Icons/desktop /Library/UserPictures /Library/UserPictures/presets /Library/Fonts /Library/Localization
chmod 755 /Library/Icons /Library/Icons/symbols /Library/Icons/desktop /Library/UserPictures /Library/UserPictures/presets /Library/Fonts /Library/Localization 2>/dev/null || true
if [ -d "$SRC_ROOT/PuntaLocalization" ]; then
    cp -f "$SRC_ROOT/PuntaLocalization"/*.strings /Library/Localization/ 2>/dev/null || true
    chmod 644 /Library/Localization/*.strings 2>/dev/null || true
fi
if [ -d "$SRC_ROOT/user profile presets" ]; then
    cp -f "$SRC_ROOT/user profile presets"/*.png /Library/UserPictures/presets/ 2>/dev/null || true
    chmod 644 /Library/UserPictures/presets/*.png 2>/dev/null || true
fi
if [ -d "$SRC_ROOT/PuntaFonts" ]; then
    cp -f "$SRC_ROOT/PuntaFonts"/*.ttf /Library/Fonts/ 2>/dev/null || true
    [ -f "$SRC_ROOT/PuntaFonts/punta-fonts.conf" ] && cp -f "$SRC_ROOT/PuntaFonts/punta-fonts.conf" /etc/fonts/local.conf 2>/dev/null || true
    fc-cache -f /Library/Fonts 2>/dev/null || true
fi
if [ -f "$SRC_ROOT/PuntaTheme/theme.conf" ]; then
    mkdir -p /Library/Punta
    cp -f "$SRC_ROOT/PuntaTheme/theme.conf" /Library/Punta/theme.conf
    chmod 644 /Library/Punta/theme.conf
fi
if [ -d "$SRC_ROOT/PuntaIcons/png" ]; then
    cp -f "$SRC_ROOT/PuntaIcons/png"/*.png /Library/Icons/ 2>/dev/null || true
fi
if [ -d "$SRC_ROOT/PuntaIcons/symbols" ]; then
    cp -f "$SRC_ROOT/PuntaIcons/symbols"/*.png /Library/Icons/symbols/ 2>/dev/null || true
fi
if [ -d "$SRC_ROOT/PuntaIcons/desktop" ]; then
    cp -f "$SRC_ROOT/PuntaIcons/desktop"/*.png /Library/Icons/desktop/ 2>/dev/null || true
fi
if [ -d "$SRC_ROOT/Punta Icons" ]; then
    for _sz in 16x16 24x24 32x32 48x48 96x96 192x192 brand; do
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
[ -d /mnt/puntashare ] && ln -sfn /mnt/puntashare /Users/Shared

echo ">>> [5/5] punta-session, punta-dm (Grafik Giriş), /etc/skel ve otomatik açılış ayarlanıyor..."
make_services 2>/dev/null || true
install -m 755 "$SRC_ROOT/vm/punta-session" /usr/local/bin/punta-session
install -m 755 "$SRC_ROOT/vm/punta-dm" /usr/local/bin/punta-dm
install -m 755 "$SRC_ROOT/vm/punta-automount" /usr/local/bin/punta-automount
install -m 755 "$SRC_ROOT/vm/punta-run-as-root" /usr/local/bin/punta-run-as-root
install -m 755 "$SRC_ROOT/vm/punta-web-diag" /usr/local/bin/punta-web-diag

# Punta OS Geliştirici SDK (/Library/SDK + punta-build)
if [ -f "$SRC_ROOT/sdk/punta-build" ]; then
    install -m 755 "$SRC_ROOT/sdk/punta-build" /usr/local/bin/punta-build
    mkdir -p /Library/SDK/include/PuntaKit /Library/SDK/include/PuntaIcons /Library/SDK/templates
    cp -a "$SRC_ROOT/PuntaKit/"*.h /Library/SDK/include/PuntaKit/ 2>/dev/null || true
    cp -a "$SRC_ROOT/PuntaIcons/"*.h /Library/SDK/include/PuntaIcons/ 2>/dev/null || true
    if [ -d "$SRC_ROOT/sdk/templates" ]; then
        cp -a "$SRC_ROOT/sdk/templates/"* /Library/SDK/templates/ 2>/dev/null || true
    fi
fi

# XSession girişi (LightDM / Display Manager uyumluluğu için)
mkdir -p /usr/share/xsessions
cat > /usr/share/xsessions/punta.desktop <<'EOF'
[Desktop Entry]
Name=Punta OS
Comment=Modernized Classic MacOS (System 7) GNUstep Desktop
Exec=/usr/local/bin/punta-session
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
printf "#!/bin/bash\nexec /usr/local/bin/punta-session\n" > /etc/skel/.xinitrc
chmod +x /etc/skel/.xinitrc
if ! grep -q "Punta OS Auto-StartX" /etc/skel/.bash_profile 2>/dev/null; then
    cat >> /etc/skel/.bash_profile <<'EOF'

# Punta OS Auto-StartX
if [ -z "$DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ]; then
    startx "$HOME/.xinitrc" -- vt1 >"/tmp/punta-startx-$USER.log" 2>&1 || echo "startx hatasi: /tmp/punta-startx-$USER.log dosyasini kontrol edin."
fi
EOF
fi

# Polkit kuralı: Yerel kullanıcıların Shut Down / Restart yapabilmesi için
mkdir -p /etc/polkit-1/rules.d
cat > /etc/polkit-1/rules.d/50-punta-power.rules <<'EOF'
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

# Hedef otomatik giriş kullanıcısı (varsayılan: normal kullanıcı 'punta'; root yalnızca Punta_USER=root ile)
TARGET_USER="${Punta_USER:-punta}"
if [ "$TARGET_USER" != "root" ] && ! id "$TARGET_USER" >/dev/null 2>&1; then
    useradd -m -b /Users -s /bin/bash -G sudo,audio,video,input,tty "$TARGET_USER"
    ln -sfn "/Users/$TARGET_USER" "/home/$TARGET_USER" 2>/dev/null || true
elif [ "$TARGET_USER" != "root" ]; then
    usermod -aG sudo,audio,video,input,tty "$TARGET_USER" 2>/dev/null || true
fi
# DRM render aygıtları video grubundan ayrı olarak render grubuna aittir.
if [ "$TARGET_USER" != "root" ] && getent group render >/dev/null 2>&1; then
    usermod -aG render "$TARGET_USER"
fi
TARGET_HOME=$(eval echo "~$TARGET_USER")
mkdir -p "$TARGET_HOME/Desktop" "$TARGET_HOME/.local/share/Trash/files"
printf "#!/bin/bash\nexec /usr/local/bin/punta-session\n" > "$TARGET_HOME/.xinitrc"
chmod +x "$TARGET_HOME/.xinitrc"
sed -i '/# Punta OS Auto-StartX/,/^fi$/d' "$TARGET_HOME/.bash_profile" 2>/dev/null || true
cat >> "$TARGET_HOME/.bash_profile" <<'EOF'

# Punta OS Auto-StartX
if [ -z "$DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ]; then
    startx "$HOME/.xinitrc" -- vt1 >"/tmp/punta-startx-$USER.log" 2>&1 || echo "startx hatasi: /tmp/punta-startx-$USER.log dosyasini kontrol edin."
fi
EOF
[ "$TARGET_USER" != "root" ] && chown -R "$TARGET_USER:$TARGET_USER" "$TARGET_HOME"

if [ "${Punta_AUTOLOGIN:-0}" = "1" ]; then
    systemctl disable punta-dm.service 2>/dev/null || true
    systemctl enable getty@tty1.service 2>/dev/null || true
    mkdir -p /etc/systemd/system/getty@tty1.service.d
    cat > /etc/systemd/system/getty@tty1.service.d/autologin.conf <<EOF
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin $TARGET_USER --noclear %I \$TERM
EOF
else
    rm -f /etc/systemd/system/getty@tty1.service.d/autologin.conf
    cat > /etc/systemd/system/punta-dm.service <<'EOF'
[Unit]
Description=Punta OS Graphical Display Manager (PuntaGreeter)
After=systemd-user-sessions.service plymouth-start.service
Conflicts=getty@tty1.service plymouth-quit.service

[Service]
Type=simple
Environment=HOME=/root
Environment=USER=root
ExecStartPre=-/usr/bin/plymouth deactivate
ExecStartPre=-/usr/bin/plymouth quit --retain-splash
ExecStart=/usr/bin/xinit /usr/local/bin/punta-dm -- :0 vt1 -keeptty
Restart=always
RestartSec=2
StandardInput=tty
TTYPath=/dev/tty1

[Install]
WantedBy=graphical.target
EOF
    systemctl daemon-reload 2>/dev/null || true
    systemctl disable getty@tty1.service 2>/dev/null || true
    systemctl enable punta-dm.service 2>/dev/null || true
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
After=systemd-modules-load.service
Before=swap.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/punta-zram

[Install]
WantedBy=swap.target
SEOF
systemctl enable punta-zram.service 2>/dev/null || true
systemctl daemon-reload 2>/dev/null || true

# WirePlumber 0.5: punta-dm (logind seat olmadan) oturumlarında Bluetooth A2DP/HFP sesini etkinleştir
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
usermod -aG audio,video,render,bluetooth,netdev,plugdev,cdrom "$TARGET_USER" 2>/dev/null || true

# Polkit kuralı: punta-dm (logind seat olmadan) oturumlarında USB / CD-ROM otomatik bağlama (udisks2)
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
