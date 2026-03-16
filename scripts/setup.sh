#!/bin/bash
#===============================================================================
# OPODmini Setup
# Setup script for Raspberry Pi OS Trixie Lite (64-bit)
#
# This script orchestrates the setup of:
#   1. GPIO daemon for 4G modem power control
#   2. 4G modem configuration (ECM mode)
#   3. Tailscale VPN
#   4. DNS configuration
#   5. Docker installation
#   6. Docker user permissions
#   7. CPU governor for power saving
#
# Prerequisites:
#   - Fresh install of Raspberry Pi OS Trixie Lite (64-bit)
#   - User already configured (not using default pi user)
#   - Network connectivity
#===============================================================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
LOG_FILE="/var/log/opodmini-setup.log"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

#-------------------------------------------------------------------------------
# Logging functions
#-------------------------------------------------------------------------------
log() {
    local msg="[$(date '+%Y-%m-%d %H:%M:%S')] $1"
    echo -e "${GREEN}${msg}${NC}"
    echo "$msg" >> "$LOG_FILE"
}

log_warn() {
    local msg="[$(date '+%Y-%m-%d %H:%M:%S')] WARNING: $1"
    echo -e "${YELLOW}${msg}${NC}"
    echo "$msg" >> "$LOG_FILE"
}

log_error() {
    local msg="[$(date '+%Y-%m-%d %H:%M:%S')] ERROR: $1"
    echo -e "${RED}${msg}${NC}"
    echo "$msg" >> "$LOG_FILE"
}

#-------------------------------------------------------------------------------
# Check prerequisites
#-------------------------------------------------------------------------------
check_prerequisites() {
    # Must run as root
    if [[ $EUID -ne 0 ]]; then
        echo -e "${RED}This script must be run as root (use sudo)${NC}"
        exit 1
    fi

    # Get the actual user (not root)
    NEW_USERNAME="${SUDO_USER:-$(logname 2>/dev/null)}"
    if [[ -z "$NEW_USERNAME" || "$NEW_USERNAME" == "root" ]]; then
        echo -e "${YELLOW}Could not detect username. Please enter it:${NC}"
        read -p "Username: " NEW_USERNAME
    fi

    export NEW_USERNAME
    log "Running as user: $NEW_USERNAME"

    # Check OS
    if [[ -f /etc/os-release ]]; then
        source /etc/os-release
        log "Detected OS: $PRETTY_NAME"
    fi
}

#-------------------------------------------------------------------------------
# Collect inputs
#-------------------------------------------------------------------------------
collect_inputs() {
    echo ""
    echo -e "${BLUE}==========================================${NC}"
    echo -e "${BLUE}  OPODmini Setup${NC}"
    echo -e "${BLUE}  Configuration${NC}"
    echo -e "${BLUE}==========================================${NC}"
    echo ""

    # Tailscale auth key
    echo -e "${YELLOW}Tailscale Auth Key${NC}"
    echo "Get a pre-authenticated key from: https://login.tailscale.com/admin/settings/keys"
    while true; do
        read -p "Enter Tailscale auth key: " TAILSCALE_AUTH_KEY
        if [[ -z "$TAILSCALE_AUTH_KEY" ]]; then
            echo -e "${RED}Tailscale auth key cannot be empty${NC}"
        elif [[ ! "$TAILSCALE_AUTH_KEY" =~ ^tskey- ]]; then
            echo -e "${YELLOW}Warning: Key doesn't start with 'tskey-'. Continue anyway? (y/n)${NC}"
            read -p "" confirm
            if [[ "$confirm" == "y" || "$confirm" == "Y" ]]; then
                break
            fi
        else
            break
        fi
    done

    # 4G APN
    echo ""
    echo -e "${YELLOW}4G Modem APN Configuration${NC}"
    echo "The APN is provided by your mobile carrier (e.g., 'internet', 'data', 'broadband')"
    while true; do
        read -p "Enter 4G APN: " MODEM_APN
        if [[ -z "$MODEM_APN" ]]; then
            echo -e "${RED}APN cannot be empty${NC}"
        else
            break
        fi
    done

    export TAILSCALE_AUTH_KEY
    export MODEM_APN

    echo ""
    echo -e "${GREEN}Configuration collected${NC}"
}

#-------------------------------------------------------------------------------
# Run individual setup scripts
#-------------------------------------------------------------------------------
run_script() {
    local script_name="$1"
    local script_path="${SCRIPT_DIR}/${script_name}"

    if [[ ! -f "$script_path" ]]; then
        log_error "Script not found: $script_path"
        return 1
    fi

    log "Running: $script_name"
    chmod +x "$script_path"

    if ! bash "$script_path"; then
        log_error "Script failed: $script_name"
        return 1
    fi

    log "Completed: $script_name"
    return 0
}

#-------------------------------------------------------------------------------
# Main
#-------------------------------------------------------------------------------
main() {
    echo ""
    echo -e "${BLUE}==========================================${NC}"
    echo -e "${BLUE}  OPODmini Setup${NC}"
    echo -e "${BLUE}  Raspberry Pi OS Trixie Lite${NC}"
    echo -e "${BLUE}==========================================${NC}"
    echo ""

    check_prerequisites
    collect_inputs

    # Export variables for sub-scripts
    export LOG_FILE

    log "Starting setup..."

    # Update package lists
    log "Updating package lists..."
    apt-get update

    # Run setup scripts in order
    local scripts=(
        "01_setup_gpiod.sh"
        "02_setup_4g_modem.sh"
        "03_install_tailscale.sh"
        "04_configure_dns.sh"
        "05_install_docker.sh"
        "06_configure_docker_user.sh"
        "07_setup_cpu_governor.sh"
        "08_optimize_power.sh"
        "09_setup_modem_power.sh"
        "10_setup_modem_switch.sh"
    )

    local failed=0
    for script in "${scripts[@]}"; do
        if ! run_script "$script"; then
            failed=1
            log_error "Setup failed at: $script"
            echo -e "${YELLOW}Continue with remaining scripts? (y/n)${NC}"
            read -p "" continue_setup
            if [[ "$continue_setup" != "y" && "$continue_setup" != "Y" ]]; then
                break
            fi
        fi
    done

    echo ""
    echo -e "${BLUE}==========================================${NC}"
    if [[ $failed -eq 0 ]]; then
        echo -e "${GREEN}  Setup Complete - All tasks successful${NC}"
    else
        echo -e "${YELLOW}  Setup Complete - Some tasks had issues${NC}"
        echo -e "${YELLOW}  Check log: $LOG_FILE${NC}"
    fi
    echo -e "${BLUE}==========================================${NC}"
    echo ""
    echo "The system needs to reboot to apply all changes."
    echo ""
    read -p "Press Enter to reboot, or Ctrl+C to cancel..."

    log "Setup complete. Rebooting..."
    reboot
}

main "$@"
