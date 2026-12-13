#!/bin/bash
set -euo pipefail

# Latest NVIDIA Drivers via NVIDIA's official Debian or Ubuntu CUDA APT repositories.
#
# Optional environment overrides:
#   NVIDIA_DRIVER_PACKAGE=nvidia-open   # default: open kernel modules (Turing / RTX 20xx and newer)
#                                       # use "cuda-drivers" for proprietary modules (GTX 9xx/10xx)
#   NVIDIA_DRIVER_PIN=""                # default: latest branch; e.g. "580" installs nvidia-driver-pinning-580
#                                       # (580 is required for Maxwell/Pascal GPUs dropped in 590+)
#   PURGE_EXISTING_NVIDIA=0             # set to 1 when migrating from Debian's packaged nvidia-driver (550)
#                                       # to avoid apt package conflicts with NVIDIA's CUDA repo
#
# Note: If Secure Boot is enabled, unsigned DKMS modules will not load until you enroll a MOK key
# or disable Secure Boot.

NVIDIA_DRIVER_PACKAGE="${NVIDIA_DRIVER_PACKAGE:-nvidia-open}"
NVIDIA_DRIVER_PIN="${NVIDIA_DRIVER_PIN:-}"
PURGE_EXISTING_NVIDIA="${PURGE_EXISTING_NVIDIA:-0}"

CUDA_KEYRING_DEB="cuda-keyring_1.1-1_all.deb"

source /etc/os-release

case "${ID:-}" in
    debian)
        case "${VERSION_ID:-}" in
            12)
                CUDA_REPO="debian12"
                ;;
            13 | "")
                CUDA_REPO="debian13"
                ;;
            *)
                echo "Unsupported Debian release: ${VERSION_ID:-unknown}" >&2
                exit 1
                ;;
        esac

        # Prefer Debian testing while retaining the stable Trixie repository.
        NVIDIA_SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
        "$NVIDIA_SCRIPT_DIR/../configure_debian_testing.sh"
        FIRMWARE_PACKAGE="firmware-misc-nonfree"
        ;;
    ubuntu)
        case "${VERSION_ID:-}" in
            22.04)
                CUDA_REPO="ubuntu2204"
                ;;
            24.04)
                CUDA_REPO="ubuntu2404"
                ;;
            26.04)
                CUDA_REPO="ubuntu2604"
                ;;
            *)
                echo "Unsupported Ubuntu release: ${VERSION_ID:-unknown}" >&2
                exit 1
                ;;
        esac
        FIRMWARE_PACKAGE="linux-firmware"
        ;;
    *)
        echo "Unsupported Linux distribution: ${ID:-unknown}" >&2
        exit 1
        ;;
esac

CUDA_REPO_URL="https://developer.download.nvidia.com/compute/cuda/repos/${CUDA_REPO}/x86_64"

# Install kernel headers, DKMS, build tools, and non-free firmware
sudo apt-get install -y \
    linux-headers-"$(uname -r)" \
    dkms \
    build-essential \
    "$FIRMWARE_PACKAGE" \
    wget

# Optionally remove existing Debian nvidia-* packages before switching to NVIDIA's CUDA repo
if [[ "$PURGE_EXISTING_NVIDIA" == "1" ]]; then
    sudo apt-get purge -y '*nvidia*'
    sudo apt-get autoremove -y
fi

# Add NVIDIA's official CUDA APT repository for the detected distribution
wget -qO "/tmp/${CUDA_KEYRING_DEB}" "${CUDA_REPO_URL}/${CUDA_KEYRING_DEB}"
sudo dpkg -i "/tmp/${CUDA_KEYRING_DEB}"
rm -f "/tmp/${CUDA_KEYRING_DEB}"

# Give NVIDIA's CUDA repo higher priority than configure_debian_testing.sh's Pin-Priority 700
# while staying below nvidia-driver-pinning-* (Pin-Priority 1000).
sudo tee /etc/apt/preferences.d/nvidia-cuda >/dev/null <<EOF
Package: *
Pin: origin developer.download.nvidia.com
Pin-Priority: 800
EOF

sudo apt-get update

# Optionally pin to a specific NVIDIA driver branch (e.g. NVIDIA_DRIVER_PIN=580)
if [[ -n "$NVIDIA_DRIVER_PIN" ]]; then
    sudo apt-get install -y "nvidia-driver-pinning-${NVIDIA_DRIVER_PIN}"
    sudo apt-get update
fi

# Install the NVIDIA driver (nvidia-open by default, or cuda-drivers for proprietary)
sudo apt-get install -y "$NVIDIA_DRIVER_PACKAGE"

# Enable DRM modesetting for NVIDIA
echo "options nvidia-drm modeset=1" | sudo tee /etc/modprobe.d/nvidia-drm.conf >/dev/null

# Add NVIDIA modules to initramfs (idempotent)
for module in nvidia nvidia_modeset nvidia_drm nvidia_uvm; do
    if ! grep -qxF "$module" /etc/initramfs-tools/modules; then
        echo "$module" | sudo tee -a /etc/initramfs-tools/modules >/dev/null
    fi
done

# Update initramfs
sudo update-initramfs -u

# Verify DKMS module build before rebooting
echo "NVIDIA DKMS status:"
dkms status
echo "Reboot to load the new NVIDIA driver, then verify with: nvidia-smi"
