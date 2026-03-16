#!/bin/bash
#===============================================================================
# 06_setup_4g_modem.sh
# Configures Quectel EC25 4G LTE modem in ECM mode
#
# ECM (Ethernet Control Model) mode presents the modem as a standard
# network interface (usb0), which is simpler and often faster than QMI mode.
#
# Reference: https://www.jeffgeerling.com/blog/2022/using-4g-lte-wireless-modems-on-raspberry-pi/
#
# Expected environment variables:
#   MODEM_APN - Access Point Name for cellular data
#===============================================================================

set -e

# Configuration
MODEM_DEVICE="/dev/ttyUSB2"  # AT command port (may vary)
MODEM_DEVICE_ALT="/dev/ttyUSB3"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "${LOG_FILE:-/var/log/opodmini-setup.log}"
}

log_error() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] ERROR: $1" >&2
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] ERROR: $1" >> "${LOG_FILE:-/var/log/opodmini-setup.log}"
}

log_warn() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] WARNING: $1"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] WARNING: $1" >> "${LOG_FILE:-/var/log/opodmini-setup.log}"
}

#-------------------------------------------------------------------------------
# Install required packages
#-------------------------------------------------------------------------------
install_packages() {
    log "Installing modem utilities..."
    
    apt-get update || log_warn "apt-get update had errors, continuing anyway"
    apt-get install -y \
        minicom \
        usb-modeswitch \
        usb-modeswitch-data \
        ppp
    
    log "Modem utilities installed"
}

#-------------------------------------------------------------------------------
# Detect modem
#-------------------------------------------------------------------------------
detect_modem() {
    log "Detecting 4G modem..."
    
    # Check USB devices
    if ! lsusb | grep -i "quectel\|2c7c"; then
        log_error "Quectel modem not detected on USB"
        log "USB devices found:"
        lsusb
        return 1
    fi
    
    log "Modem detected on USB:"
    lsusb | grep -i "quectel\|2c7c"
    
    # Wait for ttyUSB devices to appear
    log "Waiting for serial devices..."
    sleep 3
    
    # Find AT command port
    if [[ -e "$MODEM_DEVICE" ]]; then
        log "Using AT command port: $MODEM_DEVICE"
    elif [[ -e "$MODEM_DEVICE_ALT" ]]; then
        MODEM_DEVICE="$MODEM_DEVICE_ALT"
        log "Using AT command port: $MODEM_DEVICE"
    else
        log_warn "Standard ttyUSB ports not found, searching..."
        for port in /dev/ttyUSB*; do
            if [[ -e "$port" ]]; then
                MODEM_DEVICE="$port"
                log "Found port: $MODEM_DEVICE"
                break
            fi
        done
    fi
    
    if [[ ! -e "$MODEM_DEVICE" ]]; then
        log_error "No modem serial port found"
        return 1
    fi
    
    return 0
}

#-------------------------------------------------------------------------------
# Send AT command to modem
#-------------------------------------------------------------------------------
send_at_command() {
    local cmd="$1"
    local timeout="${2:-5}"
    
    # Configure serial port
    stty -F "$MODEM_DEVICE" 115200 cs8 -cstopb -parenb -echo
    
    # Send command and read response
    {
        echo -e "${cmd}\r"
        sleep "$timeout"
    } < "$MODEM_DEVICE" > "$MODEM_DEVICE" &
    
    # Read response
    timeout "$timeout" cat "$MODEM_DEVICE" 2>/dev/null || true
}

#-------------------------------------------------------------------------------
# Configure modem for ECM mode
#-------------------------------------------------------------------------------
configure_ecm_mode() {
    log "Configuring modem for ECM mode..."
    
    # Check current USB mode
    log "Checking current USB network mode..."
    
    # Send AT command to check mode
    # USBNET mode: 0=QMI, 1=ECM, 2=MBIM
    
    # Set to ECM mode
    log "Setting USB network mode to ECM..."
    
    # Create expect-style script for AT commands
    cat > /tmp/modem_config.sh << 'ATEOF'
#!/bin/bash
DEVICE="$1"
APN="$2"

# Function to send AT command
send_cmd() {
    echo -e "$1\r" > "$DEVICE"
    sleep 2
}

# Configure serial port
stty -F "$DEVICE" 115200 cs8 -cstopb -parenb raw -echo

# Start background reader
cat "$DEVICE" &
CAT_PID=$!

# Send commands
send_cmd "AT"
send_cmd "AT+QCFG=\"usbnet\",1"  # Set ECM mode
send_cmd "AT+CGDCONT=1,\"IP\",\"$APN\""  # Set APN
send_cmd "AT+CFUN=1,1"  # Reset modem to apply changes

# Cleanup
kill $CAT_PID 2>/dev/null
ATEOF

    chmod +x /tmp/modem_config.sh
    
    # Run configuration
    if [[ -n "$MODEM_APN" ]]; then
        log "Configuring with APN: $MODEM_APN"
        timeout 30 /tmp/modem_config.sh "$MODEM_DEVICE" "$MODEM_APN" || true
    else
        log_warn "No APN configured, using default settings"
        timeout 30 /tmp/modem_config.sh "$MODEM_DEVICE" "internet" || true
    fi
    
    # Wait for modem to reset
    log "Waiting for modem to reset..."
    sleep 15
    
    rm -f /tmp/modem_config.sh
}

#-------------------------------------------------------------------------------
# Configure network interface
#-------------------------------------------------------------------------------
configure_network() {
    log "Configuring network interface..."
    
    # Wait for usb0 interface
    local retries=30
    while [[ $retries -gt 0 ]]; do
        if ip link show usb0 &>/dev/null; then
            log "usb0 interface detected"
            break
        fi
        log "Waiting for usb0 interface... ($retries attempts remaining)"
        sleep 2
        ((retries--))
    done
    
    if ! ip link show usb0 &>/dev/null; then
        log_warn "usb0 interface not found - modem may not be in ECM mode"
        log "Available interfaces:"
        ip link show
        return 1
    fi
    
    # Configure dhcpcd for usb0
    if [[ -f /etc/dhcpcd.conf ]]; then
        if ! grep -q "interface usb0" /etc/dhcpcd.conf; then
            log "Adding usb0 to dhcpcd configuration..."
            cat >> /etc/dhcpcd.conf << 'EOF'

# 4G Modem (ECM mode)
interface usb0
metric 200
EOF
        fi
    fi
    
    # Bring up interface
    log "Bringing up usb0 interface..."
    ip link set usb0 up
    
    # Request DHCP
    dhclient usb0 2>/dev/null || dhcpcd usb0 2>/dev/null || true
    
    # Check connectivity
    sleep 5
    if ip addr show usb0 | grep -q "inet "; then
        log "usb0 interface configured:"
        ip addr show usb0
        return 0
    else
        log_warn "usb0 interface has no IP address"
        return 1
    fi
}

#-------------------------------------------------------------------------------
# Create modem connection service
#-------------------------------------------------------------------------------
create_modem_service() {
    log "Creating modem connection service..."
    
    cat > /etc/systemd/system/opodmini-4g-modem.service << EOF
[Unit]
Description=OPODmini 4G Modem Connection
After=opodmini-gpio.service
Wants=opodmini-gpio.service

[Service]
Type=oneshot
ExecStartPre=/bin/sleep 10
ExecStart=/sbin/dhclient usb0
RemainAfterExit=yes
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable opodmini-4g-modem.service
    
    log "Modem service created and enabled"
}

#-------------------------------------------------------------------------------
# Test connectivity
#-------------------------------------------------------------------------------
test_connectivity() {
    log "Testing cellular connectivity..."
    
    # Try to ping through usb0
    if ping -I usb0 -c 3 8.8.8.8 &>/dev/null; then
        log "Cellular connectivity: OK"
        return 0
    else
        log_warn "Cellular connectivity test failed"
        log "This may be normal if the modem needs more time to connect"
        return 1
    fi
}

#-------------------------------------------------------------------------------
# Main
#-------------------------------------------------------------------------------
main() {
    log "=========================================="
    log "Setting up 4G LTE modem (ECM mode)"
    log "=========================================="
    
    install_packages
    
    if ! detect_modem; then
        log_error "Modem detection failed - check hardware connections"
        exit 1
    fi
    
    configure_ecm_mode
    configure_network
    create_modem_service
    test_connectivity || true  # Don't fail if connectivity test fails
    
    log "=========================================="
    log "4G modem setup complete"
    log "Interface: usb0"
    log "=========================================="
}

main "$@"

exit 0
