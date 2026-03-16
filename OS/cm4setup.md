# Raspberry Pi CM4 Setup Guide

This guide describes the process for setting up a Raspberry Pi Compute Module 4 (CM4) from an Ubuntu host machine.

## Prerequisites

- Ubuntu host machine
- Raspberry Pi CM4 with IO board or carrier board
- USB-C cable for flashing (connects to CM4 IO board USB slave port)
- MicroSD card or eMMC (depending on CM4 variant)

## Repository

Clone the OPODmini repository:

```bash
git clone https://github.com/<YOUR_USERNAME>/opodmini.git
cd opodmini
```

## Step 1: Install rpiboot (Ubuntu Host)

Install the required tools to mount the CM4's eMMC storage:

```bash
sudo apt update
sudo apt install -y git libusb-1.0-0-dev build-essential

git clone --depth=1 https://github.com/raspberrypi/usbboot
cd usbboot
make
sudo ./rpiboot
```

## Step 2: Download Raspberry Pi OS

Download the Raspberry Pi OS image:

```bash
wget https://downloads.raspberrypi.com/raspios_lite_arm64/images/raspios_lite_arm64-2024-11-19/2024-11-19-raspios-bookworm-arm64-lite.img.xz
xz -d 2024-11-19-raspios-bookworm-arm64-lite.img.xz
```

Or use the Raspberry Pi Imager for a GUI-based approach.

## Step 3: Flash the Image

Once `rpiboot` has mounted the eMMC, it will appear as a block device (e.g., `/dev/sda`). Identify the device:

```bash
lsblk
```

Flash the image:

```bash
sudo dd if=2024-11-19-raspios-bookworm-arm64-lite.img of=/dev/sdX bs=4M status=progress conv=fsync
```

Replace `/dev/sdX` with your actual device.

## Step 4: Mount the Boot Partition

After flashing, mount the boot partition to configure headless setup:

```bash
sudo mkdir -p /mnt/boot
sudo mount /dev/sdX1 /mnt/boot
```

## Step 5: Create userconf.txt

Create a `userconf.txt` file in the boot partition to set up the default user credentials.

### Generate the Password Hash

Generate a hashed password using OpenSSL:

```bash
echo 'your_password_here' | openssl passwd -6 -stdin
```

This outputs a SHA-512 hashed password (e.g., `$6$xyz...`).

### Create the File

Create `userconf.txt` with the format `username:hashed_password`:

```bash
echo 'your_username:$6$YOUR_HASHED_PASSWORD_HERE' | sudo tee /mnt/boot/userconf.txt
```

Example (replace with your actual values):

```bash
echo 'opod:$6$rounds=656000$randomsalt$hashedpasswordstring' | sudo tee /mnt/boot/userconf.txt
```

## Step 6: Enable SSH

Create a blank `ssh` file in the boot partition to enable SSH on first boot:

```bash
sudo touch /mnt/boot/ssh
```

## Step 7: Configure Network (Optional)

For WiFi, create `wpa_supplicant.conf`:

```bash
sudo tee /mnt/boot/wpa_supplicant.conf << 'EOF'
country=AU
ctrl_interface=DIR=/var/run/wpa_supplicant GROUP=netdev
update_config=1

network={
    ssid="YOUR_WIFI_SSID"
    psk="YOUR_WIFI_PASSWORD"
    key_mgmt=WPA-PSK
}
EOF
```

## Step 8: Unmount and Boot

Unmount the boot partition:

```bash
sudo umount /mnt/boot
```

Remove the USB-C cable, ensure the boot mode jumper is set correctly (boot from eMMC), and power on the CM4.

## Step 9: First Boot

Find the CM4 on your network:

```bash
nmap -sn 192.168.1.0/24 | grep -i raspberry
```

Or check your router's DHCP client list.

SSH into the device:

```bash
ssh your_username@<IP_ADDRESS>
```

## Next Steps

After successful first boot, proceed with the OPODmini setup scripts:

1. Run Stage 1 setup: `sudo ./scripts/setup.sh`
2. Run Stage 2 setup: `sudo ./scripts/setup-continue.sh`

See the main README for detailed deployment instructions.
