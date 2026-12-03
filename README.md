# BlueHat Linux

BlueHat is an independent, minimal x86_64 Linux distribution built from source. The first milestone is a small BIOS-bootable live ISO with a persistent-disk installer and a command-line-only base system.

## Goals

- No desktop environment or graphical stack
- Linux kernel + statically linked BusyBox userland
- Minimal userspace, with no Debian/Ubuntu runtime dependency
- BIOS boot on x86_64 PCs and virtual machines
- Install to an ext4 partition and boot from disk
- Keep the ISO below 100 MiB

Ubuntu 24.04 is used only as a GitHub Actions build host. The generated BlueHat root filesystem is assembled independently from the Linux kernel and BusyBox sources.

## Build

On Ubuntu 24.04, install the build dependencies:

```sh
sudo apt-get update
sudo apt-get install -y build-essential bc bison flex libelf-dev libssl-dev libncurses-dev cpio xz-utils gzip wget ca-certificates rsync file e2fsprogs fdisk util-linux grub-common grub-pc-bin xorriso mtools
```

Then run:

```sh
chmod +x build.sh
sudo ./build.sh
```

The ISO is written to `dist/bluehat-x86_64.iso`. Kernel and BusyBox source archives are cached in `.build/src`. Set `JOBS=4`, `KERNEL_VERSION`, or `WORK_DIR` to customize the build.

## Build in GitHub Actions

Push to `main` or run **Build BlueHat ISO** manually from the Actions tab. The workflow uploads `bluehat-x86_64-iso` as a downloadable artifact and fails if the ISO is 100 MiB or larger.

## Boot and install

The current image targets legacy BIOS/CSM boot. It includes a live shell and the `bluehat-install` command.

1. Boot the ISO in a VM or from USB.
2. Run `bluehat-install` as root.
3. Select a disk and type `ERASE` only if you intend to wipe it.
4. Remove the ISO and reboot from the installed disk.

**Warning:** the installer repartitions and formats the selected disk. Back up important data first. The initial system is a root-only technical preview with no configured password or non-root user. Do not expose it to untrusted networks.

## Current limitations

This is an early bring-up release, not a feature-complete general-purpose distribution. The installer is BIOS/MBR-only; UEFI, Wi-Fi firmware, package management, non-root account creation, localization, and a hardened default security policy are not implemented yet. Hardware support depends on the kernel configuration. The ISO size check in CI is authoritative; if the build exceeds the target, reduce the kernel configuration or initramfs contents rather than silently publishing an oversized image.

## Project layout

- `build.sh`: source download, kernel and BusyBox build, root filesystem and ISO assembly
- `config/`: kernel configuration fragments
- `rootfs/`: source-controlled base-system configuration
- `scripts/live-init`: live initramfs entry point
- `scripts/bluehat-install`: destructive disk installer
- `.github/workflows/build-iso.yml`: reproducible CI build and artifact upload

## License

See [LICENSE](LICENSE).
