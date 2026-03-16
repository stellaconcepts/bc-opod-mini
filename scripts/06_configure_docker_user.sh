#!/bin/bash
#===============================================================================
# 10_configure_docker_user.sh
# Adds the new admin user to the docker group
#
# This allows the user to run docker commands without sudo.
#
# Expected environment variables:
#   NEW_USERNAME - Username to add to docker group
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
# Main
#-------------------------------------------------------------------------------
main() {
    log "=========================================="
    log "Configuring Docker user access"
    log "=========================================="
    
    # Check if NEW_USERNAME is set
    if [[ -z "$NEW_USERNAME" ]]; then
        log_error "NEW_USERNAME not set"
        exit 1
    fi
    
    # Check if user exists
    if ! id "$NEW_USERNAME" &>/dev/null; then
        log_error "User $NEW_USERNAME does not exist"
        exit 1
    fi
    
    # Check if docker group exists
    if ! getent group docker &>/dev/null; then
        log "Creating docker group..."
        groupadd docker
    fi
    
    # Check if user is already in docker group
    if groups "$NEW_USERNAME" | grep -q "\bdocker\b"; then
        log "User $NEW_USERNAME is already in docker group"
    else
        log "Adding $NEW_USERNAME to docker group..."
        usermod -aG docker "$NEW_USERNAME"
        log "User $NEW_USERNAME added to docker group"
    fi
    
    # Show user's groups
    log "User groups for $NEW_USERNAME:"
    groups "$NEW_USERNAME"
    
    log "=========================================="
    log "Docker user configuration complete"
    log "Note: User must log out and back in for group changes to take effect"
    log "=========================================="
}

main "$@"

exit 0
