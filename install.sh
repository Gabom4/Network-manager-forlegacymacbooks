#!/bin/bash
# Install the patched packages from ./build/ and hold them against updates.
# Run with: sudo ./install.sh
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
PKGS=(network-manager libnm0 gir1.2-nm-1.0 network-manager-config-connectivity-ubuntu)

DEBS=()
for p in "${PKGS[@]}"; do
    f="$(ls -1 "$HERE"/build/${p}_*+eduroam*.deb 2>/dev/null | sort -V | tail -1)"
    [ -n "$f" ] || { echo "Missing built package for $p (run ./build.sh first)"; exit 1; }
    DEBS+=("$f")
done

dpkg -i "${DEBS[@]}"
apt-mark hold "${PKGS[@]}"
systemctl restart NetworkManager
echo "Installed and held: ${PKGS[*]}"
