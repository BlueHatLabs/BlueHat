#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export ROOT
export JOBS="${JOBS:-$(nproc)}"
export LFS_SOURCE_CACHE="${LFS_SOURCE_CACHE:-$ROOT/.cache/lfs/sources}"
"$ROOT/lfs/build-lfs.sh"
"$ROOT/lfs/build-desktop.sh"
"$ROOT/lfs/make-iso.sh"
