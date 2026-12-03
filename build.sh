#!/bin/bash
# Download the Ubuntu network-manager source, add the no-SHA256-AKM patch,
# bump the version and build the .deb packages into ./build/.
# Run as a normal user (no sudo): ./build.sh [ubuntu-version]
set -euo pipefail

VERSION="${1:-1.46.0-1ubuntu2.9}"
HERE="$(cd "$(dirname "$0")" && pwd)"
PATCH="$HERE/patches/no-sha256-akms.patch"
BUILD="$HERE/build"

mkdir -p "$BUILD"
cd "$BUILD"

apt-get source "network-manager=$VERSION"
SRC="$(find . -maxdepth 1 -type d -name 'network-manager-*' | sort | tail -1)"
cd "$SRC"

export QUILT_PATCHES=debian/patches
if ! grep -qx 'no-sha256-akms.patch' debian/patches/series; then
    cp "$PATCH" debian/patches/
    echo 'no-sha256-akms.patch' >> debian/patches/series
    quilt push   # fails loudly if the patch no longer applies
fi

if ! head -1 debian/changelog | grep -q '+eduroam'; then
    DEBFULLNAME="Local Build" DEBEMAIL="local-build@localhost" \
        dch --local +eduroam "Never request WPA-*-SHA256 AKMs (Broadcom wl can't do them)"
fi

DEB_BUILD_OPTIONS="${DEB_BUILD_OPTIONS:-nocheck parallel=$(nproc)}" \
    dpkg-buildpackage -us -uc -b 2>&1 | tee "$BUILD/build.log"

echo
echo "Built packages:"
ls -1 "$BUILD"/*.deb
