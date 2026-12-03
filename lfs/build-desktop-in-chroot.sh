#!/usr/bin/env bash
set -Eeuo pipefail
JOBS="${JOBS:-2}"
export MAKEFLAGS="-j$JOBS"
export LANG=C
export LC_ALL=C

cd /blfs_root
make REV=systemd "$PWD/Config.in"

wanted=(twm mesa xorg-server fltk openbox xterm xinit dosfstools gtk3 libexif vala imlib2 cairo pango startup-notification cmake llvm libpng libjpeg-turbo freetype fontconfig)
{
  printf '%s\n' 'optDependency=2' 'MAIL_SERVER=sendmail' 'SUDO=n' 'LANGUAGE=en_US.UTF-8' 'WRAP_INSTALL=n' 'DEL_LA_FILES=y' 'STATS=n'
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
  -e 's/-D platforms=x11,wayland/-D platforms=x11/' \
  -e 's/-D gallium-drivers=auto/-D gallium-drivers=radeonsi,llvmpipe/' \
  -e 's/-D vulkan-drivers=auto/-D vulkan-drivers=/' \
  -e 's/-D video-codecs=all/-D video-codecs=all_free/' \
  "$mesa_script"
grep -q 'gallium-drivers=radeonsi,llvmpipe' "$mesa_script"

mkdir -p work-bluehat-desktop
cd work-bluehat-desktop
../gen-makefile.sh
make -j1

cd /sources
mkdir -p bluehat-src
cd bluehat-src

fetch_lxde() {
  local name="$1" version="$2" sum="$3"
  local archive="/sources/$name-$version.tar.xz"
  if [[ ! -s "$archive" ]]; then
    wget --https-only --timeout=45 --tries=5 -O "$archive.part" "https://raw.githubusercontent.com/lxde/releases/master/releases/$name-$version.tar.xz"
    mv "$archive.part" "$archive"
  fi
  printf '%s  %s\n' "$sum" "$archive" | sha256sum -c -
  tar -xf "$archive" -C /sources/bluehat-src
}

fetch_lxde menu-cache 1.1.1 8232399b45b0b99bd480ec6df8fb9a5b8e034cc31c90b375916b372631f4531a
cd menu-cache-1.1.1
if [[ -x ./autogen.sh && ! -x ./configure ]]; then NOCONFIGURE=1 ./autogen.sh; fi
./configure --prefix=/usr --sysconfdir=/etc --disable-static
make
make install
cd ..

fetch_lxde libfm 1.4.1 5caa820443d558974648583e37b4d956ae67a6e3df23493f99c2d0e26a11c665
cd libfm-1.4.1
if [[ -x ./autogen.sh && ! -x ./configure ]]; then NOCONFIGURE=1 ./autogen.sh; fi
./configure --prefix=/usr --sysconfdir=/etc --disable-static --with-gtk=3
make
make install
cd ..

fetch_lxde pcmanfm 1.4.0 55066ccd32039ab2d3f5a9054c34b292451663b0de8d9ef766430ac483624ade
cd pcmanfm-1.4.0
if [[ -x ./autogen.sh && ! -x ./configure ]]; then NOCONFIGURE=1 ./autogen.sh; fi
./configure --prefix=/usr --sysconfdir=/etc --disable-static --with-gtk=3
make
make install
cd ..

wget --https-only --timeout=45 --tries=5 -O /sources/tint2-17.0.2.tar.gz "https://gitlab.com/o9000/tint2/-/archive/17.0.2/tint2-17.0.2.tar.gz"
tar -xzf /sources/tint2-17.0.2.tar.gz -C /sources/bluehat-src
cmake -S /sources/bluehat-src/tint2-17.0.2 -B /sources/bluehat-src/tint2-17.0.2/build -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build /sources/bluehat-src/tint2-17.0.2/build --parallel "$JOBS"
cmake --install /sources/bluehat-src/tint2-17.0.2/build

g++ -std=c++17 -O2 -pipe -s /tmp/bluehat/bluehat-installer.cpp -o /usr/bin/bluehat-installer $(fltk-config --cxxflags --ldflags --use-images)
chmod 0755 /usr/bin/bluehat-installer
ldconfig
find /sources -mindepth 1 -type d -prune -exec rm -rf {} +

for binary in Xorg startx openbox tint2 pcmanfm xterm bluehat-installer; do
  command -v "$binary" >/dev/null 2>&1 || {
    echo "[BlueHat] Required desktop binary is missing: $binary" >&2
    exit 1
  }
done
fltk-config --version
Xorg -version >/tmp/bluehat-xorg-version 2>&1 || true
echo "[BlueHat] Xorg, Mesa, Openbox, Tint2, PCManFM, FLTK and installer build completed."
