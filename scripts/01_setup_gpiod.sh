#!/bin/bash
#===============================================================================
# 05_setup_gpiod.sh
# Installs gpiod and configures GPIO pins for 4G modem power control
#
# GPIO Configuration:
#   - GPIO6 (gpiochip4 pin 6): Power on Mini-PCIe (HIGH = on)
#   - GPIO5 (gpiochip4 pin 5): Reset line (HIGH = release reset)
#===============================================================================

set -e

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
# Install gpiod
#-------------------------------------------------------------------------------
install_gpiod() {
    log "Installing gpiod..."
    
    apt-get update || log_warn "apt-get update had errors, continuing anyway"
    apt-get install -y gpiod
    
    # Verify installation
    if ! command -v gpiodetect &>/dev/null; then
        log_error "gpiod installation failed"
        exit 1
    fi
    
    log "gpiod installed successfully"
}

#-------------------------------------------------------------------------------
# Detect GPIO chips
#-------------------------------------------------------------------------------
detect_gpio() {
    log "Detecting GPIO chips..."
    
    gpiodetect
    
    # Check for gpiochip4 (used for modem control)
    if ! gpiodetect | grep -q "gpiochip4"; then
        log_warn "gpiochip4 not found - GPIO pin numbers may need adjustment"
        log "Available GPIO chips:"
        gpiodetect
    fi
}

#-------------------------------------------------------------------------------
# Configure GPIO for modem
#-------------------------------------------------------------------------------
configure_gpio() {
    log "Configuring GPIO pins for modem..."
    
    # Power on Mini-PCIe (GPIO6 high)
    log "Setting GPIO6 HIGH (Power on Mini-PCIe)..."
    if gpioset gpiochip4 6=1 2>/dev/null; then
        log "GPIO6 set to HIGH"
    else
        log_warn "Could not set GPIO6 - may need different chip number"
    fi
    
    # Release reset (GPIO5 high)
    log "Setting GPIO5 HIGH (Release reset)..."
    if gpioset gpiochip4 5=1 2>/dev/null; then
        log "GPIO5 set to HIGH"
    else
        log_warn "Could not set GPIO5 - may need different chip number"
    fi
    
    # Wait for modem to power up
    log "Waiting 5 seconds for modem to initialize..."
    sleep 5
}

#-------------------------------------------------------------------------------
# Create systemd service for GPIO at boot
#-------------------------------------------------------------------------------
create_gpio_service() {
    log "Creating GPIO startup service..."
    
    cat > /etc/systemd/system/opodmini-gpio.service << 'EOF'
[Unit]
Description=OPODmini GPIO Configuration for 4G Modem
After=local-fs.target
Before=network-pre.target

[Service]
Type=oneshot
ExecStart=/usr/bin/gpioset gpiochip4 6=1
ExecStart=/usr/bin/gpioset gpiochip4 5=1
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

    systemctl daemon-reload
    systemctl enable opodmini-gpio.service
    
    log "GPIO service created and enabled"
}

#-------------------------------------------------------------------------------
# Show GPIO info
#-------------------------------------------------------------------------------
show_gpio_info() {
    log "GPIO information:"
    echo ""
    echo "=== GPIO Detection ==="
    gpiodetect
    echo ""
    echo "=== gpiochip4 Info (if available) ==="
    gpioinfo gpiochip4 2>/dev/null || echo "gpiochip4 not available"
}

#-------------------------------------------------------------------------------
# Main
#-------------------------------------------------------------------------------
main() {
    log "=========================================="
    log "Setting up GPIO for 4G modem"
    log "=========================================="
    
    install_gpiod
    detect_gpio
    configure_gpio
    create_gpio_service
    show_gpio_info
    
    log "=========================================="
    log "GPIO setup complete"
    log "=========================================="
}

main "$@"

exit 0
