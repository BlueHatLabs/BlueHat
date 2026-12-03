# BlueHat Linux From Scratch build

BlueHat's target userspace is Linux From Scratch 13.1-systemd. The target root
filesystem is built from the official LFS book instructions using jhalfs.
Package management is intentionally disabled: the installed system contains
no APK, APT, dpkg, or other package manager. Ubuntu APT is used only on the
temporary GitHub Actions build host to install compiler and image-building
tools.

## Build pipeline

1. Download the official LFS 13.1-systemd source list and checksum manifest.
2. Cache and verify the source archives.
3. Generate an x86_64 kernel configuration with ISO9660, loop, and ext4 support.
4. Run jhalfs against the stable 13.1-systemd LFS book with package management
   disabled and build the kernel.
5. Add BlueHat branding and the native C++ console banner to the LFS root.
6. Create an ext4 root image, a BusyBox initramfs, and a bootable GRUB ISO.
7. Boot the ISO under QEMU and require a login/system boot marker.

## Run locally

Use a supported Ubuntu host with the packages listed in
.github/workflows/build-iso.yml:

    JOBS=2 ./build.sh

The build requires substantial disk space and several hours. Source archives
are cached under .cache/lfs/sources; the LFS build tree is placed at /mnt/lfs;
the ISO is written to dist/bluehat-x86_64.iso.

## Desktop migration status

The current graphical desktop and FLTK installer sources remain in src/ and
rootfs/ as migration inputs. They are not yet integrated into the LFS image:
Xorg, Mesa, the input/video drivers, FLTK, Openbox, Tint2, PCManFM, and their
BLFS dependency chain still need to be built from source and boot-tested.
The present ISO pipeline therefore validates the LFS base/live boot, not the
finished graphical BlueHat desktop. Do not describe this stage as a completed
desktop migration.
