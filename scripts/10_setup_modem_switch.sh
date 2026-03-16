#!/bin/bash
#===============================================================================
# 10_setup_modem_switch.sh
# Sets up GPIO17 digital input to control modem power on/off
#
# Monitors GPIO17 and turns modem power on/off based on input state:
# - Input HIGH = Modem ON
# - Input LOW  = Modem OFF
#
# Modem power is controlled via GPIO6 on gpiochip0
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

log "Setting up modem power switch control on GPIO17..."

#-------------------------------------------------------------------------------
# Create the modem switch daemon script
#-------------------------------------------------------------------------------
log "Creating modem switch daemon..."

cat > /usr/local/bin/modem-switch-daemon << 'DAEMON_EOF'
#!/bin/bash
#===============================================================================
# modem-switch-daemon
# Monitors GPIO17 input and controls modem power (GPIO6) accordingly
#
# GPIO17 HIGH = Modem ON
# GPIO17 LOW  = Modem OFF
#===============================================================================

# Input GPIO (digital input)
INPUT_CHIP="0"
INPUT_LINE="17"

# Modem power GPIO
MODEM_CHIP="0"
MODEM_LINE="6"

# Debounce time in seconds
DEBOUNCE_TIME=1

HOLD_PID_FILE="/run/modem-power-hold.pid"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] modem-switch: $1"
    logger -t modem-switch "$1"
}

# Function to turn modem on
modem_on() {
    # Kill any process holding GPIO low
    if [[ -f "$HOLD_PID_FILE" ]]; then
        PID=$(cat "$HOLD_PID_FILE")
        if kill -0 "$PID" 2>/dev/null; then
            kill "$PID" 2>/dev/null || true
            sleep 0.5
        fi
        rm -f "$HOLD_PID_FILE"
    fi
    pkill -f "gpioset.*-c $MODEM_CHIP.*$MODEM_LINE=0" 2>/dev/null || true
    log "Modem power ON (GPIO17 HIGH)"
}

# Function to turn modem off
modem_off() {
    # Kill any existing hold process
    if [[ -f "$HOLD_PID_FILE" ]]; then
        PID=$(cat "$HOLD_PID_FILE")
        kill "$PID" 2>/dev/null || true
        rm -f "$HOLD_PID_FILE"
    fi
    pkill -f "gpioset.*-c $MODEM_CHIP.*$MODEM_LINE=0" 2>/dev/null || true

    # Start new hold process
    gpioset -c "$MODEM_CHIP" "$MODEM_LINE=0" &
    echo $! > "$HOLD_PID_FILE"
    log "Modem power OFF (GPIO17 LOW)"
}

# Function to read current input state
read_input() {
    local result
    result=$(gpioget -c "$INPUT_CHIP" "$INPUT_LINE" 2>/dev/null)
    if echo "$result" | grep -q "active"; then
        echo "1"
    else
        echo "0"
    fi
}

log "Starting modem switch daemon"
log "Input: GPIO$INPUT_LINE on chip $INPUT_CHIP"
log "Output: GPIO$MODEM_LINE on chip $MODEM_CHIP (modem power)"

# Set initial state based on current input
CURRENT_STATE=$(read_input)
log "Initial GPIO17 state: $CURRENT_STATE"

if [[ "$CURRENT_STATE" == "1" ]]; then
    modem_on
else
    modem_off
fi

LAST_STATE="$CURRENT_STATE"
LAST_CHANGE=$(date +%s)

# Main monitoring loop using gpiomon
log "Watching GPIO17 for changes..."

gpiomon -c "$INPUT_CHIP" -e both "$INPUT_LINE" 2>/dev/null | while read -r line; do
    # Parse the event
    if echo "$line" | grep -q "rising"; then
        NEW_STATE="1"
    elif echo "$line" | grep -q "falling"; then
        NEW_STATE="0"
    else
        continue
    fi

    # Debounce check
    NOW=$(date +%s)
    if (( NOW - LAST_CHANGE < DEBOUNCE_TIME )); then
        continue
    fi

    if [[ "$NEW_STATE" != "$LAST_STATE" ]]; then
        log "GPIO17 changed: $LAST_STATE -> $NEW_STATE"

        if [[ "$NEW_STATE" == "1" ]]; then
            modem_on
        else
            modem_off
        fi

        LAST_STATE="$NEW_STATE"
        LAST_CHANGE=$NOW
    fi
done
DAEMON_EOF

chmod +x /usr/local/bin/modem-switch-daemon

#-------------------------------------------------------------------------------
# Create systemd service
#-------------------------------------------------------------------------------
log "Creating systemd service..."

cat > /etc/systemd/system/modem-switch.service << 'EOF'
[Unit]
Description=Modem Power Switch Daemon (GPIO17 controls modem power)
After=multi-user.target

[Service]
Type=simple
ExecStart=/usr/local/bin/modem-switch-daemon
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload

#-------------------------------------------------------------------------------
# Summary
#-------------------------------------------------------------------------------
log "Modem switch setup complete"
echo ""
echo "=============================================="
echo "  Modem Switch Control Installed"
echo "=============================================="
echo ""
echo "GPIO17 now controls modem power:"
echo "  GPIO17 HIGH = Modem ON"
echo "  GPIO17 LOW  = Modem OFF"
echo ""
echo "To enable automatic control:"
echo "  sudo systemctl enable modem-switch.service"
echo "  sudo systemctl start modem-switch.service"
echo ""
echo "To check status:"
echo "  sudo systemctl status modem-switch.service"
echo "  journalctl -u modem-switch.service -f"
echo ""
echo "Note: This service conflicts with manual 'modem-power' commands."
echo "      Disable this service if you want manual control."
echo ""
