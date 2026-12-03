#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LFS=/mnt/lfs
WORK="$ROOT/.build"
DIST="$ROOT/dist"
INITRD="$WORK/initramfs"
ISO_ROOT="$WORK/iso"
JOBS="\${JOBS:-2}"
MAX_ISO_BYTES=$((400 * 1024 * 1024))

for tool in busybox grub-mkrescue xorriso mksquashfs mke2fs cpio gzip; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "[BlueHat] Missing host tool: $tool" >&2
    exit 1
  }
done

sudo mkdir -p "$LFS/usr/share/bluehat" "$LFS/usr/bin" "$LFS/root" "$LFS/opt/bluehat"
sudo install -m 0644 "$ROOT/blUE.png" "$LFS/usr/share/bluehat/blUE.png"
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
EOF
sudo tee "$LFS/etc/fstab" >/dev/null <<'EOF'
proc /proc proc nosuid,noexec,nodev 0 0
sysfs /sys sysfs nosuid,noexec,nodev 0 0
devpts /dev/pts devpts gid=5,mode=620 0 0
tmpfs /run tmpfs mode=0755,nosuid,nodev 0 0
tmpfs /tmp tmpfs mode=1777,nosuid,nodev 0 0
EOF

KERNEL="$(find "$LFS/boot" -maxdepth 1 -type f -name 'vmlinuz*' -print -quit)"
[[ -n "$KERNEL" ]] || { echo "[BlueHat] No kernel found in $LFS/boot" >&2; exit 1; }
sudo ln -sfn "$(basename "$KERNEL")" "$LFS/boot/vmlinuz"

rm -rf "$INITRD" "$ISO_ROOT"
mkdir -p "$INITRD"/{bin,dev,proc,sys,run,cdrom,lower,rw,newroot} "$ISO_ROOT/boot/grub"
cp "$(command -v busybox)" "$INITRD/bin/busybox"
chmod 0755 "$INITRD/bin/busybox"
for app in sh mount umount mkdir sleep mdev losetup switch_root echo mknod; do
  ln -s busybox "$INITRD/bin/$app"
done

cat > "$INITRD/init" <<'EOF'
#!/bin/sh
export PATH=/bin
echo "[BlueHat] Starting compressed live system"
mount -t devtmpfs devtmpfs /dev
mount -t proc proc /proc
mount -t sysfs sysfs /sys
mdev -s
mknod -m 0600 /dev/loop0 b 7 0
i=0
mounted=0
while [ "$i" -lt 45 ] && [ "$mounted" -eq 0 ]; do
  mdev -s
  for dev in /dev/sr0 /dev/sd[a-z] /dev/sd[a-z][0-9] /dev/nvme*n1 /dev/nvme*n1p* /dev/mmcblk*; do
    [ -b "$dev" ] || continue
    if mount -t iso9660 -o ro "$dev" /cdrom 2>/dev/null; then
      if [ -s /cdrom/boot/bluehat-rootfs.squashfs ]; then
        mounted=1
        break
      fi
      umount /cdrom
    fi
  done
  [ "$mounted" -eq 1 ] || sleep 1
  i=$((i + 1))
done
if [ "$mounted" -ne 1 ]; then
  echo "[BlueHat] Boot ISO filesystem was not found on optical or USB media"
  exec sh
fi
losetup /dev/loop0 /cdrom/boot/bluehat-rootfs.squashfs || exec sh
mount -t squashfs -o ro /dev/loop0 /lower || exec sh
mount -t tmpfs tmpfs /rw || exec sh
mkdir -p /rw/upper /rw/work
mount -t overlay overlay -o lowerdir=/lower,upperdir=/rw/upper,workdir=/rw/work /newroot || exec sh
mkdir -p /newroot/var/lib/bluehat/live-root /newroot/var/lib/bluehat/live-rw
mount -o move /lower /newroot/var/lib/bluehat/live-root
mount -o move /rw /newroot/var/lib/bluehat/live-rw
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
echo "[BlueHat] Compressing the root filesystem once with SquashFS/XZ"
sudo mksquashfs "$LFS" "$ISO_ROOT/boot/bluehat-rootfs.squashfs" \
  -comp xz -Xdict-size 100% -b 1M -noappend -all-root -no-xattrs -no-progress -processors "$JOBS"

cat > "$ISO_ROOT/boot/grub/grub.cfg" <<'EOF'
set timeout=5
set default=0
menuentry "BlueHat Linux" {
    linux /boot/vmlinuz console=tty0 console=ttyS0,115200n8 systemd.show_status=true
    initrd /boot/bluehat-initramfs.cpio.gz
}
menuentry "BlueHat Linux (safe graphics)" {
    linux /boot/vmlinuz nomodeset console=tty0 console=ttyS0,115200n8 systemd.show_status=true
    initrd /boot/bluehat-initramfs.cpio.gz
}
EOF

mkdir -p "$DIST"
grub-mkrescue -o "$DIST/bluehat-x86_64.iso" "$ISO_ROOT" >/dev/null
chmod 0644 "$DIST/bluehat-x86_64.iso"
ISO_BYTES="$(stat -c '%s' "$DIST/bluehat-x86_64.iso")"
echo "[BlueHat] ISO size: $((ISO_BYTES / 1024 / 1024)) MiB"
if [[ "$ISO_BYTES" -gt "$MAX_ISO_BYTES" ]]; then
  echo "[BlueHat] ISO exceeds the strict 400 MiB target." >&2
  exit 1
fi
rm -rf "$ISO_ROOT" "$INITRD"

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
  grep -Eqi 'Starting compressed live system|BlueHat Linux|Reached target.*Multi-User' "$WORK/qemu-boot.log" || {
    echo "[BlueHat] Boot marker not found in QEMU log" >&2
    exit 1
  }
  echo "[BlueHat] QEMU boot smoke test passed."
fi
