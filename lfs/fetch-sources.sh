#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CACHE_DIR="${LFS_SOURCE_CACHE:-$ROOT/.cache/lfs/sources}"
BASE_URL="https://www.linuxfromscratch.org/lfs/downloads/stable-systemd"
LIST="$CACHE_DIR/wget-list"
SUMS="$CACHE_DIR/md5sums"

mkdir -p "$CACHE_DIR"

fetch() {
  local url="$1" output="$2"
  if [[ -s "$output" ]]; then
    return 0
  fi
  local tmp="$output.part"
  rm -f "$tmp"
  wget --https-only --timeout=45 --tries=5 --retry-connrefused \
    --waitretry=2 -O "$tmp" "$url"
  mv "$tmp" "$output"
}

echo "[LFS] Fetching official LFS 13.1-systemd source manifest"
fetch "$BASE_URL/wget-list" "$LIST"
fetch "$BASE_URL/md5sums" "$SUMS"

echo "[LFS] Downloading source archives into $CACHE_DIR"
while IFS= read -r url || [[ -n "$url" ]]; do
  [[ -n "$url" ]] || continue
  case "$url" in \#*) continue ;; esac
  name="${url##*/}"
  [[ -n "$name" ]] || continue
  if ! grep -Fq "  $name" "$CACHE_DIR/md5sums"; then
    echo "[BlueHat] Skipping $name (not part of the systemd checksum manifest)"
    continue
  fi
  fetch "$url" "$CACHE_DIR/$name"
done < "$LIST"

echo "[LFS] Verifying official checksums"
(
  cd "$CACHE_DIR"
  md5sum --check --strict md5sums
)

echo "[LFS] Source archives verified."
