#!/bin/bash
# Enable Ubuntu source packages and install the build dependencies.
# Run once with: sudo ./prepare-build-deps.sh
set -euo pipefail

SERIES="${SERIES:-noble}"
SRC_LIST=/etc/apt/sources.list.d/ubuntu-${SERIES}-src.list

if [ ! -f "$SRC_LIST" ]; then
    cat > "$SRC_LIST" <<EOF
deb-src http://archive.ubuntu.com/ubuntu ${SERIES} main restricted universe multiverse
deb-src http://archive.ubuntu.com/ubuntu ${SERIES}-updates main restricted universe multiverse
deb-src http://security.ubuntu.com/ubuntu/ ${SERIES}-security main restricted universe multiverse
EOF
fi

apt-get update
apt-get build-dep -y network-manager
apt-get install -y devscripts quilt
echo "Build dependencies ready."
