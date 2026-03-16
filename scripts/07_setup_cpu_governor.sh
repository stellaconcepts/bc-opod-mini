#!/bin/bash
# =============================================================================
# 11_setup_cpu_governor.sh
# Sets CPU governor to powersave mode persistently for reduced power consumption
# =============================================================================

set -euo pipefail

LOG_FILE="/var/log/opodmini-setup.log"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

# Check for root
if [[ $EUID -ne 0 ]]; then
    echo "This script must be run as root (use sudo)"
    exit 1
fi

log "Setting up CPU governor for power saving..."

# Create systemd service for CPU governor
cat > /etc/systemd/system/cpu-powersave.service << 'EOF'
[Unit]
Description=Set CPU governor to powersave
After=multi-user.target

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'echo powersave | tee /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

# Enable and start the service
systemctl daemon-reload
systemctl enable cpu-powersave.service
systemctl start cpu-powersave.service

# Verify
CURRENT_GOV=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || echo "unknown")
log "CPU governor set to: $CURRENT_GOV"

if [[ "$CURRENT_GOV" == "powersave" ]]; then
    log "CPU governor configured successfully"
else
    log "Warning: Governor may not have applied correctly, verify after reboot"
fi

log "CPU governor setup complete"
