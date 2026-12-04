#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$ROOT/.build"
LFS=/mnt/lfs
JOBS="${JOBS:-$(nproc)}"
KERNEL_VERSION=7.1.8
JHALFS_SRC="$WORK/jhalfs"
JHALFS_VENV="$WORK/jhalfs-venv"
BOOKS="$WORK/books"
LFS_BOOK="$BOOKS/lfs-13.1"
BLFS_BOOK="$BOOKS/blfs-13.1"
KERNEL_SRC="$WORK/linux-$KERNEL_VERSION"
KERNEL_CONFIG="$WORK/kernel-$KERNEL_VERSION.config"
CACHE="${LFS_SOURCE_CACHE:-$ROOT/.cache/lfs/sources}"

need() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "[BlueHat] Missing host tool: $1" >&2
    exit 1
  }
}
for tool in git python3 wget make gcc g++ bison flex patch perl tar xz svn xsltproc sudo; do need "$tool"; done

mkdir -p "$WORK" "$CACHE" "$WORK/kernel-build" "$BOOKS"
sudo mkdir -p "$LFS"
sudo chown "$(id -u):$(id -g)" "$LFS"
"$ROOT/lfs/fetch-sources.sh"

if [[ ! -s "$CACHE/linux-$KERNEL_VERSION.tar.xz" ]]; then
  wget --https-only --timeout=45 --tries=5 --retry-connrefused \
    -O "$CACHE/linux-$KERNEL_VERSION.tar.xz.part" \
    "https://cdn.kernel.org/pub/linux/kernel/v7.x/linux-$KERNEL_VERSION.tar.xz"
  mv "$CACHE/linux-$KERNEL_VERSION.tar.xz.part" "$CACHE/linux-$KERNEL_VERSION.tar.xz"
fi
if [[ ! -d "$KERNEL_SRC" ]]; then tar -C "$WORK" -xf "$CACHE/linux-$KERNEL_VERSION.tar.xz"; fi

make -C "$KERNEL_SRC" O="$WORK/kernel-build" x86_64_defconfig
"$KERNEL_SRC/scripts/config" --file "$WORK/kernel-build/.config" \
  --enable BLK_DEV_LOOP --enable ISO9660_FS --enable EXT4_FS \
  --enable USB --enable USB_XHCI_HCD --enable USB_XHCI_PCI \
  --enable USB_EHCI_HCD --enable USB_EHCI_PCI --enable USB_STORAGE --enable USB_UAS \
  --enable SQUASHFS --enable SQUASHFS_XZ --enable OVERLAY_FS \
  --enable DRM_SIMPLEDRM --enable SYSFB_SIMPLEFB --module DRM_BOCHS \
  --enable SCSI --enable BLK_DEV_SR --enable SCSI_CDROM \
  --enable DEVTMPFS --enable DEVTMPFS_MOUNT --enable PROC_FS \
  --enable SYSFS --enable TMPFS --enable VIRTIO --enable VIRTIO_PCI \
  --enable VIRTIO_BLK --enable VIRTIO_NET --enable ATA --enable SATA_AHCI \
  --enable BLK_DEV_SD --enable BINFMT_ELF --enable SERIAL_8250 \
  --enable SERIAL_8250_CONSOLE --enable DRM --module DRM_AMDGPU \
  --enable DRM_AMDGPU_SI --enable DRM_AMDGPU_CIK --enable DRM_AMD_DC \
  --module DRM_RADEON --enable DRM_VGEM \
  --disable DEBUG_INFO --disable DEBUG_INFO_DWARF5 \
  --disable LOCALVERSION_AUTO
make -C "$KERNEL_SRC" O="$WORK/kernel-build" olddefconfig
cp "$WORK/kernel-build/.config" "$KERNEL_CONFIG"

if [[ ! -d "$JHALFS_SRC/.git" || ! -f "$JHALFS_SRC/setup.py" ]]; then
  rm -rf "$JHALFS_SRC"
  git clone --depth 1 https://github.com/automate-lfs/jhalfs.git "$JHALFS_SRC"
fi
if [[ ! -x "$JHALFS_VENV/bin/jhalfs" ]]; then
  python3 -m venv "$JHALFS_VENV"
  "$JHALFS_VENV/bin/pip" install --upgrade pip 'setuptools<81' wheel
  "$JHALFS_VENV/bin/pip" install -e "$JHALFS_SRC"
fi

if [[ ! -s "$LFS_BOOK/index.xml" ]]; then
  rm -rf "$LFS_BOOK"
  git clone --depth 1 --branch 13.1 https://github.com/lfs-book/lfs.git "$LFS_BOOK"
fi
if [[ ! -s "$BLFS_BOOK/index.xml" ]]; then
  rm -rf "$BLFS_BOOK"
  git clone --depth 1 --branch 13.1 https://github.com/lfs-book/blfs.git "$BLFS_BOOK"
fi

python3 - "$JHALFS_SRC/jhalfs/jhalfs.sh" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text()
old = '''  elif [[ "${BLFS_WORKING_COPY}" = "y" ]] ; then
    if [[ ! -d "$BLFS_WC_LOCATION/postlfs" ]] ; then
      echo " BLFS tools: This is not a working copy: $BLFS_WC_LOCATION."
      exit 2
    fi
    BLFS_TREE=$(cd "$BLFS_WC_LOCATION"; svn info | grep '^URL' | sed 's@.*BLFS/@@')
    BLFS_BRANCH_ID=$(echo "$BLFS_TREE" | sed -e 's@trunk/BOOK@development@' \\
                                             -e 's@branches/@branch-@' \\
                                             -e 's@tags/@@' \\
                                             -e 's@/BOOK@@')
'''
new = '''  elif [[ "${BLFS_WORKING_COPY}" = "y" ]] ; then
    if [[ ! -d "$BLFS_WC_LOCATION/postlfs" || ! -s "$BLFS_WC_LOCATION/index.xml" ]] ; then
      echo " BLFS tools: This is not a valid BLFS book tree: $BLFS_WC_LOCATION."
      exit 2
    fi
    if [[ -d "$BLFS_WC_LOCATION/.git" ]]; then
      BLFS_BRANCH_ID=$(git -C "$BLFS_WC_LOCATION" branch --show-current)
      [[ -n "$BLFS_BRANCH_ID" ]] || BLFS_BRANCH_ID="13.1"
      BLFS_TREE="tags/$BLFS_BRANCH_ID/BOOK"
    else
      BLFS_TREE=$(cd "$BLFS_WC_LOCATION"; svn info | grep '^URL' | sed 's@.*BLFS/@@')
      BLFS_BRANCH_ID=$(echo "$BLFS_TREE" | sed -e 's@trunk/BOOK@development@' \\
                                               -e 's@branches/@branch-@' \\
                                               -e 's@tags/@@' \\
                                               -e 's@/BOOK@@')
    fi
'''
if old not in source:
    raise SystemExit("Could not locate jhalfs BLFS working-copy block; refusing unsafe patch")
source = source.replace(old, new, 1)
needle = 'load_file configuration "Loading config params from <configuration>"\n'
if needle not in source:
    raise SystemExit("Could not locate jhalfs configuration load point")
source = source.replace(needle, needle + '\n# BlueHat builds use the stable book sources and do not use jhalfs optimization prompts.\nOPTIMIZE=${OPTIMIZE:-0}\n', 1)
path.write_text(source)
PY


mkdir -p "$HOME/.jhalfs"
cat > "$HOME/.jhalfs/config" <<EOF
CONFIG_BOOK_LFS_SYSD=y
CONFIG_PROGNAME="lfs"
CONFIG_INITSYS="systemd"
CONFIG_RUN_ME="./jhalfs run"
CONFIG_WORKING_COPY=y
CONFIG_BOOK="$LFS_BOOK"
CONFIG_SCRIPT_ROOT="jhalfs"
CONFIG_JHALFSDIR="$LFS/jhalfs"
CONFIG_LOGDIRBASE="logs"
CONFIG_LOGDIR="$LFS/jhalfs/logs"
CONFIG_TESTLOGDIRBASE="test-logs"
CONFIG_TESTLOGDIR="$LFS/jhalfs/test-logs"
CONFIG_FILELOGDIRBASE="installed-files"
CONFIG_FILELOGDIR="$LFS/jhalfs/installed-files"
CONFIG_ICALOGDIR="$LFS/jhalfs/logs/ICA"
CONFIG_MKFILE="$LFS/jhalfs/Makefile"
CONFIG_XSL="lfs.xsl"
CONFIG_PKG_LST="unpacked"
CONFIG_TRACKING_DIR="$LFS/var/lib/jhalfs/BLFS"
CONFIG_LUSER="lfs"
CONFIG_LGROUP="lfs"
CONFIG_LHOME="/home"
CONFIG_BUILDDIR="$LFS"
CONFIG_GETPKG=y
CONFIG_SRC_ARCHIVE="$CACHE"
CONFIG_RUNMAKE=y
CONFIG_CLEAN=y
CONFIG_CONFIG_TESTS=n
CONFIG_PKGMNGT=n
CONFIG_HAVE_FSTAB=y
CONFIG_FSTAB="$ROOT/rootfs/etc/fstab"
CONFIG_CONFIG_BUILD_KERNEL=y
CONFIG_CONFIG="$KERNEL_CONFIG"
CONFIG_BLFS_TOOL=y
CONFIG_DEP_LIBXML=y
CONFIG_DEP_LIBXSLT=y
CONFIG_DEP_DBXML=y
CONFIG_DEP_LYNX=y
CONFIG_DEP_SUDO=y
CONFIG_DEP_WGET=y
CONFIG_DEP_GPM=n
CONFIG_DEP_SVN=n
CONFIG_BLFS_WORKING_COPY=y
CONFIG_BLFS_WC_LOCATION="$BLFS_BOOK"
CONFIG_BLFS_ROOT="/blfs_root"
CONFIG_NO_PROGRESS_BAR=y
CONFIG_REPORT=y
CONFIG_DEL_LA_FILES=y
CONFIG_TIMEZONE="Etc/UTC"
CONFIG_LANG="en_US.UTF-8"
CONFIG_HOSTNAME="BlueHat"
CONFIG_PAGE_A4=y
EOF

echo "[BlueHat] Building LFS 13.1-systemd from the official Git book trees"
export MAKEFLAGS="-j$JOBS"
export SRC_ARCHIVE="$CACHE"
export PROGNAME=lfs
export INITSYS=systemd
printf 'yes\\nyes\\n' | "$JHALFS_VENV/bin/jhalfs"

test -x "$LFS/sbin/init"
test -x "$LFS/usr/bin/g++"

FIRMWARE_CACHE="$ROOT/.cache/lfs/firmware"
mkdir -p "$FIRMWARE_CACHE"
if [[ ! -d "$FIRMWARE_CACHE/.git" ]]; then
  rm -rf "$FIRMWARE_CACHE"
  git clone --depth 1 --filter=blob:none --sparse https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git "$FIRMWARE_CACHE"
fi
git -C "$FIRMWARE_CACHE" sparse-checkout set amdgpu WHENCE
sudo mkdir -p "$LFS/lib/firmware/amdgpu"
sudo cp -a "$FIRMWARE_CACHE/amdgpu/." "$LFS/lib/firmware/amdgpu/"
sudo install -m 0644 "$FIRMWARE_CACHE/WHENCE" "$LFS/lib/firmware/WHENCE"
if [[ ! -d "$LFS/blfs_root" ]]; then
  echo "[BlueHat] jhalfs did not install the BLFS build tools" >&2
  exit 1
fi
if [[ ! -x "$LFS/usr/sbin/grub-install" && ! -x "$LFS/usr/bin/grub-install" ]]; then
  echo "[BlueHat] GRUB installer missing from the LFS root" >&2
  exit 1
fi
KERNEL="$(find "$LFS/boot" -maxdepth 1 -type f -name 'vmlinuz*' -print -quit)"
if [[ -z "$KERNEL" ]]; then
  echo "[BlueHat] LFS kernel image missing from /boot" >&2
  find "$LFS/boot" -maxdepth 2 -type f -print >&2 || true
  exit 1
fi
sudo rm -rf "$LFS/sources" "$LFS/tools" "$LFS/jhalfs"
if [[ -L /tools ]]; then sudo rm -f /tools; fi
rm -rf "$KERNEL_SRC" "$WORK/kernel-build" "$JHALFS_SRC" "$JHALFS_VENV"
echo "[BlueHat] LFS base system completed."
