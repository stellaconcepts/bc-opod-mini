#!/bin/bash
#===============================================================================
# 07_install_tailscale.sh
# Installs and configures Tailscale VPN
#
# Expected environment variables:
#   TAILSCALE_AUTH_KEY - Pre-authenticated key for Tailscale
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
# Install Tailscale
#-------------------------------------------------------------------------------
install_tailscale() {
    log "Installing Tailscale..."
    
    # Check if already installed
    if command -v tailscale &>/dev/null; then
        log "Tailscale is already installed"
        tailscale version
        return 0
    fi
    
    # Download and run installer
    curl -fsSL https://tailscale.com/install.sh | sh
    
    # Verify installation
    if ! command -v tailscale &>/dev/null; then
        log_error "Tailscale installation failed"
        exit 1
    fi
    
    log "Tailscale installed successfully"
    tailscale version
}

#-------------------------------------------------------------------------------
# Configure and authenticate Tailscale
#-------------------------------------------------------------------------------
configure_tailscale() {
    log "Configuring Tailscale..."
    
    # Ensure tailscaled is running
    systemctl enable tailscaled
    systemctl start tailscaled
    
    # Wait for daemon to be ready
    sleep 3
    
    # Check if auth key is provided
    if [[ -z "$TAILSCALE_AUTH_KEY" ]]; then
        log_error "TAILSCALE_AUTH_KEY not set"
        log "You can authenticate manually with: sudo tailscale up --accept-dns=false"
        exit 1
    fi
    
    # Authenticate with key
    # --accept-dns=false: Don't use Tailscale's DNS (we're setting our own)
    # --auth-key: Use pre-authenticated key
    log "Authenticating with Tailscale..."
    
    if tailscale up --accept-dns=false --auth-key="$TAILSCALE_AUTH_KEY"; then
        log "Tailscale authenticated successfully"
    else
        log_error "Tailscale authentication failed"
        log "Check that your auth key is valid and not expired"
        exit 1
    fi
}

#-------------------------------------------------------------------------------
# Show Tailscale status
#-------------------------------------------------------------------------------
show_status() {
    log "Tailscale status:"
    echo ""
    tailscale status || true
    echo ""
    
    log "Tailscale IP:"
    tailscale ip -4 2>/dev/null || echo "No IPv4 assigned yet"
    tailscale ip -6 2>/dev/null || echo "No IPv6 assigned yet"
}

#-------------------------------------------------------------------------------
# Main
#-------------------------------------------------------------------------------
main() {
    log "=========================================="
    log "Installing and configuring Tailscale"
    log "=========================================="
    
    install_tailscale
    configure_tailscale
    show_status
    
    log "=========================================="
    log "Tailscale setup complete"
    log "=========================================="
}

main "$@"

exit 0
