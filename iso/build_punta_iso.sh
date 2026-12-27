#!/bin/bash
# ============================================================================
# Punta OS — Bootable Live ISO Builder (BIOS + UEFI, VirtualBox & QEMU Ready)
# Usage: sudo ./iso/build_punta_iso.sh
# Output: iso/out/punta-live-amd64.iso
# ============================================================================
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
    echo "Hata: Bu script root olarak calistirilmalidir (sudo ./iso/build_punta_iso.sh)."
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
WORK_DIR="$SCRIPT_DIR/work"
CHROOT_DIR="$WORK_DIR/chroot"
STAGE_DIR="$WORK_DIR/staging"
OUT_DIR="$SCRIPT_DIR/out"
ISO_PATH="$OUT_DIR/punta-os-live-amd64.iso"
DEBIAN_SUITE="${Punta_DEBIAN_SUITE:-trixie}"
DEBIAN_MIRROR="${Punta_DEBIAN_MIRROR:-http://deb.debian.org/debian}"

# Fedora uses grub2-mkrescue, Debian/Ubuntu uses grub-mkrescue
GRUB_MKRESCUE=""
if command -v grub2-mkrescue >/dev/null 2>&1; then
    GRUB_MKRESCUE="grub2-mkrescue"
elif command -v grub-mkrescue >/dev/null 2>&1; then
    GRUB_MKRESCUE="grub-mkrescue"
else
    echo "Eksik arac: grub2-mkrescue / grub-mkrescue"
    echo "Fedora icin       : sudo dnf install -y debootstrap squashfs-tools grub2-tools-extra grub2-pc-modules grub2-efi-x64-modules xorriso mtools rsync"
    echo "Debian/Ubuntu icin: sudo apt-get install -y debootstrap squashfs-tools grub-pc-bin grub-efi-amd64-bin mtools xorriso rsync"
    exit 1
fi

for tool in debootstrap mksquashfs xorriso rsync; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "Eksik arac: $tool"
        echo "Fedora icin       : sudo dnf install -y debootstrap squashfs-tools grub2-tools-extra grub2-pc-modules grub2-efi-x64-modules xorriso mtools rsync"
        echo "Debian/Ubuntu icin: sudo apt-get install -y debootstrap squashfs-tools grub-pc-bin grub-efi-amd64-bin mtools xorriso rsync"
        exit 1
    fi
done

cleanup() {
    (
        set +e
        for mp in dev/pts dev proc sys run; do
            mountpoint -q "$CHROOT_DIR/$mp" 2>/dev/null && umount "$CHROOT_DIR/$mp" 2>/dev/null || true
            mountpoint -q "$CHROOT_DIR/$mp" 2>/dev/null && umount -lf "$CHROOT_DIR/$mp" 2>/dev/null || true
        done
    )
}
trap cleanup EXIT

verify_chroot_unmounted() {
    for mp in dev/pts dev proc sys run; do
        if mountpoint -q "$CHROOT_DIR/$mp" 2>/dev/null; then
            echo "HATA: $CHROOT_DIR/$mp hala bagli! Guvenlik nedeniyle islem durduruldu." >&2
            exit 1
        fi
    done
}

CEF_SDK_DIR="$SCRIPT_DIR/cef-sdk"
if [ ! -f "$CEF_SDK_DIR/Release/libcef.so" ] || [ ! -d "$CEF_SDK_DIR/include" ]; then
    echo "HATA: CEF SDK bulunamadi: $CEF_SDK_DIR" >&2
    echo "Lutfen once su komutu calistirin: bash iso/fetch_cef.sh" >&2
    exit 1
fi

echo ">>> [1/6] Calisma dizinleri hazirlaniyor ($WORK_DIR)..."
cleanup
verify_chroot_unmounted
rm -rf "$WORK_DIR"
mkdir -p "$CHROOT_DIR" "$STAGE_DIR/live" "$STAGE_DIR/boot/grub" "$OUT_DIR"

echo ">>> [2/6] Debian $DEBIAN_SUITE (amd64) temel sistemi kuruluyor (debootstrap)..."
DEBOOTSTRAP_EXTRA=""
if [ ! -e /usr/share/keyrings/debian-archive-keyring.gpg ]; then
    DEBOOTSTRAP_EXTRA="--no-check-gpg"
fi
debootstrap --arch=amd64 --variant=minbase $DEBOOTSTRAP_EXTRA "$DEBIAN_SUITE" "$CHROOT_DIR" "$DEBIAN_MIRROR"

# Ensure DNS works inside chroot on Fedora (systemd-resolved stub symlink)
rm -f "$CHROOT_DIR/etc/resolv.conf"
cp -L /etc/resolv.conf "$CHROOT_DIR/etc/resolv.conf" 2>/dev/null || echo "nameserver 1.1.1.1" > "$CHROOT_DIR/etc/resolv.conf"

cat > "$CHROOT_DIR/etc/apt/sources.list" <<EOF
deb $DEBIAN_MIRROR $DEBIAN_SUITE main contrib non-free non-free-firmware
deb $DEBIAN_MIRROR $DEBIAN_SUITE-updates main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security $DEBIAN_SUITE-security main contrib non-free non-free-firmware
EOF

echo "punta" > "$CHROOT_DIR/etc/hostname"
cat > "$CHROOT_DIR/etc/hosts" <<'EOF'
127.0.0.1 localhost
127.0.1.1 punta
EOF

for mp in dev dev/pts proc sys run; do
    mkdir -p "$CHROOT_DIR/$mp"
done
mount --bind /dev "$CHROOT_DIR/dev"
mount --bind /dev/pts "$CHROOT_DIR/dev/pts"
mount -t proc proc "$CHROOT_DIR/proc"
mount -t sysfs sys "$CHROOT_DIR/sys"
mount -t tmpfs tmpfs "$CHROOT_DIR/run"

echo ">>> [3/6] Cekirdek, Xorg (VirtualBox/QEMU/PC), GNUstep ve Punta bagimliliklari kuruluyor..."
LOCAL_DEBS_DIR="$SCRIPT_DIR/local-debs"
if [ -d "$LOCAL_DEBS_DIR" ] && compgen -G "$LOCAL_DEBS_DIR/*.deb" >/dev/null; then
    echo ">>> Yerel Punta Web/GStreamer paketleri bulundu ($LOCAL_DEBS_DIR), chroot'a ekleniyor..."
    mkdir -p "$CHROOT_DIR/tmp/punta-local-debs"
    cp -f "$LOCAL_DEBS_DIR"/*.deb "$CHROOT_DIR/tmp/punta-local-debs/"
    if [ -f "$LOCAL_DEBS_DIR/Packages.gz" ]; then
        cp -f "$LOCAL_DEBS_DIR/Packages.gz" "$CHROOT_DIR/tmp/punta-local-debs/Packages.gz"
    fi
    cat > "$CHROOT_DIR/etc/apt/sources.list.d/punta-local-debs.list" <<'EOF'
deb [trusted=yes] file:/tmp/punta-local-debs ./
EOF
    cat > "$CHROOT_DIR/etc/apt/preferences.d/punta-local-debs" <<'EOF'
Package: *
Pin: origin ""
Pin-Priority: 1001
EOF
fi
chroot "$CHROOT_DIR" /bin/bash -euo pipefail -c '
export DEBIAN_FRONTEND=noninteractive
export LANG=C.UTF-8
export LC_ALL=C.UTF-8
if [ -d /tmp/punta-local-debs ] && [ ! -f /tmp/punta-local-debs/Packages.gz ]; then
    apt-get update
    apt-get install -y --no-install-recommends dpkg-dev
    (cd /tmp/punta-local-debs && dpkg-scanpackages -m . /dev/null 2>/dev/null | gzip -9c > Packages.gz)
fi
apt-get update
apt-get install -y --no-install-recommends \
    linux-image-amd64 live-boot systemd-sysv dbus dbus-x11 udev \
    firmware-amd-graphics firmware-intel-graphics firmware-nvidia-graphics firmware-misc-nonfree firmware-iwlwifi firmware-realtek firmware-brcm80211 \
    plymouth plymouth-themes \
    xserver-xorg-core xserver-xorg-input-all libgl1-mesa-dri \
    xserver-xorg-video-amdgpu xserver-xorg-video-ati \
    xserver-xorg-video-vmware xserver-xorg-video-vesa xserver-xorg-video-fbdev xserver-xorg-video-qxl \
    xinit x11-xserver-utils x11-utils x11-apps xinput xclip xdg-utils picom \
    build-essential pkg-config gcc gobjc libcrypt-dev \
    gnustep-make gnustep-base-runtime gnustep-gui-runtime \
    gnustep-back0.32-cairo gnustep-back-common \
    libgnustep-base-dev libgnustep-gui-dev libpreferencepanes-dev \
    edenmath.app projectcenter.app gorm.app \
    libcairo2-dev libx11-dev libxext-dev libxrandr-dev libegl-dev libgles-dev \
    libnss3 libnspr4 libatk1.0-0t64 libatk-bridge2.0-0t64 libcups2t64 \
    libxcomposite1 libxdamage1 libxfixes3 libxkbcommon0 libgbm1 libasound2t64 libpango-1.0-0 \
    gstreamer1.0-plugins-base gstreamer1.0-plugins-good \
    gstreamer1.0-plugins-bad gstreamer1.0-plugins-ugly \
    gstreamer1.0-libav gstreamer1.0-gl gstreamer1.0-pulseaudio gstreamer1.0-alsa \
    gstreamer1.0-vaapi gstreamer1.0-tools mesa-va-drivers \
    mpv pipewire pipewire-pulse pipewire-alsa wireplumber libspa-0.2-bluetooth pulseaudio-utils alsa-utils \
    udisks2 dosfstools exfatprogs ntfs-3g btrfs-progs eject \
    parted gdisk e2fsprogs squashfs-tools rsync efibootmgr grub-efi-amd64-bin grub-pc-bin grub2-common os-prober \
    network-manager wpasupplicant iproute2 iputils-ping sshfs cifs-utils bluez rfkill cups-client \
    sudo polkitd pkexec libpolkit-agent-1-dev locales fontconfig fonts-dejavu-core fonts-liberation fonts-noto-color-emoji \
    ca-certificates curl wget tar gzip bzip2 xz-utils zstd zip unzip 7zip libarchive-tools \
    pciutils usbutils python3 procps psmisc
sed -i "s/^# *en_US.UTF-8/en_US.UTF-8/; s/^# *tr_TR.UTF-8/tr_TR.UTF-8/" /etc/locale.gen
locale-gen
'

echo ">>> [4/6] Punta OS kaynaklari kopyalaniyor ve derlenip kuruluyor..."
mkdir -p "$CHROOT_DIR/tmp/punta-src" "$CHROOT_DIR/tmp/punta-cef-sdk"
rsync -a \
    --exclude 'vm/*.qcow2' \
    --exclude 'vm/*.raw' \
    --exclude 'iso/work' \
    --exclude 'iso/work-web-stack' \
    --exclude 'iso/work-cef-dl' \
    --exclude 'iso/cef-sdk' \
    --exclude 'iso/out' \
    --exclude 'iso/local-debs' \
    --exclude '.git' \
    "$REPO_ROOT/" "$CHROOT_DIR/tmp/punta-src/"
rsync -a "$CEF_SDK_DIR/" "$CHROOT_DIR/tmp/punta-cef-sdk/"

chroot "$CHROOT_DIR" /bin/bash -euo pipefail -c '
export DEBIAN_FRONTEND=noninteractive
export LANG=C.UTF-8
export LC_ALL=C.UTF-8
echo "root:punta" | chpasswd
mkdir -p /Users /Volumes /home
if [ -f /etc/default/useradd ]; then
    sed -i "s|^#*HOME=.*|HOME=/Users|" /etc/default/useradd
fi
if ! id punta >/dev/null 2>&1; then
    useradd -m -b /Users -s /bin/bash -G sudo,audio,video,input,tty punta
    ln -sfn /Users/punta /home/punta
fi
if getent group render >/dev/null 2>&1; then
    usermod -aG render punta
fi
echo "punta:punta" | chpasswd
echo "punta ALL=(ALL:ALL) NOPASSWD: ALL" > /etc/sudoers.d/90-punta-live
chmod 440 /etc/sudoers.d/90-punta-live

# Punta OS kurulumu (Punta_USER=punta, PuntaGreeter acik)
Punta_USER=punta Punta_AUTOLOGIN=0 bash /tmp/punta-src/vm/install_punta.sh

# Plymouth Punta OS acilis ekrani kurulumu
bash /tmp/punta-src/plymouth/install_plymouth.sh

# Gecici yerel deb deposunu temizle
rm -rf /tmp/punta-local-debs /etc/apt/sources.list.d/punta-local-debs.list /etc/apt/preferences.d/punta-local-debs

# NetworkManager ve Bluetooth servisleri acik olsun
systemctl enable NetworkManager 2>/dev/null || true
systemctl enable bluetooth 2>/dev/null || true
apt-get install -y --no-install-recommends intel-media-va-driver 2>/dev/null || true
apt-get install -y --no-install-recommends i965-va-driver vainfo 2>/dev/null || true

# Benzersiz machine-id: imajda sabit kimlik birakma, ilk acilista systemd uretsin
: > /etc/machine-id
mkdir -p /var/lib/dbus
ln -sfn /etc/machine-id /var/lib/dbus/machine-id

# Imaj boyutunu kucultmek icin kaynak ve apt onbellegi temizligi
rm -rf /tmp/punta-src /tmp/punta-cef-sdk
apt-get clean
rm -rf /var/lib/apt/lists/*
'

echo ">>> [5/6] SquashFS ve cekirdek dosyalari hazirlaniyor..."
VMLINUZ=$(ls -1 "$CHROOT_DIR"/boot/vmlinuz-* | sort -V | tail -n 1)
INITRD=$(ls -1 "$CHROOT_DIR"/boot/initrd.img-* | sort -V | tail -n 1)
cp -f "$VMLINUZ" "$STAGE_DIR/live/vmlinuz"
cp -f "$INITRD"  "$STAGE_DIR/live/initrd.img"

cleanup
verify_chroot_unmounted

mksquashfs "$CHROOT_DIR" "$STAGE_DIR/live/filesystem.squashfs" \
    -comp zstd -b 1M -noappend -e boot

# Çalışan Punta OS içinde CD/USB takıldığında doğrudan yükseltme/onarım/kurulum için ISO köküne Installer.app ekle
if [ -d "$CHROOT_DIR/Applications/Installer.app" ]; then
    _ISO_APP="$STAGE_DIR/Installer.app"
    rm -rf "$_ISO_APP" "$STAGE_DIR/Install Punta OS.app"
    cp -a "$CHROOT_DIR/Applications/Installer.app" "$_ISO_APP"
    if [ -x "$_ISO_APP/Installer" ]; then
        mv "$_ISO_APP/Installer" "$_ISO_APP/Installer.bin"
        cat > "$_ISO_APP/Installer" <<'WEOF'
#!/bin/bash
APP_DIR="$(cd "$(dirname "$0")" && pwd)"
export PUNTA_SOURCE_MEDIA="${PUNTA_SOURCE_MEDIA:-$(cd "$APP_DIR/.." && pwd)}"
if [ -x "$APP_DIR/Installer.bin" ]; then
    exec "$APP_DIR/Installer.bin" "$@" 2>/dev/null || true
fi
# Fallback for noexec mounts (CD/DVD/USB): stage bundle into executable runtime dir
RT_DIR="${XDG_RUNTIME_DIR:-/tmp}/punta/run-installer"
rm -rf "$RT_DIR" && mkdir -p "$RT_DIR"
cp -a "$APP_DIR" "$RT_DIR/Installer.app"
chmod +x "$RT_DIR/Installer.app/Installer.bin" "$RT_DIR/Installer.app/Resources/punta-install-backend" 2>/dev/null || true
exec "$RT_DIR/Installer.app/Installer.bin" "$@"
WEOF
        chmod 755 "$_ISO_APP/Installer"
    fi
    if [ -f "$CHROOT_DIR/usr/local/sbin/punta-install-backend" ]; then
        mkdir -p "$_ISO_APP/Resources"
        cp -f "$CHROOT_DIR/usr/local/sbin/punta-install-backend" "$_ISO_APP/Resources/punta-install-backend"
        chmod 755 "$_ISO_APP/Resources/punta-install-backend"
    fi
fi

cat > "$STAGE_DIR/boot/grub/grub.cfg" <<'EOF'
set default=0
set timeout=5

menuentry "Punta OS Live (Graphical - VirtualBox / QEMU / PC)" {
    linux /live/vmlinuz boot=live components quiet splash loglevel=3 vt.global_cursor_default=0
    initrd /live/initrd.img
}

menuentry "Punta OS Live (Safe Graphics / nomodeset)" {
    linux /live/vmlinuz boot=live components nomodeset quiet splash loglevel=3 vt.global_cursor_default=0
    initrd /live/initrd.img
}
EOF

echo ">>> [6/6] BIOS + UEFI hibrit ISO olusturuluyor ($GRUB_MKRESCUE): $ISO_PATH"
"$GRUB_MKRESCUE" -o "$ISO_PATH" "$STAGE_DIR"
if [ ! -s "$ISO_PATH" ]; then
    echo "HATA: ISO dosyasi olusturulamadi: $ISO_PATH" >&2
    exit 1
fi

# Verify installed backend inside chroot matches source tree
SRC_BACKEND_SHA=$(sha256sum "$REPO_ROOT/PuntaInstaller/punta-install-backend" | awk '{print $1}')
CHR_BACKEND_SHA=$(sha256sum "$CHROOT_DIR/usr/local/sbin/punta-install-backend" | awk '{print $1}')
if [ "$SRC_BACKEND_SHA" != "$CHR_BACKEND_SHA" ]; then
    echo "HATA: ISO icindeki punta-install-backend ozeti kaynakla eslesmiyor!" >&2
    exit 1
fi

(cd "$OUT_DIR" && sha256sum "$(basename "$ISO_PATH")" > "$(basename "$ISO_PATH").sha256")
if [ -n "${SUDO_USER:-}" ] && id -u "$SUDO_USER" >/dev/null 2>&1; then
    chown "$SUDO_USER:$SUDO_USER" "$ISO_PATH" "$ISO_PATH.sha256" 2>/dev/null || true
fi

echo "============================================================"
echo "  Punta OS Live ISO Hazir!"
echo "  Dosya  : $ISO_PATH"
echo "  SHA256 : $(awk '{print $1}' "$ISO_PATH.sha256")"
echo "  Kullanici: punta  |  Parola: punta  (root: punta)"
echo "  VirtualBox: Debian 64-bit, >= 2048 MB RAM, VMSVGA (128 MB VRAM)"
echo "============================================================"
