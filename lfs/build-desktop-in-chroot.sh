#!/usr/bin/env bash
set -Eeuo pipefail
JOBS="${JOBS:-2}"
export MAKEFLAGS="-j$JOBS"
export LANG=C
export LC_ALL=C

cd /blfs_root
make REV=systemd "$PWD/Config.in"

wanted=(mesa xorg-server xorg-libinput fltk xinit sudo llvm libepoxy libpng libjpeg-turbo freetype fontconfig)
{
  printf '%s\n' 'optDependency=1' 'MAIL_SERVER=sendmail' 'SUDO=n' 'LANGUAGE=en_US.UTF-8' 'WRAP_INSTALL=n' 'DEL_LA_FILES=y' 'STATS=n'
  for package in "${wanted[@]}"; do
    symbol="$(awk -v wanted="$package" 'function norm(s) { gsub(/[^[:alnum:]]/, "", s); return tolower(s) } $1 == "config" && $2 ~ /^CONFIG_/ { name=substr($2,8); if (norm(name) == norm(wanted)) { print name; exit } }' Config.in)"
    if [[ -z "$symbol" ]]; then
      echo "[BlueHat] BLFS package symbol not found: $package" >&2
      exit 1
    fi
    printf 'CONFIG_%s=y\n' "$symbol"
  done
} > configuration

printf '%s\n' yes | make REV=systemd "$PWD/book.xml"
test -s book.xml
test -d scripts
test "$(find scripts -maxdepth 1 -type f | wc -l)" -gt 0
mesa_script="$(find scripts -maxdepth 1 -type f -iname '*mesa*' -print -quit)"
if [[ -z "$mesa_script" ]]; then
  echo "[BlueHat] BLFS Mesa build script was not generated" >&2
  exit 1
fi
sed -i \
  -e 's/-D platforms=auto/-D platforms=x11/' \
  -e 's/-D platforms=x11,wayland/-D platforms=x11/' \
  -e 's/-D gallium-drivers=auto/-D gallium-drivers=radeonsi,softpipe/' \
  -e 's/-D vulkan-drivers=auto/-D vulkan-drivers=/' \
  -e 's/-D video-codecs=all/-D video-codecs=all_free/' \
  "$mesa_script"
grep -q 'gallium-drivers=radeonsi,softpipe' "$mesa_script"
llvm_script="$(find scripts -maxdepth 1 -type f -iname '*llvm*' -print -quit)"
if [[ -z "$llvm_script" ]]; then
  echo "[BlueHat] BLFS LLVM build script was not generated" >&2
  exit 1
fi
sed -i \
  -e 's/-D LLVM_ENABLE_PROJECTS=clang/-D LLVM_ENABLE_PROJECTS=/' \
  -e 's/-D LLVM_ENABLE_RUNTIMES=compiler-rt/-D LLVM_ENABLE_RUNTIMES=/' \
  "$llvm_script"

mkdir -p work-bluehat-desktop
cd work-bluehat-desktop
../gen-makefile.sh
make -j1

g++ -std=c++17 -Os -pipe -s /tmp/bluehat/bluehat-installer.cpp -o /usr/bin/bluehat-installer $(fltk-config --cxxflags --ldflags --use-images)
g++ -std=c++17 -Os -pipe -s /tmp/bluehat/bluehat-home.cpp -o /usr/bin/bluehat-home $(fltk-config --cxxflags --ldflags)
chmod 0755 /usr/bin/bluehat-installer /usr/bin/bluehat-home
fc-cache -f /usr/share/fonts/dejavu
ldconfig

for group in video input render; do
  getent group "$group" >/dev/null 2>&1 || groupadd "$group"
done
if ! id bluehat >/dev/null 2>&1; then
  useradd -m -s /bin/bash -G video,input,render bluehat
else
  usermod -a -G video,input,render bluehat
fi
passwd -l bluehat >/dev/null 2>&1 || true
mkdir -p /etc/sudoers.d /etc/systemd/system/getty@tty1.service.d
if ! grep -qE '^[[:space:]#@]*includedir[[:space:]]+/etc/sudoers.d' /etc/sudoers; then
  printf '\n@includedir /etc/sudoers.d\n' >> /etc/sudoers
fi
printf '%s\n' 'Defaults:bluehat env_keep += "DISPLAY XAUTHORITY"' 'bluehat ALL=(root) NOPASSWD: /usr/bin/bluehat-installer, /usr/bin/systemctl reboot, /usr/bin/systemctl poweroff' > /etc/sudoers.d/bluehat
chmod 0440 /etc/sudoers.d/bluehat
cat > /etc/systemd/system/getty@tty1.service.d/autologin.conf <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin bluehat --noclear %I $TERM
Type=idle
EOF
cat > /home/bluehat/.bash_profile <<'EOF'
if [ "$(tty 2>/dev/null)" = "/dev/tty1" ]; then
  exec startx /usr/bin/bluehat-session -- :0 vt1 -nolisten tcp
fi
EOF
cat > /home/bluehat/.bashrc <<'EOF'
export LANG=en_US.UTF-8
EOF
chown -R bluehat:bluehat /home/bluehat
chmod 0644 /home/bluehat/.bash_profile /home/bluehat/.bashrc
mkdir -p /etc/systemd/network
cat > /etc/systemd/network/20-wired.network <<'EOF'
[Match]
Name=en* eth*

[Network]
DHCP=yes
IPv6AcceptRA=yes
EOF
systemctl --root=/ enable systemd-networkd.service systemd-resolved.service
ln -sfn ../run/systemd/resolve/stub-resolv.conf /etc/resolv.conf

for binary in Xorg startx bluehat-home bluehat-installer sudo; do
  command -v "$binary" >/dev/null 2>&1 || {
    echo "[BlueHat] Required graphical component is missing: $binary" >&2
    exit 1
  }
done

rm -rf /usr/include /usr/share/doc /usr/share/man /usr/share/info /usr/share/gtk-doc /usr/share/aclocal
rm -rf /usr/lib/pkgconfig /usr/share/pkgconfig /usr/lib/cmake /usr/share/cmake
find /usr/lib /usr/lib64 -type f \( -name '*.a' -o -name '*.la' \) -delete 2>/dev/null || true
find /usr/lib/gcc /usr/libexec/gcc -type f \( -name 'cc1' -o -name 'cc1plus' -o -name 'collect2' -o -name 'lto1' -o -name 'lto-wrapper' \) -delete 2>/dev/null || true
for binary in gcc g++ cc c++ cpp make cmake ninja meson bison yacc flex lex perl python python3 git svn wget curl; do
  rm -f "/usr/bin/$binary" "/usr/sbin/$binary"
done
rm -rf /usr/lib/python* /usr/lib/perl5 /usr/share/perl5 /usr/share/bash-completion
rm -f /usr/bin/clang* /usr/bin/llvm-* /usr/bin/llc /usr/bin/lli /usr/bin/opt /usr/bin/amdgpu-arch
rm -rf /usr/include/llvm /usr/include/llvm-c /usr/include/clang /usr/include/clang-c
rm -rf /usr/lib/cmake/llvm /usr/lib/cmake/clang /usr/lib/llvm /usr/share/clang /usr/share/scan-build
rm -f /usr/lib/libclang*.so* /usr/lib/libLTO*.so* /usr/lib/libRemarks*.so*
find /usr/share/locale -mindepth 1 -maxdepth 1 -type d ! -name en_US ! -name C -exec rm -rf {} + 2>/dev/null || true
rm -rf /var/cache/* /root/.cache /tmp/* /sources/bluehat-src
ldconfig

echo "[BlueHat] Minimal Xorg + Mesa + FLTK graphical desktop completed."
