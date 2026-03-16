#!/bin/bash
#===============================================================================
# 08_optimize_power.sh
# Runtime power optimizations for Raspberry Pi CM4
#
# This script:
#   1. Disables unnecessary systemd services
#   2. Configures ethernet to 100Mbps
#   3. Sets up selective USB autosuspend (excludes 4G modem)
#   4. Makes optimizations persistent across reboots
#===============================================================================

set -euo pipefail

LOG_FILE="${LOG_FILE:-/var/log/opodmini-setup.log}"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

log_warn() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] WARNING: $1" | tee -a "$LOG_FILE"
}

# Check for root
if [[ $EUID -ne 0 ]]; then
    echo "This script must be run as root (use sudo)"
    exit 1
fi

log "Starting power optimization..."

#-------------------------------------------------------------------------------
# Disable unnecessary systemd services
#-------------------------------------------------------------------------------
log "Disabling unnecessary services..."

# List of services to disable (if they exist)
SERVICES_TO_DISABLE=(
    "bluetooth"           # Bluetooth (disabled in config.txt but service may exist)
    "hciuart"             # Bluetooth UART
    "avahi-daemon"        # mDNS/Bonjour - not needed for edge device
    "triggerhappy"        # Global hotkey daemon - not needed headless
    "wpa_supplicant"      # WiFi (disabled in config.txt but service may exist)
    "ModemManager"        # Not needed - using ECM mode with direct AT commands. Disabling prevents interference with ttyUSB ports (AT commands, GNSS)
)

for service in "${SERVICES_TO_DISABLE[@]}"; do
    if systemctl list-unit-files | grep -q "^${service}"; then
        log "Disabling: $service"
        systemctl disable --now "$service" 2>/dev/null || log_warn "Could not disable $service"
    else
        log "Service not found (skipping): $service"
    fi
done

#-------------------------------------------------------------------------------
# Configure ethernet to 100Mbps (saves power on PHY)
#-------------------------------------------------------------------------------
log "Configuring ethernet for power saving..."

# Install ethtool if not present
if ! command -v ethtool &> /dev/null; then
    log "Installing ethtool..."
    apt-get install -y ethtool
fi

# Create systemd service to set ethernet speed on boot
cat > /etc/systemd/system/ethernet-powersave.service << 'EOF'
[Unit]
Description=Set ethernet to 100Mbps for power saving
After=network-pre.target
Wants=network-pre.target

[Service]
Type=oneshot
ExecStart=/sbin/ethtool -s eth0 speed 100 duplex full autoneg off
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable ethernet-powersave.service

# Apply immediately if interface exists
if ip link show eth0 &>/dev/null; then
    ethtool -s eth0 speed 100 duplex full autoneg off 2>/dev/null || log_warn "Could not set ethernet speed (may already be configured)"
    log "Ethernet set to 100Mbps"
else
    log_warn "eth0 not found, will apply on next boot"
fi

#-------------------------------------------------------------------------------
# Configure selective USB autosuspend
# Excludes Quectel modem (vendor ID 2c7c) and common GNSS devices
#-------------------------------------------------------------------------------
log "Configuring USB autosuspend..."

# Create udev rules for USB power management
cat > /etc/udev/rules.d/99-usb-powersave.rules << 'EOF'
# Enable autosuspend for all USB devices by default
ACTION=="add", SUBSYSTEM=="usb", ATTR{power/control}="auto"

# Disable autosuspend for Quectel 4G modems (keep always on)
ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="2c7c", ATTR{power/control}="on"

# Disable autosuspend for common GNSS/GPS devices
# u-blox
ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="1546", ATTR{power/control}="on"
# SiRF
ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="0c20", ATTR{power/control}="on"
# Garmin
ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="091e", ATTR{power/control}="on"
# GlobalTop/Sierra Wireless
ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="1199", ATTR{power/control}="on"
EOF

# Reload udev rules
udevadm control --reload-rules
udevadm trigger

log "USB autosuspend configured (excludes 4G modem and GNSS)"

#-------------------------------------------------------------------------------
# Disable kernel due scheduler for power savings (optional, may affect performance)
#-------------------------------------------------------------------------------
# Uncomment if you want more aggressive power saving at cost of latency
# echo 'GRUB_CMDLINE_LINUX_DEFAULT="processor.max_cstate=1 intel_idle.max_cstate=1"' >> /etc/default/grub

#-------------------------------------------------------------------------------
# Summary
#-------------------------------------------------------------------------------
log "Power optimization complete"
log ""
log "Disabled services:"
for service in "${SERVICES_TO_DISABLE[@]}"; do
    if systemctl is-enabled "$service" 2>/dev/null | grep -q "disabled"; then
        log "  - $service (disabled)"
    fi
done
log ""
log "Ethernet: 100Mbps (persistent via systemd)"
log "USB: Autosuspend enabled (except 4G modem and GNSS)"
log ""
log "Reboot recommended to apply all changes"
