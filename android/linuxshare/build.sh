#!/bin/bash
# Builds the static ARM64 lklfuse. Run as root in a debian:trixie arm64 container with this folder as the working directory.
set -euo pipefail
COMMIT=81e4bf92d7b9af95ddf37b11908824e6dc3f4913
HERE=$PWD
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends git ca-certificates build-essential flex bison bc python3 perl libfuse3-dev fuse3 pkg-config btrfs-progs xz-utils file kmod cpio >/dev/null
mkdir -p /root/linux && cd /root/linux
[ -d .git ] || { git init -q; git remote add origin https://github.com/lkl/linux.git; }
git fetch -q --depth 1 origin $COMMIT
git checkout -q -f FETCH_HEAD
git apply "$HERE/lklfuse.patch"
make -s -j"$(nproc)" -C tools/lkl LDFLAGS="-static" "$PWD/tools/lkl/lklfuse"
strip -o "$HERE/lklfuse" tools/lkl/lklfuse
file "$HERE/lklfuse"
