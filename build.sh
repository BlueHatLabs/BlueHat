#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="${WORK_DIR:-$ROOT/.build}"
DIST="$ROOT/dist"
KERNEL_VERSION="${KERNEL_VERSION:-6.12.58}"
BUSYBOX_VERSION="${BUSYBOX_VERSION:-1.37.0}"
JOBS="${JOBS:-32}"

if [[ "$EUID" -ne 0 ]]; then
  echo "Run with sudo: sudo ./build.sh" >&2
  exit 1
fi

for cmd in make gcc g++ bc bison flex xz cpio gzip wget rsync xorriso grub-mkrescue ldd python3; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "Missing build dependency: $cmd" >&2; exit 1; }
done

mkdir -p "$WORK/src" "$WORK/rootfs" "$WORK/initramfs" "$DIST" "$WORK/ui"
rm -rf "$WORK/rootfs" "$WORK/initramfs"
mkdir -p "$WORK/rootfs" "$WORK/initramfs"

fetch_source() {
  local url="$1" file="$2"
  if [[ -s "$file" ]]; then return 0; fi
  wget --https-only --timeout=30 --tries=3 -O "$file" "$url"
}

ALPINE_MIRRORS=()
load_alpine_mirrors() {
  local list="$WORK/src/alpine-mirrors.txt"
  local mirror
  if [[ ! -s "$list" ]]; then
    wget --https-only --timeout=15 --tries=2 -O "$list" \
      "https://mirrors.alpinelinux.org/mirrors.txt" 2>/dev/null || true
  fi
  if [[ -s "$list" ]]; then
    while IFS= read -r mirror; do
      mirror="${mirror%/}"
      [[ -n "$mirror" ]] || continue
      [[ "$mirror" == http://* || "$mirror" == https://* ]] || continue
      [[ "$mirror" == *[[:space:]]* ]] && continue
      mirror="https://${mirror#http://}"
      ALPINE_MIRRORS+=("$mirror")
    done < "$list"
  fi
  ALPINE_MIRRORS+=(
    "https://dl-cdn.alpinelinux.org/alpine"
    "https://eu.edge.kernel.org/alpine"
    "https://ftp.halifax.rwth-aachen.de/alpine"
    "https://mirror1.hs-esslingen.de/pub/Mirrors/alpine"
    "https://mirrors.nju.edu.cn/alpine"
    "https://mirrors.aliyun.com/alpine"
    "https://mirrors.pardisco.co/alpine"
    "https://mirror.math.princeton.edu/pub/alpinelinux"
    "https://alpine.ethz.ch/alpine"
  )
  local unique=() seen=" "
  for mirror in "${ALPINE_MIRRORS[@]}"; do
    if [[ "$seen" != *" $mirror "* ]]; then
      unique+=("$mirror")
      seen+="$mirror "
    fi
  done
  ALPINE_MIRRORS=("${unique[@]}")
}

fetch_from_alpine_mirrors() {
  local relative="$1" destination="$2" mirror
  local attempt=0
  for mirror in "${ALPINE_MIRRORS[@]}"; do
    attempt=$((attempt + 1))
    echo "[BlueHat] Download attempt $attempt: $mirror/$relative"
    if wget --https-only --timeout=25 --tries=2 --retry-connrefused \
      -O "$destination.tmp" "$mirror/$relative"; then
      mv "$destination.tmp" "$destination"
      return 0
    fi
    rm -f "$destination.tmp"
  done
  echo "[BlueHat] All Alpine mirrors failed for $relative" >&2
  return 1
}

echo "[BlueHat] Fetching Linux $KERNEL_VERSION"
fetch_source "https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-$KERNEL_VERSION.tar.xz" "$WORK/src/linux-$KERNEL_VERSION.tar.xz"
if [[ ! -d "$WORK/src/linux-$KERNEL_VERSION" ]]; then
  tar -C "$WORK/src" -xf "$WORK/src/linux-$KERNEL_VERSION.tar.xz"
fi
KERNEL_SRC="$WORK/src/linux-$KERNEL_VERSION"
KERNEL_BUILD="$WORK/kernel-build"
mkdir -p "$KERNEL_BUILD"
if [[ ! -s "$KERNEL_BUILD/.config" ]]; then make -C "$KERNEL_SRC" O="$KERNEL_BUILD" x86_64_defconfig; fi
"$KERNEL_SRC/scripts/kconfig/merge_config.sh" -m -O "$KERNEL_BUILD" "$KERNEL_BUILD/.config" "$ROOT/config/kernel.fragment"
"$KERNEL_SRC/scripts/config" --file "$KERNEL_BUILD/.config" \
  --enable PRINTK --enable TTY --enable EARLY_PRINTK --enable SERIAL_8250 --enable SERIAL_8250_CONSOLE \
  --enable DEVTMPFS --enable DEVTMPFS_MOUNT --enable PROC_FS --enable SYSFS --enable TMPFS \
  --enable EXT4_FS --enable MSDOS_PARTITION --enable EFI_PARTITION \
  --enable PCI --enable BLOCK --enable SCSI --enable BLK_DEV_SD --enable ATA --enable SATA_AHCI \
  --enable VIRTIO --enable VIRTIO_PCI --enable VIRTIO_BLK --enable VIRTIO_NET \
  --enable E1000 --enable E1000E --enable NET --enable INET --enable UNIX --enable PACKET \
  --enable BINFMT_ELF --disable DEBUG_INFO --disable DEBUG_INFO_DWARF5 \
  --disable KALLSYMS_ALL --disable KGDB --disable KPROBES --disable LOCALVERSION_AUTO
make -C "$KERNEL_SRC" O="$KERNEL_BUILD" olddefconfig
make -C "$KERNEL_SRC" O="$KERNEL_BUILD" -j"$JOBS" bzImage

R="$WORK/rootfs"
mkdir -p "$R/boot"
install -m 0644 "$KERNEL_BUILD/arch/x86/boot/bzImage" "$R/boot/vmlinuz"

ALPINE_VERSION="${ALPINE_VERSION:-3.22.2}"
ALPINE_BRANCH="${ALPINE_VERSION%.*}"
ALPINE_ARCH="x86_64"
load_alpine_mirrors
ALPINE_ROOTFS="$WORK/src/alpine-minirootfs-$ALPINE_VERSION-$ALPINE_ARCH.tar.gz"
echo "[BlueHat] Fetching Alpine $ALPINE_VERSION minirootfs (mirror failover enabled)"
fetch_from_alpine_mirrors "v$ALPINE_BRANCH/releases/$ALPINE_ARCH/alpine-minirootfs-$ALPINE_VERSION-$ALPINE_ARCH.tar.gz" "$ALPINE_ROOTFS"
tar -xzf "$ALPINE_ROOTFS" -C "$R"
mkdir -p "$WORK/apk-cache" "$R/var/cache/apk"
cp -an "$WORK/apk-cache/." "$R/var/cache/apk/" 2>/dev/null || true
APK_PACKAGES=(
  alpine-base apk-tools bash busybox-openrc
  xorg-server xf86-video-vesa xf86-input-libinput xinit xauth openbox tint2 pcmanfm xterm dbus
  mesa-dri-gallium font-dejavu xkeyboard-config
  util-linux e2fsprogs grub grub-bios openssl fltk fltk-dev build-base
)
APK_OK=0
APK_MIRROR_INDEX=0
for mirror in "${ALPINE_MIRRORS[@]}"; do
  APK_MIRROR_INDEX=$((APK_MIRROR_INDEX + 1))
  echo "[BlueHat] Trying Alpine APK mirror $APK_MIRROR_INDEX/${#ALPINE_MIRRORS[@]}: $mirror"
  cat > "$R/etc/apk/repositories" <<EOF
$mirror/v$ALPINE_BRANCH/main
$mirror/v$ALPINE_BRANCH/community
EOF
  if chroot "$R" /sbin/apk --initdb --keys-dir /etc/apk/keys --repositories-file /etc/apk/repositories update &&
     chroot "$R" /sbin/apk --keys-dir /etc/apk/keys --repositories-file /etc/apk/repositories add "${APK_PACKAGES[@]}"; then
    APK_OK=1
    break
  fi
  echo "[BlueHat] Mirror failed; trying the next one"
done
if [[ "$APK_OK" -ne 1 ]]; then
  echo "[BlueHat] Every configured Alpine mirror failed" >&2
  exit 1
fi
cp -an "$R/var/cache/apk/." "$WORK/apk-cache/" 2>/dev/null || true
mkdir -p "$R"/{dev,proc,sys,run,tmp,root,home,boot/grub,etc/init.d,etc/network,var/log,var/tmp,usr/bin,usr/sbin,opt/bluehat,usr/share/bluehat}
rsync -a "$ROOT/rootfs/" "$R/"
chmod 1777 "$R/tmp" "$R/var/tmp"
ln -sfn /bin/ash "$R/bin/sh"
cat > "$R/etc/profile" <<'EOF'
export PATH=/bin:/sbin:/usr/bin:/usr/sbin
export HOME=/root
export TERM=${TERM:-linux}
export TERMINFO=/usr/share/terminfo
export CLICOLOR=1
export FORCE_COLOR=1
export PS1='\[\033[1;36m\]bluehat\[\033[0;37m\]:\[\033[1;34m\]\w\[\033[0m\]# '
umask 022
EOF
cat > "$R/etc/issue" <<'EOF'

  ____  _          _   _       _
 | __ )| |_   _  ___| | | | __ _| |_
 |  _ \| | | | |/ _ \ |_| |/ _` | __|
 | |_) | | |_| |  __/  _  | (_| | |_
 |____/|_|\__,_|\___|_| |_|\__,_|\__|

 BlueHat Linux - minimal x86_64 system
EOF
cat > "$R/etc/passwd" <<'EOF'
root:x:0:0:root:/root:/bin/ash
EOF
cat > "$R/etc/shadow" <<'EOF'
root:!:19700:0:99999:7:::
EOF
chmod 0600 "$R/etc/shadow"
cat > "$R/etc/group" <<'EOF'
root:x:0:
wheel:x:10:root
users:x:100:
EOF
cat > "$R/etc/motd" <<'EOF'
Welcome to BlueHat Linux.
This is a minimal command-line system. Type 'help' for built-in commands.
EOF
cat > "$R/root/.profile" <<'EOF'
. /etc/profile
clear 2>/dev/null
bluehat-ui banner 2>/dev/null || cat /etc/issue
echo
printf "\033[1;37m  Welcome to BlueHat Linux. Type help or bluehat-install.\033[0m\n"
echo
EOF
cat > "$R/usr/bin/help" <<'EOF'
#!/bin/ash
cat <<'HELP'
BlueHat quick help
------------------
help             Show this help
uname -a         Kernel and architecture
ip link          Network interfaces
udhcpc -i eth0   Request an IPv4 lease
ping 1.1.1.1     Test network connectivity
bluehat-install  Install BlueHat to a disk (ERASES the selected disk)
reboot           Restart the computer
poweroff         Shut down
HELP
EOF
chmod 0755 "$R/usr/bin/help"
chmod 0755 "$R/etc/init.d/rcS"

echo "[BlueHat] Building native C++ interface"
g++ -std=c++17 -Os -pipe -static -s "$ROOT/src/bluehat-ui.cpp" -o "$WORK/ui/bluehat-ui"
install -D -m 0755 "$WORK/ui/bluehat-ui" "$R/usr/bin/bluehat-ui"
install -D -m 0644 "$ROOT/blUE.png" "$R/usr/share/bluehat/blUE.png"
python3 "$ROOT/scripts/logo-to-ansi.py" "$ROOT/blUE.png" "$WORK/ui/logo.ans"
install -D -m 0644 "$WORK/ui/logo.ans" "$R/usr/share/bluehat/logo.ans"
cat > "$R/etc/dialogrc" <<'EOF'
use_colors = ON
screen_color = (WHITE,BLUE,ON)
shadow_color = (BLACK,BLACK,OFF)
dialog_color = (WHITE,BLUE,ON)
title_color = (YELLOW,BLUE,ON)
border_color = (CYAN,BLUE,ON)
button_active_color = (BLACK,CYAN,ON)
button_inactive_color = (WHITE,BLUE,OFF)
button_key_active_color = (YELLOW,CYAN,ON)
button_key_inactive_color = (YELLOW,BLUE,ON)
inputbox_color = (WHITE,BLACK,OFF)
inputbox_border_color = (CYAN,BLACK,ON)
menubox_color = (WHITE,BLUE,ON)
menubox_border_color = (CYAN,BLUE,ON)
item_color = (WHITE,BLUE,OFF)
item_selected_color = (BLACK,CYAN,ON)
tag_color = (YELLOW,BLUE,ON)
tag_selected_color = (BLACK,CYAN,ON)
EOF

echo "[BlueHat] Validating APK and graphical runtime"
chroot "$R" /sbin/apk --version >/dev/null
for app in Xorg openbox tint2 pcmanfm xterm startx apk; do
  chroot "$R" /bin/sh -c "command -v $app >/dev/null" || { echo "Missing desktop component: $app" >&2; exit 1; }
done
install -D -m 0644 "$ROOT/src/bluehat-installer.cpp" "$R/tmp/bluehat-installer.cpp"
echo "[BlueHat] Compiling native graphical installer"
chroot "$R" /bin/sh -c 'g++ -std=c++17 -O2 -pipe -s /tmp/bluehat-installer.cpp -o /usr/bin/bluehat-installer $(fltk-config --cxxflags --ldflags)'
rm -f "$R/tmp/bluehat-installer.cpp"
chroot "$R" /sbin/apk del build-base fltk-dev
chmod 0755 "$R/usr/bin/bluehat-installer"
ln -sfn /usr/bin/bluehat-installer "$R/usr/bin/bluehat-install"

echo "[BlueHat] Packing installable root filesystem"
tar -C "$R" --exclude=./boot/vmlinuz --exclude='./dev/*' --exclude='./proc/*' --exclude='./sys/*' --exclude='./run/*' --exclude='./tmp/*' -czf "$WORK/rootfs.tar.gz" .
cp "$WORK/rootfs.tar.gz" "$R/opt/bluehat/rootfs.tar.gz"

echo "[BlueHat] Building live initramfs"
STAGE="$WORK/initramfs"
rsync -aH "$R/" "$STAGE/"
install -D -m 0755 "$ROOT/scripts/live-init" "$STAGE/init"
mkdir -p "$STAGE/dev" "$STAGE/proc" "$STAGE/sys" "$STAGE/run"
(
  cd "$STAGE"
  find . -print0 | cpio --null -o --format=newc --owner=0:0 2>/dev/null | gzip -9
) > "$WORK/initramfs.cpio.gz"

echo "[BlueHat] Creating BIOS bootable ISO"
ISO_ROOT="$WORK/iso"
rm -rf "$ISO_ROOT"
mkdir -p "$ISO_ROOT/boot/grub"
cp "$R/boot/vmlinuz" "$ISO_ROOT/boot/vmlinuz"
cp "$WORK/initramfs.cpio.gz" "$ISO_ROOT/boot/bluehat-initramfs.cpio.gz"
cat > "$ISO_ROOT/boot/grub/grub.cfg" <<'EOF'
set timeout=5
set default=0

menuentry "BlueHat Linux (Live)" {
    linux /boot/vmlinuz quiet loglevel=0 earlyprintk=vga,keep console=tty0 console=ttyS0,115200n8 vt.global_cursor_default=0
    initrd /boot/bluehat-initramfs.cpio.gz
}

menuentry "BlueHat Linux (Live, safe console)" {
    linux /boot/vmlinuz nomodeset quiet loglevel=0 earlyprintk=vga,keep console=tty0 vt.global_cursor_default=0
    initrd /boot/bluehat-initramfs.cpio.gz
}
EOF
grub-mkrescue -o "$DIST/bluehat-x86_64.iso" "$ISO_ROOT" >/dev/null 2>&1
chmod 0644 "$DIST/bluehat-x86_64.iso"
ISO_BYTES="$(stat -c '%s' "$DIST/bluehat-x86_64.iso")"
echo "[BlueHat] ISO size: $ISO_BYTES bytes"
echo "[BlueHat] ISO created: $DIST/bluehat-x86_64.iso"
