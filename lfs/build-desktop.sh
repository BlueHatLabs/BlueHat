#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LFS=/mnt/lfs
JOBS="\${JOBS:-2}"
BLFS_CACHE="$ROOT/.cache/blfs/sources"
mkdir -p "$BLFS_CACHE"

if [[ ! -x "$LFS/sbin/init" || ! -d "$LFS/blfs_root" ]]; then
  echo "[BlueHat] LFS or BLFS tool tree is missing" >&2
  exit 1
fi

sudo install -D -m 0755 "$ROOT/lfs/build-desktop-in-chroot.sh" "$LFS/tmp/bluehat/build-desktop-in-chroot.sh"
sudo install -D -m 0644 "$ROOT/src/bluehat-installer.cpp" "$LFS/tmp/bluehat/bluehat-installer.cpp"
sudo install -D -m 0644 "$ROOT/src/bluehat-home.cpp" "$LFS/tmp/bluehat/bluehat-home.cpp"
sudo install -D -m 0755 "$ROOT/rootfs/usr/bin/bluehat-session" "$LFS/usr/bin/bluehat-session"
sudo install -D -m 0644 "$ROOT/blUE.png" "$LFS/usr/share/bluehat/blUE.png"
sudo install -d -m 0755 "$LFS/usr/share/fonts/dejavu"
sudo cp /usr/share/fonts/truetype/dejavu/DejaVuSans*.ttf "$LFS/usr/share/fonts/dejavu/"

cleanup() {
  for mountpoint in sources run sys proc dev; do
    sudo umount -R "$LFS/$mountpoint" 2>/dev/null || true
  done
  sudo rm -rf "$LFS/sources"
  find "$BLFS_CACHE" -mindepth 1 -type d -prune -exec rm -rf {} +
  find "$BLFS_CACHE" -type f -name '*.part' -delete
}
trap cleanup EXIT

for mountpoint in dev proc sys run; do
  sudo mount --rbind "/$mountpoint" "$LFS/$mountpoint"
  sudo mount --make-rslave "$LFS/$mountpoint"
done
sudo mkdir -p "$LFS/sources"
sudo mount --bind "$BLFS_CACHE" "$LFS/sources"
sudo rm -f "$LFS/etc/resolv.conf"
sudo cp -L /etc/resolv.conf "$LFS/etc/resolv.conf"
sudo chroot "$LFS" /usr/bin/env JOBS="$JOBS" /bin/bash /tmp/bluehat/build-desktop-in-chroot.sh
sudo rm -rf "$LFS/blfs_root" "$LFS/var/lib/jhalfs"
sudo rm -rf "$LFS/usr/share/doc" "$LFS/usr/share/man" "$LFS/usr/share/info" "$LFS/usr/share/gtk-doc"
