#!/bin/bash
#===============================================================================
# 09_install_docker.sh
# Installs Docker CE and Docker Compose plugin from official Docker repository
#
# Based on official Docker installation for Debian:
# https://docs.docker.com/engine/install/debian/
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
# Remove old Docker installations
#-------------------------------------------------------------------------------
remove_old_docker() {
    log "Removing any old Docker installations..."
    
    # List of old packages to remove
    OLD_PACKAGES=(
        docker.io
        docker-compose
        docker-doc
        podman-docker
        containerd
        runc
    )
    
    # Get list of installed packages from the list
    INSTALLED=""
    for pkg in "${OLD_PACKAGES[@]}"; do
        if dpkg -l "$pkg" &>/dev/null 2>&1; then
            INSTALLED="$INSTALLED $pkg"
        fi
    done
    
    if [[ -n "$INSTALLED" ]]; then
        log "Removing:$INSTALLED"
        apt-get remove -y $INSTALLED || true
    else
        log "No old Docker packages found"
    fi
}

#-------------------------------------------------------------------------------
# Install prerequisites
#-------------------------------------------------------------------------------
install_prerequisites() {
    log "Installing prerequisites..."
    
    apt-get update || log_warn "apt-get update had errors, continuing anyway"
    apt-get install -y \
        ca-certificates \
        curl \
        gnupg \
        lsb-release
    
    log "Prerequisites installed"
}

#-------------------------------------------------------------------------------
# Add Docker repository
#-------------------------------------------------------------------------------
add_docker_repo() {
    log "Adding Docker repository..."
    
    # Create keyrings directory
    install -m 0755 -d /etc/apt/keyrings
    
    # Download Docker's GPG key
    log "Downloading Docker GPG key..."
    curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
    chmod a+r /etc/apt/keyrings/docker.asc
    
    # Get version codename
    source /etc/os-release
    CODENAME="${VERSION_CODENAME:-buster}"
    
    log "Using Debian codename: $CODENAME"
    
    # Add repository
    log "Adding Docker APT repository..."
    cat > /etc/apt/sources.list.d/docker.list << EOF
deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian ${CODENAME} stable
EOF
    
    # For Raspbian, we need to use the Debian repo but may need armhf architecture
    # Check if we're on ARM
    ARCH=$(dpkg --print-architecture)
    log "System architecture: $ARCH"
    
    log "Docker repository added"
}

#-------------------------------------------------------------------------------
# Install Docker
#-------------------------------------------------------------------------------
install_docker() {
    log "Installing Docker CE..."
    
    apt-get update || log_warn "apt-get update had errors, continuing anyway"
    
    # Install Docker packages
    apt-get install -y \
        docker-ce \
        docker-ce-cli \
        containerd.io \
        docker-buildx-plugin \
        docker-compose-plugin
    
    log "Docker packages installed"
}

#-------------------------------------------------------------------------------
# Configure Docker
#-------------------------------------------------------------------------------
configure_docker() {
    log "Configuring Docker..."
    
    # Enable Docker service
    systemctl enable docker
    systemctl start docker
    
    # Create docker config directory if needed
    mkdir -p /etc/docker
    
    # Optional: Configure Docker daemon (e.g., logging, storage driver)
    if [[ ! -f /etc/docker/daemon.json ]]; then
        cat > /etc/docker/daemon.json << 'EOF'
{
    "log-driver": "json-file",
    "log-opts": {
        "max-size": "10m",
        "max-file": "3"
    },
    "storage-driver": "overlay2"
}
EOF
        log "Docker daemon configuration created"
        
        # Restart to apply config
        systemctl restart docker
    fi
    
    log "Docker configured and started"
}

#-------------------------------------------------------------------------------
# Verify installation
#-------------------------------------------------------------------------------
verify_docker() {
    log "Verifying Docker installation..."
    
    echo ""
    echo "=== Docker Version ==="
    docker version
    echo ""
    
    echo "=== Docker Compose Version ==="
    docker compose version
    echo ""
    
    # Test Docker
    log "Running Docker hello-world test..."
    if docker run --rm hello-world &>/dev/null; then
        log "Docker test: OK"
    else
        log_warn "Docker test failed - may need reboot"
    fi
}

#-------------------------------------------------------------------------------
# Main
#-------------------------------------------------------------------------------
main() {
    log "=========================================="
    log "Installing Docker CE"
    log "=========================================="
    
    # Check if Docker is already installed
    if command -v docker &>/dev/null && docker version &>/dev/null; then
        log "Docker is already installed"
        docker version
        log "Skipping installation"
        exit 0
    fi
    
    remove_old_docker
    install_prerequisites
    add_docker_repo
    install_docker
    configure_docker
    verify_docker
    
    log "=========================================="
    log "Docker installation complete"
    log "=========================================="
}

main "$@"

exit 0
