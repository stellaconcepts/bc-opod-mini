#!/bin/bash
#===============================================================================
# 11_setup_rockblock.sh
# Creates udev rules for RockBLOCK 9704 Iridium satellite modem
#
# The RockBLOCK 9704 uses an FTDI FT231X USB-to-serial chip. When connected,
# it appears as /dev/ttyUSBn where n varies based on detection order.
# This script creates a consistent /dev/rockblock symlink.
#
# FTDI FT231X identifiers:
#   Vendor ID:  0403 (FTDI)
#   Product ID: 6015 (FT231X)
#
# After running this script:
#   /dev/rockblock -> /dev/ttyUSBx (consistent symlink to RockBLOCK)
#===============================================================================

set -euo pipefail

LOG_FILE="${LOG_FILE:-/var/log/opodmini-setup.log}"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

# Check for root
if [[ $EUID -ne 0 ]]; then
    echo "This script must be run as root (use sudo)"
    exit 1
fi

log "Setting up RockBLOCK 9704 udev rules..."

#-------------------------------------------------------------------------------
# Create udev rule for RockBLOCK 9704 (FTDI FT231X)
#-------------------------------------------------------------------------------
log "Creating udev rule for RockBLOCK 9704..."

cat > /etc/udev/rules.d/99-rockblock.rules << 'EOF'
# RockBLOCK 9704 Iridium Satellite Modem
# FTDI FT231X USB-to-serial converter
# Creates /dev/rockblock symlink for consistent device naming

SUBSYSTEM=="tty", ATTRS{idVendor}=="0403", ATTRS{idProduct}=="6015", SYMLINK+="rockblock", MODE="0666"
EOF

#-------------------------------------------------------------------------------
# Reload udev rules
#-------------------------------------------------------------------------------
log "Reloading udev rules..."

udevadm control --reload-rules
udevadm trigger

#-------------------------------------------------------------------------------
# Check if RockBLOCK is currently connected
#-------------------------------------------------------------------------------
sleep 1

if [[ -L /dev/rockblock ]]; then
    TARGET=$(readlink -f /dev/rockblock)
    log "RockBLOCK detected: /dev/rockblock -> $TARGET"
elif lsusb | grep -q "0403:6015"; then
    log "RockBLOCK USB device detected but symlink not created yet"
    log "Try unplugging and re-plugging the device"
else
    log "RockBLOCK not currently connected (symlink will be created when plugged in)"
fi

#-------------------------------------------------------------------------------
# Summary
#-------------------------------------------------------------------------------
log "RockBLOCK 9704 udev setup complete"
echo ""
echo "=============================================="
echo "  RockBLOCK 9704 udev Rules Installed"
echo "=============================================="
echo ""
echo "Device naming:"
echo "  /dev/rockblock - Consistent symlink to RockBLOCK 9704"
echo ""
echo "The symlink will be created automatically when:"
echo "  - The RockBLOCK 9704 is plugged in via USB-C"
echo "  - The device is detected as FTDI FT231X (0403:6015)"
echo ""
if [[ -L /dev/rockblock ]]; then
    echo "Current status: CONNECTED"
    echo "  /dev/rockblock -> $(readlink -f /dev/rockblock)"
else
    echo "Current status: NOT CONNECTED"
    echo "  Plug in the RockBLOCK 9704 to create the symlink"
fi
echo ""
