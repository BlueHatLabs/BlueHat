#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CACHE_DIR="\${LFS_SOURCE_CACHE:-$ROOT/.cache/lfs/sources}"
BASE_URL="https://www.linuxfromscratch.org/lfs/downloads/stable-systemd"
LIST="$CACHE_DIR/wget-list"
SUMS="$CACHE_DIR/md5sums"
mkdir -p "$CACHE_DIR"
fetch() {
  local url="$1" output="$2" name="$2"
  name="\${name##*/}"
  [[ -s "$output" ]] && return 0
  local tmp="$output.part"
  local -a candidates=("$url")
  case "$name" in
    ncurses-*.tar.gz)
      candidates+=("https://ftp.gnu.org/gnu/ncurses/$name" "https://mirrors.kernel.org/gnu/ncurses/$name" "https://invisible-mirror.net/archives/ncurses/$name")
      ;;
  esac
  local candidate
  for candidate in "\${candidates[@]}"; do
    rm -f "$tmp"
    echo "[LFS] Trying source mirror: $candidate"
    if wget --https-only --timeout=20 --tries=2 --retry-connrefused --waitretry=2 -O "$tmp" "$candidate"; then
      mv "$tmp" "$output"
      return 0
    fi
  done
  rm -f "$tmp"
  echo "[LFS] All mirrors failed for $name" >&2
  return 1
}
echo "[LFS] Fetching official LFS 13.1-systemd source manifest"
fetch "$BASE_URL/wget-list" "$LIST"
fetch "$BASE_URL/md5sums" "$SUMS"
echo "[LFS] Downloading source archives into $CACHE_DIR"
while IFS= read -r url || [[ -n "$url" ]]; do
  [[ -n "$url" ]] || continue
  case "$url" in \#*) continue ;; esac
  name="\${url##*/}"
  [[ -n "$name" ]] || continue
  if ! grep -Fq "  $name" "$SUMS"; then
    echo "[BlueHat] Skipping $name (not part of the systemd checksum manifest)"
    continue
  fi
  fetch "$url" "$CACHE_DIR/$name"
done < "$LIST"
echo "[LFS] Verifying official checksums"
(cd "$CACHE_DIR" && md5sum --check --strict md5sums)
echo "[LFS] Source archives verified."
