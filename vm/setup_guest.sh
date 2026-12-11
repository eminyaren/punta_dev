#!/bin/bash
# ==============================================================================
# OS7 Gemini - Debian 13 VM İlk Kurulum & Yapılandırma Betiği
# Bu betik sanal makine içinde root olarak çalıştırılır:
# bash /mnt/os7share/vm/setup_guest.sh
# ==============================================================================

set -e

echo ">>> [1/6] Diskler ve dosya sistemleri hazırlanıyor..."
resize2fs /dev/vda1 || true

if [ -b /dev/vdb ]; then
    if ! blkid /dev/vdb >/dev/null 2>&1; then
        echo "Ekstra 10GB disk (/dev/vdb) formatlanıyor..."
        mkfs.ext4 -F /dev/vdb
    fi
    mkdir -p /build
    if ! grep -q "/dev/vdb" /etc/fstab; then
        echo "/dev/vdb /build ext4 defaults 0 2" >> /etc/fstab
    fi
    mount /build || true
fi

echo ">>> [2/6] Paylaşımlı klasör (VirtFS) bağlanıyor..."
mkdir -p /mnt/os7share
if ! grep -q "os7share" /etc/fstab; then
    echo "os7share /mnt/os7share 9p trans=virtio,version=9p2000.L,rw 0 0" >> /etc/fstab
fi
mount -a || mount -t 9p -o trans=virtio,version=9p2000.L os7share /mnt/os7share

mkdir -p /workspace
ln -sfn /mnt/os7share /workspace/project

echo ">>> [3/6] Kullanıcı yapılandırması (gemini)..."
if ! id "gemini" &>/dev/null; then
    useradd -m -s /bin/bash -G sudo gemini
    echo "gemini:gemini" | chpasswd
    echo "root:root" | chpasswd
    echo "gemini ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/gemini
fi

echo ">>> [4/6] Debian 13 Paket Depoları Güncelleniyor..."
export DEBIAN_FRONTEND=noninteractive
apt update

echo ">>> [5/6] Geliştirme Araçları, X11 ve Cairo Kütüphaneleri Kuruluyor..."
apt install -y \
    build-essential \
    pkg-config \
    clang \
    git \
    curl \
    xorg \
    xinit \
    xterm \
    x11-utils \
    libx11-dev \
    libcairo2-dev \
    libxft-dev \
    libxinerama-dev \
    libxrandr-dev \
    libxcursor-dev

echo ">>> [6/6] GNUstep Masaüstü & Uygulama Ekosistemi Kuruluyor..."
apt install -y \
    gnustep \
    gnustep-devel \
    gnustep-games \
    gworkspace.app \
    terminal.app \
    systempreferences.app \
    cynthiune.app \
    edenmath.app \
    gnumail.app \
    addressmanager.app \
    aclock.app \
    affiche.app || true

echo ">>> [7/7] Masaüstü test yapılandırması (.xinitrc) oluşturuluyor..."
cat << 'EOF' > /home/gemini/.xinitrc
#!/bin/bash
# GNUstep ortamını yükle
if [ -f /usr/share/GNUstep/Makefiles/GNUstep.sh ]; then
    . /usr/share/GNUstep/Makefiles/GNUstep.sh
fi

# Mac Menü Stili ve Görünüm
defaults write NSGlobalDomain NSMenuInterfaceStyle NSMacintoshInterfaceStyle

# Klasik Mac Masaüstü Rengi (Sakin Retro Mavi-Gri)
xsetroot -solid "#4a6984"

# Örnek terminal başlat
xterm -geometry 80x24+80+100 -title "Terminal - Classic Mac" &

# Eğer GNUstep Terminal varsa başlat
if command -v openapp &>/dev/null; then
    openapp Terminal &
fi

# OS7WM Başlat
if [ -f /workspace/project/os7wm/os7wm ]; then
    exec /workspace/project/os7wm/os7wm
else
    exec xterm
fi
EOF

chmod +x /home/gemini/.xinitrc
cp /home/gemini/.xinitrc /root/.xinitrc
chown gemini:gemini /home/gemini/.xinitrc

echo ">>> Kurulum Tamamlandı!"
echo "Şimdi /workspace/project/os7wm dizinine gidip derleme yapabilir ve 'startx' diyerek test edebilirsiniz."
