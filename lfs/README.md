# BlueHat Linux From Scratch build

BlueHat's target userspace is Linux From Scratch 13.1-systemd with the
matching BLFS 13.1-systemd book. The target root filesystem is built from the
official LFS book instructions using jhalfs. Package management is disabled:
the installed system contains no APK, APT, dpkg, or other package manager.

APT is used only on the temporary Ubuntu GitHub Actions host to install
compiler and image-building tools. The BLFS tool is a source-build script
generator used during image construction; it is not an installed package
manager.

## Build pipeline

1. Download and verify the official LFS 13.1-systemd source archives.
2. Build the LFS base and kernel with jhalfs.
3. Install BLFS 13.1-systemd build tooling and its prerequisites into the LFS
   root.
4. Generate a BLFS dependency plan for Xorg, Mesa, FLTK, Openbox, xterm, xinit,
   GTK 3, and the supporting graphics/font libraries.
5. Build the BLFS dependency chain from source inside the LFS chroot.
6. Build menu-cache, libfm, and PCManFM from the official LXDE release archives
   and verify their SHA-256 checksums.
7. Build Tint2 from its upstream 17.0.1 source archive.
8. Compile the original BlueHat FLTK installer against the target FLTK library
   and install the BlueHat desktop session and application entry.
9. Create a compressed installable rootfs payload, ext4 live root image,
   BusyBox initramfs, and GRUB ISO.
10. Boot the ISO under QEMU and require a system/login marker.

The installer payload is stored at /opt/bluehat/rootfs.tar.gz on the ISO. The
live root image exposes it through /opt/bluehat/rootfs.tar.gz, pointing to the
mounted ISO. The compressed payload excludes that live-only link.

## Run locally

Use a supported Ubuntu host with the packages listed in
.github/workflows/build-iso.yml:

    JOBS=2 ./build.sh

The build requires substantial disk space and several hours. LFS source
archives are cached under .cache/lfs/sources; BLFS and desktop source archives
are cached under .cache/blfs/sources. The LFS build tree is placed at /mnt/lfs;
the ISO is written to dist/bluehat-x86_64.iso.

## Verification

The full graphical pipeline has been added to the main build. Do not treat it
as complete until GitHub Actions passes the BLFS desktop build, FLTK installer
compile, ISO verification, and QEMU boot smoke test.
