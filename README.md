# OPODmini

Edge computing device for Blue Carbon environmental monitoring. This repository contains OS setup scripts and Docker stack configuration for the OPODmini hardware platform.

## Project Structure

```
opodmini/
├── scripts/                    # OS setup and configuration scripts
│   ├── setup.sh                # Stage 1 - User setup (run as pi)
│   ├── setup-continue.sh       # Stage 2 - System configuration
│   ├── 04_strip_ui.sh          # Remove desktop, disable HDMI/WiFi/BT
│   ├── 05_setup_gpiod.sh       # GPIO setup for 4G modem control
│   ├── 06_setup_4g_modem.sh    # Quectel EC25 ECM mode configuration
│   ├── 07_install_tailscale.sh # Tailscale VPN installation
│   ├── 08_configure_dns.sh     # DNS configuration (Google DNS)
│   ├── 09_install_docker.sh    # Docker CE installation
│   └── 10_configure_docker_user.sh
├── stack/                      # Docker Compose stack
│   ├── docker-compose.yml      # Service definitions
│   ├── nodered/                # Node-RED flow configurations
│   │   └── flows.json
│   └── rockblock/              # RockBLOCK satellite modem integration
│       └── app.py
└── OS/                         # OS configuration files
    └── config.txt              # Raspberry Pi boot configuration
```

## Hardware

The OPODmini is built on a Raspberry Pi with the following interfaces:

| Interface | Description |
|-----------|-------------|
| RS-485 | Industrial serial communication |
| RS-232 | Standard serial interface |
| 2x USB-A | USB host ports |
| 1x USB-C | Power/data |
| 2x DI | Digital inputs |
| 2x DO | Digital outputs |
| 4G LTE | Quectel EC25 modem (Mini-PCIe) |
| GPIO5/6 | Modem power control |

## OS Setup

The setup process configures a fresh Raspbian Buster installation in two stages.

### Stage 1: User Setup (run as pi)

```bash
# Copy scripts to the Pi
scp -r scripts/ pi@<pi-ip>:/home/pi/

# SSH in and run Stage 1
ssh pi@<pi-ip>
cd /home/pi/scripts
sudo bash setup.sh
```

This will:
- Create your new admin user
- Delete the default `pi` user
- Disable root SSH login

**After Stage 1 completes, log out (don't reboot).**

### Stage 2: System Setup (run as new user)

```bash
# Copy scripts to the new user's home
scp -r scripts/ newuser@<pi-ip>:/home/newuser/

# SSH in as new user and run Stage 2
ssh newuser@<pi-ip>
cd ~/scripts
sudo bash setup-continue.sh
```

This will prompt for:
- Tailscale auth key (from https://login.tailscale.com/admin/settings/keys)
- 4G APN (from your mobile carrier)

Then automatically:
- Fix apt sources (handles broken/outdated mirrors)
- Remove desktop/UI packages for lightweight operation
- Disable HDMI, WiFi, Bluetooth to save power
- Setup GPIO for 4G modem power control
- Configure 4G modem in ECM mode
- Install and authenticate Tailscale VPN
- Configure DNS servers (8.8.8.8, 8.8.4.4)
- Install Docker CE with compose plugin
- Add user to docker group
- Reboot to apply changes

## Docker Stack

The Docker stack provides the runtime services for the OPODmini.

### Services

| Service | Port | Description |
|---------|------|-------------|
| **Node-RED** | 1880 | Flow-based automation and data processing. Connects to serial devices (`/dev/ttyACM0`, `/dev/ttyACM1`) for sensor communication. |
| **Glances** | 61208 | Real-time system monitoring dashboard |
| **Uptime Kuma** | 3001 | Service uptime monitoring and alerting |
| **Fail2ban** | - | Intrusion prevention (monitors auth logs) |

### Starting the Stack

```bash
cd stack/
docker compose up -d
```

### Environment Variables

Create a `.env` file in the `stack/` directory:

```env
# Node-RED
NODE_RED_TAG=latest-debian
NODE_RED_PORT=1880

# Timezone
TZ=Australia/Brisbane

# Uptime Kuma
UPTIME_KUMA_USERNAME=admin
UPTIME_KUMA_PASSWORD=your-secure-password
```

## RockBLOCK Integration

The `stack/rockblock/` directory contains code for communicating with a RockBLOCK 9603 satellite modem, enabling remote communication in areas without cellular coverage.

## Logs

- **Setup logs**: `/var/log/opodmini-setup.log`
- **Docker logs**: `docker compose logs -f [service]`

## Troubleshooting

### 4G Modem Not Connecting
```bash
# Check modem is detected
lsusb | grep -i quectel

# Check GPIO power is on
gpioget gpiochip4 6  # Should return 1

# Check network interface
ip addr show usb0
```

### Tailscale Issues
```bash
# Check status
sudo tailscale status

# Re-authenticate
sudo tailscale up --accept-dns=false
```

### Apt Source Errors
The setup script automatically fixes common broken mirrors (aliyun, archive.raspbian.org). If you encounter issues manually:
```bash
# Use working USTC mirrors
sudo tee /etc/apt/sources.list << 'EOF'
deb http://mirrors.ustc.edu.cn/raspbian/raspbian/ buster main contrib non-free rpi
deb http://mirrors.ustc.edu.cn/archive.raspberrypi.org/debian/ buster main
EOF
sudo apt update
```
