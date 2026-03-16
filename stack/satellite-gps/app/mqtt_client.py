"""MQTT client for communication with Node-RED Aedes broker."""

import json
import threading
from typing import Callable, Optional

import paho.mqtt.client as mqtt
import structlog

from .config import config

logger = structlog.get_logger()


class MQTTClient:
    """MQTT client connecting to Node-RED Aedes broker."""

    # MQTT Topics
    TOPIC_GPS = "opod/gps"
    TOPIC_SATELLITE_STATUS = "opod/satellite/status"
    TOPIC_SATELLITE_TX = "opod/satellite/tx"
    TOPIC_SATELLITE_TRIGGER = "opod/satellite/trigger"
    TOPIC_SATELLITE_RX = "opod/satellite/rx"
    TOPIC_COMMAND_ACK = "opod/command/ack"

    def __init__(self):
        """Initialize MQTT client."""
        self.client = mqtt.Client(
            client_id=config.mqtt_client_id,
            protocol=mqtt.MQTTv5,
        )
        self.client.on_connect = self._on_connect
        self.client.on_disconnect = self._on_disconnect
        self.client.on_message = self._on_message

        self._connected = threading.Event()
        self._message_handlers: dict[str, Callable] = {}
        self._pending_telemetry: Optional[dict] = None
        self._trigger_callback: Optional[Callable] = None

    def connect(self) -> bool:
        """Connect to MQTT broker."""
        try:
            logger.info(
                "Connecting to MQTT broker",
                broker=config.mqtt_broker,
                port=config.mqtt_port,
            )
            self.client.connect(config.mqtt_broker, config.mqtt_port, keepalive=60)
            self.client.loop_start()

            # Wait for connection
            if self._connected.wait(timeout=10):
                return True
            logger.error("MQTT connection timeout")
            return False
        except Exception as e:
            logger.error("MQTT connection failed", error=str(e))
            return False

    def disconnect(self):
        """Disconnect from MQTT broker."""
        self.client.loop_stop()
        self.client.disconnect()
        logger.info("Disconnected from MQTT broker")

    def _on_connect(self, client, userdata, flags, reason_code, properties):
        """Handle successful connection."""
        if reason_code == 0:
            logger.info("Connected to MQTT broker")
            self._connected.set()

            # Subscribe to topics we need to receive
            self.client.subscribe(self.TOPIC_SATELLITE_TX)
            self.client.subscribe(self.TOPIC_SATELLITE_TRIGGER)
            self.client.subscribe(self.TOPIC_COMMAND_ACK)
            logger.info("Subscribed to MQTT topics")
        else:
            logger.error("MQTT connection failed", reason_code=reason_code)

    def _on_disconnect(self, client, userdata, flags, reason_code, properties):
        """Handle disconnection."""
        self._connected.clear()
        logger.warning("Disconnected from MQTT broker", reason_code=reason_code)

    def _on_message(self, client, userdata, msg):
        """Handle incoming messages."""
        try:
            payload = json.loads(msg.payload.decode())
            logger.debug("Received MQTT message", topic=msg.topic, payload=payload)

            if msg.topic == self.TOPIC_SATELLITE_TX:
                # Store telemetry for next satellite transmission
                self._pending_telemetry = payload
                logger.info("Telemetry queued for satellite transmission")

            elif msg.topic == self.TOPIC_SATELLITE_TRIGGER:
                # Trigger immediate satellite transmission
                if self._trigger_callback:
                    self._trigger_callback()
                logger.info("Satellite transmission triggered")

            elif msg.topic == self.TOPIC_COMMAND_ACK:
                # Command acknowledgment from Node-RED
                logger.info("Command acknowledged", payload=payload)

            # Call any registered handler
            if msg.topic in self._message_handlers:
                self._message_handlers[msg.topic](payload)

        except json.JSONDecodeError as e:
            logger.error("Invalid JSON in MQTT message", error=str(e))
        except Exception as e:
            logger.error("Error processing MQTT message", error=str(e))

    def register_handler(self, topic: str, handler: Callable):
        """Register a message handler for a topic."""
        self._message_handlers[topic] = handler

    def set_trigger_callback(self, callback: Callable):
        """Set callback for satellite trigger events."""
        self._trigger_callback = callback

    def publish_gps(self, lat: float, lon: float, alt: float, fix: bool):
        """Publish GPS coordinates."""
        payload = {
            "lat": lat,
            "lon": lon,
            "alt": alt,
            "fix": fix,
        }
        self._publish(self.TOPIC_GPS, payload)

    def publish_status(self, signal: int, last_tx: int, state: str):
        """Publish satellite service status."""
        payload = {
            "signal": signal,
            "last_tx": last_tx,
            "state": state,
        }
        self._publish(self.TOPIC_SATELLITE_STATUS, payload)

    def publish_command(self, cmd: str, cmd_id: str):
        """Publish incoming satellite command to Node-RED."""
        payload = {
            "cmd": cmd,
            "id": cmd_id,
        }
        self._publish(self.TOPIC_SATELLITE_RX, payload)

    def get_pending_telemetry(self) -> Optional[dict]:
        """Get and clear pending telemetry data."""
        telemetry = self._pending_telemetry
        self._pending_telemetry = None
        return telemetry

    def _publish(self, topic: str, payload: dict):
        """Publish a JSON message to a topic."""
        try:
            self.client.publish(topic, json.dumps(payload), qos=1)
            logger.debug("Published MQTT message", topic=topic)
        except Exception as e:
            logger.error("Failed to publish MQTT message", topic=topic, error=str(e))
