# BlueHat Linux

BlueHat is a lightweight Linux distribution built from Linux From Scratch
13.1-systemd. It boots directly into a small graphical control screen and
includes a graphical disk installer.

## Desktop

The graphical session is a compact FLTK application running on Xorg. It
provides installation, system information, restart, and shutdown controls.
There is no terminal-based desktop session, heavyweight desktop environment,
or package manager in the installed image.

## Image size

The ISO uses one XZ-compressed SquashFS root filesystem. The live initramfs
mounts it read-only and creates a temporary writable overlay. The installer
copies that mounted root into an ext4 installation target, so the ISO does
not carry a second copy of the root filesystem.

The GitHub Actions build enforces a strict 400 MiB ISO ceiling and reports the
measured size. A build that exceeds the limit is rejected rather than
published.

## Build

Run on Ubuntu 24.04 with the dependencies in .github/workflows/build-iso.yml:

    JOBS=2 ./build.sh

The workflow caches downloaded LFS/BLFS source archives, verifies official
LFS checksums, builds the target from source, creates the ISO, and runs a QEMU
boot smoke test.

The resulting artifact is named bluehat-lfs-x86_64-iso.
