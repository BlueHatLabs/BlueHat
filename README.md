# BlueHat Linux

BlueHat is migrating from Alpine Linux to a source-built Linux From Scratch
13.1-systemd base for x86_64.

## Target system

- Linux From Scratch 13.1-systemd base
- BLFS 13.1-systemd graphical stack
- Xorg, Mesa, Openbox, Tint2, PCManFM and xterm
- FLTK-based BlueHat graphical installer
- systemd init and ext4 root filesystem
- GRUB bootable live ISO
- BlueHat C++ console branding
- No package manager in the installed OS

APT is used only by the temporary Ubuntu GitHub Actions runner to install build
dependencies. It is not copied into the BlueHat root filesystem. The BLFS tool
is used only during the source build and is not a package manager.

## Build

On a supported Ubuntu host with the dependencies from
.github/workflows/build-iso.yml:

    JOBS=2 ./build.sh

The pipeline builds LFS, enables the BLFS 13.1 source-build tool, resolves and
builds the graphical dependency chain, builds PCManFM and Tint2 from their
upstream release sources, compiles the FLTK installer, then creates the live
root filesystem and ISO. LFS and BLFS source archives are cached under
.cache/lfs/sources and .cache/blfs/sources.

The output is dist/bluehat-x86_64.iso. The ISO contains both the live root
filesystem image and a compressed installation payload used by the installer.

## Verification status

The desktop build stage is now wired into the main build pipeline. Its first
full GitHub Actions run must pass the desktop build, ISO verification, and
QEMU boot checks before this migration can be called complete.
