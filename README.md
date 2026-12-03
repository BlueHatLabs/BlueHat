# BlueHat Linux

BlueHat is an independent, minimal x86_64 Linux distribution built from source. The first milestone is a small BIOS-bootable live ISO with a persistent-disk installer and a command-line-only base system.

## Goals

- Alpine musl userspace with APK package management
- Xorg desktop with Openbox, Tint2, PCManFM and XTerm
- Native C++ terminal utility, colored installer UI and BlueHat logo
- Minimal userspace, with no Debian/Ubuntu runtime dependency
- BIOS boot on x86_64 PCs and virtual machines
- Install to an ext4 partition and boot from disk
- Desktop Live environment with a terminal emulator

Ubuntu 24.04 is used only as a GitHub Actions build host. The generated BlueHat root filesystem starts from the official Alpine minirootfs and installs desktop and system packages from Alpine repositories using APK. The kernel is built separately from upstream Linux sources.

## Build

On Ubuntu 24.04, install the build dependencies:

```sh
sudo apt-get update
sudo apt-get install -y build-essential bc bison flex libelf-dev libssl-dev libncurses-dev python3-pil cpio xz-utils gzip wget ca-certificates rsync file e2fsprogs fdisk util-linux grub-common grub-pc-bin xorriso mtools dialog openssl
```

Then run:

```sh
chmod +x build.sh
sudo env JOBS=32 ./build.sh
```

The default build uses 32 parallel jobs (a job limit, not a 32-core guarantee). Kernel and BusyBox source trees and object files remain in `.build/`; GitHub Actions restores and saves them between successful builds so unchanged components are reused. The ISO is written to `dist/bluehat-x86_64.iso`.

## Build in GitHub Actions

Push to `main` or run **Build BlueHat ISO** manually from the Actions tab. The workflow uploads `bluehat-x86_64-iso` as a downloadable artifact and does not impose a 100 MiB size cap. A new build automatically cancels an older run in the same branch concurrency group.

## Boot and install

The current image targets legacy BIOS/CSM boot. It boots an Xorg session with Openbox, Tint2, PCManFM and XTerm. The existing installer remains a text-mode dialog wizard launched from an XTerm desktop shortcut; a fully native graphical installer remains future work.

1. Boot the ISO in a VM or from USB.
2. Run `bluehat-install` from the live root shell.
3. Follow the welcome screen, choose the target disk, create and confirm a root password.
4. Confirm the destructive disk operation only if you intend to erase that disk.
5. Remove the ISO and reboot from the installed disk.
6. Log in as `root` with the password created in the installer.

The installer hashes the root password with OpenSSL's SHA-512 crypt format and writes only the resulting hash to `/etc/shadow`. The live image does not ship with an empty root password in its shadow file.

**Warning:** the installer repartitions and formats the selected disk. Back up important data first. Use a disposable virtual disk when testing.

## Test in QEMU on Ubuntu

Install QEMU:

```sh
sudo apt-get update
sudo apt-get install -y qemu-system-x86 qemu-utils
```

Download the `bluehat-x86_64-iso` artifact from the latest successful GitHub Actions run, extract it, then create a disposable 8 GiB virtual disk:

```sh
qemu-img create -f qcow2 bluehat-test.qcow2 8G
```

Boot the live ISO with the virtual disk attached:

```sh
qemu-system-x86_64 \
  -m 1024 -smp 4 \
  -cdrom bluehat-x86_64.iso -boot d \
  -drive file=bluehat-test.qcow2,format=qcow2,if=ide
```

If KVM is available on the Ubuntu host, add `-enable-kvm` for faster emulation. Otherwise QEMU uses software emulation. In the BlueHat live shell, run `bluehat-install`, select the **virtual** disk, finish the wizard, power off, remove the ISO, and boot the installed virtual disk:

```sh
qemu-system-x86_64 -m 1024 -smp 4 \
  -drive file=bluehat-test.qcow2,format=qcow2,if=ide
```

Do not select a physical host disk in the installer. The virtual disk is disposable and will be erased during installation.

## Current limitations

This is an early bring-up release, not a feature-complete general-purpose distribution. The installer is BIOS/MBR-only; UEFI, Wi-Fi firmware, package management, non-root account creation, localization, and a hardened default security policy are not implemented yet. The native graphical installer, UEFI support and non-root account workflow remain future work. Hardware support depends on the kernel configuration. The ISO size check in CI is authoritative; if the build exceeds the target, reduce the kernel configuration or initramfs contents rather than silently publishing an oversized image.

## Project layout

- `build.sh`: source download, kernel and BusyBox build, root filesystem and ISO assembly
- `config/`: kernel configuration fragments
- `rootfs/`: source-controlled base-system configuration
- `scripts/live-init`: live initramfs entry point
- `scripts/bluehat-install`: menu-driven installer
- `.github/workflows/build-iso.yml`: reproducible CI build and artifact upload

## License

See [LICENSE](LICENSE).
