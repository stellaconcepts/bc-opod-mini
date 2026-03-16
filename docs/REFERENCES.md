# Documentation References

This file lists all documentation resources for the OPODmini project.

## Online Documentation (URLs)

### Satellite Communication

| Resource | URL | Description |
|----------|-----|-------------|
| RockBLOCK 9704 Documentation | https://docs.groundcontrol.com/iot/rockblock-9704 | Main documentation hub - specifications, hardware, installation, examples |
| RockBLOCK 9704 Python Library | https://pypi.org/project/rockblock9704/ | Official Ground Control library for Iridium satellite communication. Supports sending/receiving binary messages, signal monitoring, and Cloudloop API integration. |
| RockBLOCK 9704 C API Reference | https://rock7.github.io/RockBLOCK-9704/rockblock__9704_8h.html | Full C function reference - rbBegin(), rbSendMessage(), rbReceiveMessage(), rbGetSignal(), etc. |
| Cloudloop Portal | https://cloudloop.com/ | Ground Control's portal for managing RockBLOCK devices and message routing |

### Hardware

| Resource | URL | Description |
|----------|-----|-------------|
| Seeed reComputer R1000 Wiki | https://wiki.seeedstudio.com/recomputer_r/ | Carrier board documentation, GPIO pinout, interfaces |
| Raspberry Pi CM4 Datasheet | https://www.raspberrypi.com/documentation/computers/compute-module.html | CM4 specifications and configuration |
| Quectel EC25 Product Page | https://www.quectel.com/product/lte-ec25-series | 4G LTE modem specifications |

### Software

| Resource | URL | Description |
|----------|-----|-------------|
| libgpiod Documentation | https://libgpiod.readthedocs.io/ | GPIO daemon library (gpiod v2) |
| Docker Compose Reference | https://docs.docker.com/compose/ | Container orchestration |
| Node-RED Documentation | https://nodered.org/docs/ | Flow-based automation platform |
| Tailscale Documentation | https://tailscale.com/kb/ | VPN mesh network |

---

## Local Documentation (PDFs)

PDFs stored in the `documents/` folder (requires authentication to download from source).

| Filename | Description |
|----------|-------------|
| *Add PDFs as they are downloaded* | |

### How to add new PDFs

1. Download the PDF from the vendor portal
2. Save to `documents/` folder with a descriptive filename
3. Add an entry to this table with the filename and description

---

## Notes for Claude

- **Online URLs**: Can be fetched using `WebFetch` tool when more detail is needed
- **Local PDFs**: Can be read directly using `Read` tool

### RockBLOCK 9704 Quick Reference

**Python Library** (rockblock9704):
```python
from rockblock9704 import RockBlock9704
rb = RockBlock9704()
rb.begin("/dev/ttyUSB0")      # Connect via serial
rb.send_message(b"data")       # Send binary message
msg = rb.receive_message()     # Receive message
signal = rb.get_signal_strength()  # 0-5 bars
```

**Key C API Functions**:
| Function | Description |
|----------|-------------|
| `rbBegin(port)` | Initialize serial connection |
| `rbSendMessage(data, len, timeout)` | Send message (default topic 244) |
| `rbSendMessageCloudloop(topic, data, len, timeout)` | Send on Cloudloop topic |
| `rbReceiveMessage(buffer)` | Receive incoming message |
| `rbGetSignal()` | Get signal strength (0-5) |
| `rbGetImei()` | Get device IMEI |
| `rbGetBoardTemp()` | Get board temperature |
| `rbPoll()` | Non-blocking poll for async operations |
