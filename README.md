# BlueHat Linux

BlueHat is migrating from Alpine Linux to a source-built Linux From Scratch
13.1-systemd base for x86_64.

## Target system

- Linux From Scratch 13.1-systemd base
- Source-built GNU toolchain and userspace
- systemd init
- ext4 root filesystem
- GRUB bootable live ISO
- BlueHat C++ console branding
- No package manager in the installed OS

APT is used only by the temporary Ubuntu GitHub Actions runner to install build
dependencies. It is not copied into the BlueHat root filesystem.

## Build

On a supported Ubuntu host with the dependencies from
.github/workflows/build-iso.yml:

    JOBS=2 ./build.sh

The build uses the official LFS 13.1-systemd source archive list and checksum
manifest. Source downloads are cached in .cache/lfs/sources. The output is
dist/bluehat-x86_64.iso.

## Current migration scope

The LFS base and live-ISO pipeline are being brought up first. The original
Xorg/Openbox/Tint2/PCManFM desktop and FLTK graphical installer are retained as
source inputs, but their BLFS source dependency chain has not yet been
integrated into the new root filesystem. The current LFS image is not yet the
finished graphical BlueHat release.

See lfs/README.md for the exact build stages and current limitations.
