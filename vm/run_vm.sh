#!/bin/bash
# ==============================================================================
# Punta OS - Debian 13 (Trixie) QEMU Sanal Makine Başlatıcı
# ==============================================================================

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE_DIR="$(dirname "$DIR")"
IMAGE="$DIR/debian-13-nocloud-amd64.qcow2"
DISK_SIZE="+15G"
MEMORY="3072"
CPUS="2"
SSH_PORT="${SSH_PORT:-10022}"

if [ ! -f "$IMAGE" ]; then
    echo "Hata: Disk imajı bulunamadı: $IMAGE"
    echo "Lütfen imaj indirme işleminin tamamlanmasını bekleyin."
    exit 1
fi

# Diski genişlet (qemu-img varsa)
RESIZED_FLAG="$DIR/.resized"
if [ ! -f "$RESIZED_FLAG" ] && command -v qemu-img &>/dev/null; then
    echo "Disk alanı genişletiliyor ($DISK_SIZE)..."
    qemu-img resize "$IMAGE" "$DISK_SIZE"
    touch "$RESIZED_FLAG"
fi

MODE="${1:-gui}"
EXTRA_ARGS=()

case "$MODE" in
    gui)
        echo "Grafik modunda başlatılıyor (GTK/Std-VGA)..."
        EXTRA_ARGS+=(
            -vga std
            -display gtk
        )
        ;;
    vnc)
        echo "VNC modunda başlatılıyor (:1 -> localhost:5901)..."
        EXTRA_ARGS+=(
            -vga std
            -vnc :1
        )
        ;;
    console|nographic)
        echo "Seri konsol modunda başlatılıyor (Terminal)..."
        EXTRA_ARGS+=(
            -nographic
        )
        ;;
    *)
        echo "Kullanım: $0 [gui|console|vnc]"
        exit 1
        ;;
esac

echo "============================================================"
echo "Punta OS VM Başlatılıyor..."
echo "RAM: ${MEMORY}MB | CPU: ${CPUS} Çekirdek | KVM: Aktif"
echo "SSH Port Yönlendirme: localhost:${SSH_PORT} -> VM:22"
echo "Paylaşılan Dizin (VirtFS 9p): $BASE_DIR -> /mnt/puntashare"
echo "============================================================"

exec qemu-system-x86_64 \
    -enable-kvm \
    -cpu host \
    -smp "$CPUS" \
    -m "$MEMORY" \
    -drive file="$IMAGE",format=qcow2,if=virtio \
    -netdev user,id=net0 \
    -device virtio-net-pci,netdev=net0 \
    -audiodev none,id=snd0 -device intel-hda -device hda-duplex,audiodev=snd0 \
    -virtfs local,path="$BASE_DIR",mount_tag=puntashare,security_model=none,id=puntashare \
    "${EXTRA_ARGS[@]}"
