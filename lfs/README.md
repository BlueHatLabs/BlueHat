# BlueHat LFS migration

BlueHat is being migrated to a package-manager-free Linux From Scratch system.
The target root filesystem must not contain APK, APT, dpkg, or another binary
package manager. Ubuntu packages are permitted only on the GitHub Actions host
to provide build tools.

## Base system

The migration targets the current stable systemd LFS book (13.1-systemd).
The base system is built from the book's source archives and checksum manifest.
No Alpine minirootfs or Alpine repository is part of the target.

## Desktop and installer preservation

The existing BlueHat desktop and native installer are part of the migration
acceptance criteria, not optional replacements:

- Xorg
- Openbox
- Tint2
- PCManFM
- XTerm
- FLTK and the existing `src/bluehat-installer.cpp`
- BlueHat session scripts, artwork, and installer flow

These desktop components are BLFS-level source builds and must be added after
the base LFS system. The installer must be rebuilt against the libraries in the
new root filesystem.

## Source cache

Run `./lfs/fetch-sources.sh` to fetch the official LFS source list and checksum
manifest and populate `.cache/lfs/sources`. The script verifies every source
archive against the official MD5 manifest and keeps the cache between CI runs.

## Build status

This directory is the source/bootstrap foundation for the migration. It does
not yet produce a bootable BlueHat ISO. The existing Alpine build has not been
replaced until the complete LFS + BLFS desktop build, installer integration,
image generation, and boot tests are implemented. Do not publish a build from
the legacy Alpine workflow as an LFS image.
