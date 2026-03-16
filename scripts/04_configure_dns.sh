#!/bin/bash
#===============================================================================
# 08_configure_dns.sh
# Configures persistent DNS servers (Google DNS: 8.8.8.8 and 8.8.4.4)
#
# Instead of editing /etc/resolv.conf directly (which gets overwritten by DHCP),
# this script configures DNS via /etc/dhcpcd.conf for persistence.
#===============================================================================

set -e

DHCPCD_CONF="/etc/dhcpcd.conf"
DNS_SERVERS="8.8.8.8 8.8.4.4"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "${LOG_FILE:-/var/log/opodmini-setup.log}"
}

log_error() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] ERROR: $1" >&2
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] ERROR: $1" >> "${LOG_FILE:-/var/log/opodmini-setup.log}"
}

#-------------------------------------------------------------------------------
# Configure DNS in dhcpcd.conf
#-------------------------------------------------------------------------------
configure_dhcpcd() {
    log "Configuring DNS servers in dhcpcd.conf..."
    
    if [[ ! -f "$DHCPCD_CONF" ]]; then
        log_error "dhcpcd.conf not found at $DHCPCD_CONF"
        exit 1
    fi
    
    # Backup original
    cp "$DHCPCD_CONF" "${DHCPCD_CONF}.bak.$(date +%Y%m%d%H%M%S)"
    
    # Check if static DNS is already configured
    if grep -qE "^static domain_name_servers=" "$DHCPCD_CONF"; then
        # Update existing entry
        sed -i "s/^static domain_name_servers=.*/static domain_name_servers=${DNS_SERVERS}/" "$DHCPCD_CONF"
        log "Updated existing DNS configuration"
    else
        # Add new entry
        cat >> "$DHCPCD_CONF" << EOF

# OPODmini DNS Configuration
# Use Google DNS servers for reliable resolution
static domain_name_servers=${DNS_SERVERS}
EOF
        log "Added DNS configuration to dhcpcd.conf"
    fi
    
    log "DNS servers configured: $DNS_SERVERS"
}

#-------------------------------------------------------------------------------
# Apply DNS immediately to resolv.conf
#-------------------------------------------------------------------------------
apply_dns_now() {
    log "Applying DNS servers to /etc/resolv.conf..."
    
    # Add to resolv.conf (may be overwritten, but immediate effect)
    # Check if nameservers already exist
    if ! grep -q "8.8.8.8" /etc/resolv.conf; then
        echo "nameserver 8.8.8.8" >> /etc/resolv.conf
    fi
    
    if ! grep -q "8.8.4.4" /etc/resolv.conf; then
        echo "nameserver 8.8.4.4" >> /etc/resolv.conf
    fi
    
    log "DNS applied to resolv.conf"
}

#-------------------------------------------------------------------------------
# Restart dhcpcd to apply changes
#-------------------------------------------------------------------------------
restart_dhcpcd() {
    log "Restarting dhcpcd service..."
    
    if systemctl is-active --quiet dhcpcd; then
        systemctl restart dhcpcd
        log "dhcpcd restarted"
    else
        log "dhcpcd is not running, starting..."
        systemctl start dhcpcd || true
    fi
}

#-------------------------------------------------------------------------------
# Verify DNS configuration
#-------------------------------------------------------------------------------
verify_dns() {
    log "Verifying DNS configuration..."
    
    echo ""
    echo "=== /etc/resolv.conf ===" 
    cat /etc/resolv.conf
    echo ""
    
    # Test DNS resolution
    log "Testing DNS resolution..."
    if host google.com &>/dev/null || nslookup google.com &>/dev/null || dig google.com &>/dev/null; then
        log "DNS resolution: OK"
    else
        log "DNS resolution test (may take time to propagate)"
    fi
}

#-------------------------------------------------------------------------------
# Main
#-------------------------------------------------------------------------------
main() {
    log "=========================================="
    log "Configuring DNS servers"
    log "=========================================="
    
    configure_dhcpcd
    apply_dns_now
    restart_dhcpcd
    verify_dns
    
    log "=========================================="
    log "DNS configuration complete"
    log "Servers: $DNS_SERVERS"
    log "=========================================="
}

main "$@"

exit 0
