#!/bin/bash
# Punta OS — Pure Debian 13 (Trixie) Backport Builder for GStreamer 1.28.x + WPEWebKit 2.54.x
#
# Fetches ONLY source packages (deb-src) from Debian forky and compiles them
# 100% against Debian 13 (Trixie) binary libraries inside an isolated chroot.
# Built .deb packages are cached in iso/local-debs/ and automatically picked up
# by iso/build_punta_iso.sh on subsequent ISO builds.
#
# Usage:
#   sudo bash iso/build_web_stack_debs.sh            # Build full stack (resumable)
#   sudo bash iso/build_web_stack_debs.sh --clean    # Wipe cached debs & chroot and rebuild
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
    echo "HATA: Bu betik root (sudo) olarak calistirilmalidir." >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
WORK_DIR="$SCRIPT_DIR/work-web-stack"
CHROOT_DIR="$WORK_DIR/chroot"
OUT_DEBS="$SCRIPT_DIR/local-debs"
SUITE="trixie"
SRC_SUITE="forky"
MIRROR="${PUNTA_DEBIAN_MIRROR:-http://deb.debian.org/debian}"
JOBS_GST="${PUNTA_GST_JOBS:-$(nproc)}"
JOBS_WEBKIT="${PUNTA_WEBKIT_JOBS:-4}"

if [ "${1:-}" = "--clean" ]; then
    echo ">>> Temizleniyor: $OUT_DEBS ve $WORK_DIR"
    rm -rf "$OUT_DEBS" "$WORK_DIR"
fi

mkdir -p "$WORK_DIR" "$OUT_DEBS"

for tool in debootstrap chroot; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "HATA: Gerekli arac eksik: $tool (sudo apt install debootstrap)" >&2
        exit 1
    fi
done

cleanup() {
    set +e
    for mp in dev/pts dev proc sys run; do
        if mountpoint -q "$CHROOT_DIR/$mp" 2>/dev/null; then
            umount "$CHROOT_DIR/$mp" 2>/dev/null || umount -l "$CHROOT_DIR/$mp" 2>/dev/null || true
        fi
    done
}
trap cleanup EXIT

if [ ! -f "$CHROOT_DIR/etc/debian_version" ]; then
    echo ">>> [1/4] Temiz Debian 13 ($SUITE) derleme chroot'u kuruluyor..."
    debootstrap --arch=amd64 --variant=minbase "$SUITE" "$CHROOT_DIR" "$MIRROR"
else
    echo ">>> [1/4] Mevcut Debian 13 derleme chroot'u kullaniliyor: $CHROOT_DIR"
fi

cat > "$CHROOT_DIR/etc/apt/sources.list" <<EOF
deb $MIRROR $SUITE main contrib non-free non-free-firmware
deb $MIRROR $SUITE-updates main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security $SUITE-security main contrib non-free non-free-firmware
deb-src $MIRROR $SRC_SUITE main contrib non-free non-free-firmware
EOF

cp -L /etc/resolv.conf "$CHROOT_DIR/etc/resolv.conf" 2>/dev/null || true

for mp in dev dev/pts proc sys run; do
    mkdir -p "$CHROOT_DIR/$mp"
done
mountpoint -q "$CHROOT_DIR/dev"     || mount --bind /dev "$CHROOT_DIR/dev"
mountpoint -q "$CHROOT_DIR/dev/pts" || mount --bind /dev/pts "$CHROOT_DIR/dev/pts"
mountpoint -q "$CHROOT_DIR/proc"    || mount -t proc proc "$CHROOT_DIR/proc"
mountpoint -q "$CHROOT_DIR/sys"     || mount -t sysfs sys "$CHROOT_DIR/sys"
mountpoint -q "$CHROOT_DIR/run"     || mount -t tmpfs tmpfs "$CHROOT_DIR/run"

echo ">>> [2/4] Derleme araclari kuruluyor..."
chroot "$CHROOT_DIR" /bin/bash -euo pipefail -c '
export DEBIAN_FRONTEND=noninteractive
export LANG=C.UTF-8
export LC_ALL=C.UTF-8
apt-get update
apt-get install -y --no-install-recommends \
    build-essential devscripts dpkg-dev fakeroot equivs lld \
    libdistro-info-perl ca-certificates curl xz-utils gzip pkg-config
mkdir -p /build/src /build/debs
'

# Copy any previously built .deb packages into chroot local repo for resumable builds
cp -f "$OUT_DEBS"/*.deb "$CHROOT_DIR/build/debs/" 2>/dev/null || true

refresh_local_repo() {
    chroot "$CHROOT_DIR" /bin/bash -euo pipefail -c '
    export DEBIAN_FRONTEND=noninteractive
    cd /build/debs
    dpkg-scanpackages -m . /dev/null 2>/dev/null | gzip -9c > Packages.gz
    echo "deb [trusted=yes] file:/build/debs ./" > /etc/apt/sources.list.d/punta-local-build.list
    cat > /etc/apt/preferences.d/punta-local-build <<PREF
Package: *
Pin: origin ""
Pin-Priority: 1001
PREF
    apt-get update
    apt-get upgrade -y --no-install-recommends
    '
}

build_source_pkg() {
    local pkg="$1"
    local jobs="$2"
    local extra_flags="${3:-}"
    local marker="$OUT_DEBS/.done-$pkg"

    if [ -f "$marker" ]; then
        echo ">>> [ATLANDI] $pkg zaten derlenmis ($marker)"
        return 0
    fi

    echo "============================================================"
    echo ">>> Derleniyor: $pkg (jobs=$jobs, hedef=Debian 13 $SUITE)"
    echo "============================================================"

    refresh_local_repo

    chroot "$CHROOT_DIR" /bin/bash -euo pipefail -c "
    export DEBIAN_FRONTEND=noninteractive
    export LANG=C.UTF-8
    export LC_ALL=C.UTF-8
    export DEBFULLNAME='Punta OS Builder'
    export DEBEMAIL='builder@punta.local'
    export DEB_BUILD_OPTIONS='nocheck noddebs parallel=$jobs'
    export DEB_BUILD_PROFILES='nocheck nodoc'
    export DEB_CFLAGS_MAINT_APPEND='-g0'
    export DEB_CXXFLAGS_MAINT_APPEND='-g0'
    $extra_flags

    rm -rf /build/src/$pkg
    mkdir -p /build/src/$pkg
    cd /build/src/$pkg

    apt-get source --download-only $pkg/$SRC_SUITE || apt-get source --download-only $pkg
    dpkg-source -x *.dsc src-tree
    cd src-tree

    # Bump version suffix so apt clearly recognizes Punta Trixie backport over stock Trixie
    dch --local '~punta13+' --distribution '$SUITE' --force-distribution 'Punta OS Debian 13 backport' </dev/null

    # Debian 13 (Trixie) compat tweaks for optional Forky-only build-deps
    if [ '$pkg' = 'gst-plugins-bad1.0' ]; then
        sed -i '/libtensorflow-lite-dev/d' debian/control
        sed -i 's|-Daja=disabled -Dqt6d3d11=disabled|-Daja=disabled -Dqt6d3d11=disabled -Dtflite=disabled -Dvulkan-video=disabled|g' debian/rules
        sed -i '/libgsttflite\.so/d' debian/rules
        sed -i 's|-- -c4|-- -c0|g' debian/rules
    elif [ '$pkg' = 'wpewebkit' ]; then
        # GNU ld-only flag --reduce-memory-overheads is rejected by lld
        sed -i 's/-Wl,--reduce-memory-overheads//g' debian/rules
    fi

    apt-get build-dep -y --no-install-recommends .
    dpkg-buildpackage -b -uc -us -j$jobs

    cd /build/src/$pkg
    cp -f ./*.deb /build/debs/
    rm -rf /build/src/$pkg
    "

    cp -f "$CHROOT_DIR/build/debs/"*.deb "$OUT_DEBS/"
    touch "$marker"
    refresh_local_repo
}

echo ">>> [3/4] GStreamer 1.28.x + WPEBackend-fdo 1.16.1 yigini derleniyor..."
for gpkg in \
    gstreamer1.0 \
    gst-plugins-base1.0 \
    gst-plugins-good1.0 \
    libnice \
    gst-plugins-bad1.0 \
    gst-plugins-ugly1.0 \
    gst-libav1.0 \
    wpebackend-fdo; do
    build_source_pkg "$gpkg" "$JOBS_GST"
done

echo ">>> [4/4] WPEWebKit 2.54.x derleniyor (lld + -g0, jobs=$JOBS_WEBKIT)..."
build_source_pkg "wpewebkit" "$JOBS_WEBKIT" "export DEB_LDFLAGS_MAINT_APPEND='-fuse-ld=lld'"

# Generate final Packages.gz inside iso/local-debs/ for build_punta_iso.sh
chroot "$CHROOT_DIR" /bin/bash -euo pipefail -c '
cd /build/debs
dpkg-scanpackages -m . /dev/null 2>/dev/null | gzip -9c > Packages.gz
'
cp -f "$CHROOT_DIR/build/debs/Packages.gz" "$OUT_DEBS/Packages.gz"

echo "============================================================"
echo ">>> TAMAMLANDI! Tum Debian 13 uyumlu .deb paketleri hazir:"
echo "    $OUT_DEBS"
ls -lh "$OUT_DEBS"/*.deb | tail -n 15
echo ">>> Simdi normal ISO derlemesini calistirabilirsiniz:"
echo "    sudo bash iso/build_punta_iso.sh"
echo "============================================================"
