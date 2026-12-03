#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LFS=/mnt/lfs
WORK="$ROOT/.build"
DIST="$ROOT/dist"
INITRD="$WORK/initramfs"
ISO_ROOT="$WORK/iso"

for tool in busybox grub-mkrescue xorriso mke2fs truncate cpio gzip; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "[BlueHat] Missing host tool: $tool" >&2
    exit 1
  }
done

sudo mkdir -p "$LFS/usr/share/bluehat" "$LFS/usr/bin" "$LFS/root" "$LFS/opt/bluehat"
sudo install -m 0644 "$ROOT/blUE.png" "$LFS/usr/share/bluehat/blUE.png"
sudo install -m 0644 "$ROOT/src/bluehat-ui.cpp" "$LFS/tmp/bluehat-ui.cpp"
sudo chroot "$LFS" /usr/bin/g++ -std=c++17 -Os -pipe -static -s /tmp/bluehat-ui.cpp -o /usr/bin/bluehat-ui
sudo rm -f "$LFS/tmp/bluehat-ui.cpp"
sudo chmod 0755 "$LFS/usr/bin/bluehat-ui"
printf 'root:bluehat\n' | sudo chroot "$LFS" /usr/sbin/chpasswd

sudo ln -sfn /cdrom/opt/bluehat/rootfs.tar.gz "$LFS/opt/bluehat/rootfs.tar.gz"
sudo tee "$LFS/etc/hostname" >/dev/null <<'EOF'
BlueHat
EOF
sudo tee "$LFS/etc/issue" >/dev/null <<'EOF'

  ____  _          _   _       _
 | __ )| |_   _  ___| | | | __ _| |_
 |  _ \| | | | |/ _ \ |_| |/ _X | __|
 | |_) | | |_| |  __/  _  | (_| | |_
 |____/|_|\__,_|\___|_| |_|\__,_|\__|

 BlueHat Linux - Linux From Scratch 13.1
Live login: root / bluehat
EOF
sudo tee "$LFS/root/.bash_profile" >/dev/null <<'EOF'
if [ -f "$HOME/.bashrc" ]; then . "$HOME/.bashrc"; fi
EOF
sudo tee "$LFS/root/.bashrc" >/dev/null <<'EOF'
case $- in
  *i*)
    clear 2>/dev/null || true
    bluehat-ui banner
    printf '\nWelcome to BlueHat Linux.\n'
    printf 'Base system: Linux From Scratch 13.1-systemd\n'
    if [ -x /usr/bin/startx ] && [ -x /usr/bin/bluehat-session ] && [ -z "${DISPLAY:-}" ] && tty -s; then exec startx /usr/bin/bluehat-session -- :0 vt1; fi
    printf 'Desktop and graphical installer migration is in progress.\n\n'
    ;;
esac
EOF
sudo tee "$LFS/etc/fstab" >/dev/null <<'EOF'
LABEL=BLUEHAT / ext4 defaults 1 1
proc /proc proc nosuid,noexec,nodev 0 0
sysfs /sys sysfs nosuid,noexec,nodev 0 0
devpts /dev/pts devpts gid=5,mode=620 0 0
tmpfs /run tmpfs mode=0755,nosuid,nodev 0 0
tmpfs /tmp tmpfs mode=1777,nosuid,nodev 0 0
EOF

KERNEL="$(find "$LFS/boot" -maxdepth 1 -type f -name 'vmlinuz*' -print -quit)"
[[ -n "$KERNEL" ]] || { echo "[BlueHat] No kernel found in $LFS/boot" >&2; exit 1; }
sudo ln -sfn "$(basename "$KERNEL")" "$LFS/boot/vmlinuz"
ROOTFS_BYTES="$(sudo du -sb "$LFS" | awk '{print $1}')"
ROOTFS_MIB=$(( (ROOTFS_BYTES * 135 / 100 / 1048576) + 768 ))
mkdir -p "$DIST" "$WORK"
ROOTFS_IMAGE="$WORK/bluehat-rootfs.img"
ROOTFS_ARCHIVE="$WORK/bluehat-rootfs.tar.gz"
rm -f "$ROOTFS_IMAGE" "$ROOTFS_ARCHIVE"
sudo tar --numeric-owner --xattrs --acls --one-file-system \
  --exclude='./dev/*' --exclude='./proc/*' --exclude='./sys/*' \
  --exclude='./run/*' --exclude='./tmp/*' --exclude='./mnt/*' \
  --exclude='./media/*' --exclude='./lost+found' \
  --exclude='./opt/bluehat/rootfs.tar.gz' \
  -czf "$ROOTFS_ARCHIVE" -C "$LFS" .
test -s "$ROOTFS_ARCHIVE"
truncate -s "${ROOTFS_MIB}M" "$ROOTFS_IMAGE"
sudo mke2fs -q -F -t ext4 -L BLUEHAT -d "$LFS" "$ROOTFS_IMAGE"

rm -rf "$INITRD" "$ISO_ROOT"
mkdir -p "$INITRD"/{bin,dev,proc,sys,run,cdrom,newroot} "$ISO_ROOT/boot/grub"
cp "$(command -v busybox)" "$INITRD/bin/busybox"
chmod 0755 "$INITRD/bin/busybox"
for app in sh mount umount mkdir sleep mdev losetup switch_root echo mknod; do
  ln -s busybox "$INITRD/bin/$app"
done

cat > "$INITRD/init" <<'EOF'
#!/bin/sh
export PATH=/bin
mount -t devtmpfs devtmpfs /dev
mount -t proc proc /proc
mount -t sysfs sysfs /sys
mdev -s
mknod -m 0600 /dev/loop0 b 7 0
echo "[BlueHat] Waiting for installation media"
i=0
while [ ! -b /dev/sr0 ] && [ "$i" -lt 30 ]; do
  sleep 1
  i=$((i + 1))
  mdev -s
done
if [ ! -b /dev/sr0 ]; then
  echo "[BlueHat] CD-ROM device /dev/sr0 not found"
  exec sh
fi
mount -t iso9660 -o ro /dev/sr0 /cdrom || exec sh
losetup /dev/loop0 /cdrom/boot/bluehat-rootfs.img || exec sh
mount -t ext4 /dev/loop0 /newroot || exec sh
mkdir -p /newroot/cdrom /newroot/dev /newroot/proc /newroot/sys /newroot/run
mount -o move /cdrom /newroot/cdrom
mount -o move /dev /newroot/dev
mount -o move /proc /newroot/proc
mount -o move /sys /newroot/sys
mount -o move /run /newroot/run
exec switch_root /newroot /sbin/init
EOF
chmod 0755 "$INITRD/init"

(
  cd "$INITRD"
  find . -print0 | cpio --null -o --format=newc --owner=0:0 2>/dev/null | gzip -9
) > "$ISO_ROOT/boot/bluehat-initramfs.cpio.gz"
cp "$KERNEL" "$ISO_ROOT/boot/vmlinuz"
cp "$ROOTFS_IMAGE" "$ISO_ROOT/boot/bluehat-rootfs.img"
cp "$ROOTFS_ARCHIVE" "$ISO_ROOT/opt/bluehat/rootfs.tar.gz"
cat > "$ISO_ROOT/boot/grub/grub.cfg" <<'EOF'
set timeout=5
set default=0
menuentry "BlueHat Linux (LFS Live)" {
    linux /boot/vmlinuz console=tty0 console=ttyS0,115200n8 systemd.show_status=true
    initrd /boot/bluehat-initramfs.cpio.gz
}
menuentry "BlueHat Linux (safe graphics)" {
    linux /boot/vmlinuz nomodeset console=tty0 console=ttyS0,115200n8 systemd.show_status=true
    initrd /boot/bluehat-initramfs.cpio.gz
}
EOF

grub-mkrescue -o "$DIST/bluehat-x86_64.iso" "$ISO_ROOT" >/dev/null
chmod 0644 "$DIST/bluehat-x86_64.iso"
rm -rf "$ROOTFS_IMAGE" "$ROOTFS_ARCHIVE" "$ISO_ROOT" "$INITRD"
echo "[BlueHat] ISO created: $DIST/bluehat-x86_64.iso"
echo "[BlueHat] ISO size: $(stat -c '%s' "$DIST/bluehat-x86_64.iso") bytes"

if command -v qemu-system-x86_64 >/dev/null 2>&1; then
  echo "[BlueHat] Running QEMU boot smoke test"
  set +e
  timeout 180s qemu-system-x86_64 -machine accel=tcg -m 2048 -smp 2 \
    -cdrom "$DIST/bluehat-x86_64.iso" -boot d -nographic -no-reboot \
    > "$WORK/qemu-boot.log" 2>&1
  status=$?
  set -e
  cat "$WORK/qemu-boot.log"
  if [[ "$status" -ne 124 && "$status" -ne 0 ]]; then
    echo "[BlueHat] QEMU exited unexpectedly: $status" >&2
    exit 1
  fi
  grep -Eqi 'login:|BlueHat Linux|Reached target.*Multi-User' "$WORK/qemu-boot.log" || {
    echo "[BlueHat] Boot marker not found in QEMU log" >&2
    exit 1
  }
  echo "[BlueHat] QEMU boot smoke test passed."
fi
