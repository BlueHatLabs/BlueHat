# BlueHat Linux

Independent x86_64 Linux distribution using an upstream Linux kernel and Alpine/musl userspace with APK.

## Included
- Linux 6.12, x86_64
- Alpine userspace (musl) and APK repositories
- Xorg, Openbox, Tint2, PCManFM and XTerm
- Native C++/FLTK graphical installer with BlueHat logo
- BIOS/MBR installation to ext4
- Live desktop automatically opens the installer; close it to use the desktop

## Build
On Ubuntu 24.04 install the dependencies listed in `.github/workflows/build-iso.yml`, then:
```sh
sudo env JOBS=32 ./build.sh
```
Output: `dist/bluehat-x86_64.iso`. GitHub Actions uploads the ISO artifact. No 100 MiB size cap is applied.

## Install
1. Boot the ISO in a VM or BIOS/CSM computer.
2. The graphical installer opens automatically.
3. Select a destination disk, enter and confirm a root password, then explicitly confirm erasing the selected disk.
4. Wait for partitioning, formatting, system extraction and GRUB installation.
5. Remove the ISO and reboot.

**Warning:** installation erases the selected disk. Test with a disposable virtual disk. This installer targets legacy BIOS/MBR; UEFI is not supported yet.

## Desktop
Right-click for the Openbox menu: Terminal, File Manager, Installer, Reboot and Power Off. APK repositories are configured in `/etc/apk/repositories`; install packages with `apk add package-name` as root.

## Limitations
Early bring-up release. BIOS/MBR and ext4 only. Wi-Fi firmware, UEFI, non-root users, localization and broad hardware testing remain outstanding.
