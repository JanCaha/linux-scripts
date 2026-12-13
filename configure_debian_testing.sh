#!/bin/bash
set -euo pipefail

sudo tee /etc/apt/sources.list.d/debian-testing.sources >/dev/null <<EOF
Types: deb deb-src
URIs: http://deb.debian.org/debian
Suites: testing
Components: main contrib non-free non-free-firmware
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg

Types: deb
URIs: http://security.debian.org/debian-security
Suites: testing-security
Components: main contrib non-free non-free-firmware
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
EOF

sudo tee /etc/apt/preferences.d/debian-testing >/dev/null <<EOF
Package: *
Pin: release a=testing
Pin-Priority: 700

Package: *
Pin: release a=testing-security
Pin-Priority: 700

Package: *
Pin: release a=unstable
Pin-Priority: 1
EOF

sudo apt-get -y update
