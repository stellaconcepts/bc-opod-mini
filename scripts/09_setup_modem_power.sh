#!/bin/bash
#===============================================================================
# 09_setup_modem_power.sh
# Installs modem power control utility for Quectel EC25 on Seeed R1000
#
# The 4G modem power is controlled via GPIO6 on gpiochip0.
# This script installs a utility to easily turn the modem on/off.
#
# Usage after installation:
#   modem-power on      # Turn on modem
#   modem-power off     # Turn off modem (saves ~0.3W)
#   modem-power status  # Check current state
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

log "Setting up modem power control..."

#-------------------------------------------------------------------------------
# Install gpiod if not present
#-------------------------------------------------------------------------------
if ! command -v gpioset &> /dev/null; then
    log "Installing gpiod..."
    apt-get update
    apt-get install -y gpiod
fi

#-------------------------------------------------------------------------------
# Create modem-power control script
#-------------------------------------------------------------------------------
log "Creating modem-power utility..."

cat > /usr/local/bin/modem-power << 'EOF'
#!/bin/bash
#===============================================================================
# modem-power - Control 4G modem power on Seeed R1000
#
# GPIO6 on gpiochip0 controls the Mini-PCIe power for the Quectel EC25 modem.
# Setting GPIO6 LOW = modem OFF
# Setting GPIO6 HIGH (default) = modem ON
#===============================================================================

GPIO_CHIP="0"
GPIO_LINE="6"
HOLD_PID_FILE="/run/modem-power-hold.pid"

case "${1:-}" in
    on)
        # Kill any existing gpioset process holding the line low
        if [[ -f "$HOLD_PID_FILE" ]]; then
            PID=$(cat "$HOLD_PID_FILE")
            if kill -0 "$PID" 2>/dev/null; then
                kill "$PID" 2>/dev/null
                sleep 0.5
            fi
            rm -f "$HOLD_PID_FILE"
        fi
        pkill -f "gpioset.*-c $GPIO_CHIP.*$GPIO_LINE=0" 2>/dev/null || true

        # Brief pulse to ensure line is released to default (pulled high)
        sleep 0.5

        echo "Modem power: ON"

        # Verify modem appears on USB (may take a few seconds)
        sleep 3
        if lsusb | grep -qi quectel; then
            echo "Modem detected on USB"
        else
            echo "Note: Modem may take 5-10 seconds to fully initialize"
        fi
        ;;

    off)
        # Kill any existing hold process
        if [[ -f "$HOLD_PID_FILE" ]]; then
            PID=$(cat "$HOLD_PID_FILE")
            kill "$PID" 2>/dev/null || true
            rm -f "$HOLD_PID_FILE"
        fi

        # Start gpioset in background to hold GPIO low
        nohup gpioset -c "$GPIO_CHIP" "$GPIO_LINE=0" >/dev/null 2>&1 &
        echo $! > "$HOLD_PID_FILE"

        echo "Modem power: OFF"
        echo "Power savings: ~0.3W"
        ;;

    status)
        if [[ -f "$HOLD_PID_FILE" ]] && kill -0 "$(cat "$HOLD_PID_FILE")" 2>/dev/null; then
            echo "Modem power: OFF (GPIO held low)"
        else
            # Check if modem is visible on USB
            if lsusb | grep -qi quectel; then
                echo "Modem power: ON (detected on USB)"
            else
                echo "Modem power: ON (not detected - may be initializing)"
            fi
        fi
        ;;

    *)
        echo "Usage: modem-power {on|off|status}"
        echo ""
        echo "Commands:"
        echo "  on      Turn on modem power"
        echo "  off     Turn off modem power (saves ~0.3W)"
        echo "  status  Show current modem power state"
        exit 1
        ;;
esac
EOF

chmod +x /usr/local/bin/modem-power

#-------------------------------------------------------------------------------
# Create systemd service for persistent modem power state (optional)
#-------------------------------------------------------------------------------
log "Creating modem-power systemd service..."

cat > /etc/systemd/system/modem-power-off.service << 'EOF'
[Unit]
Description=Hold 4G modem power OFF for power saving
After=multi-user.target
Conflicts=modem-power-on.service

[Service]
Type=simple
ExecStart=/usr/bin/gpioset -c 0 6=0
RemainAfterExit=no

[Install]
WantedBy=multi-user.target
EOF

# Service to ensure modem is ON (default - doesn't need to run continuously)
cat > /etc/systemd/system/modem-power-on.service << 'EOF'
[Unit]
Description=Ensure 4G modem power is ON
After=multi-user.target
Conflicts=modem-power-off.service

[Service]
Type=oneshot
ExecStart=/usr/local/bin/modem-power on
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload

#-------------------------------------------------------------------------------
# Summary
#-------------------------------------------------------------------------------
log "Modem power control setup complete"
echo ""
echo "=============================================="
echo "  Modem Power Control Installed"
echo "=============================================="
echo ""
echo "Usage:"
echo "  modem-power on      # Turn on modem"
echo "  modem-power off     # Turn off modem (saves ~0.3W)"
echo "  modem-power status  # Check current state"
echo ""
echo "To keep modem OFF by default (for power saving):"
echo "  sudo systemctl enable modem-power-off.service"
echo ""
echo "To keep modem ON by default (normal operation):"
echo "  sudo systemctl disable modem-power-off.service"
echo ""
echo "Current state:"
modem-power status
echo ""
