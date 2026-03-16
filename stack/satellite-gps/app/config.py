"""Configuration management for satellite-gps service."""

import os
from dataclasses import dataclass


@dataclass
class Config:
    """Service configuration loaded from environment variables."""

    # MQTT settings (Node-RED Aedes broker)
    mqtt_broker: str = "nodered"
    mqtt_port: int = 1883
    mqtt_client_id: str = "satellite-gps-service"

    # GPS settings (EC-25 modem)
    gps_nmea_port: str = "/dev/ttyUSB1"
    gps_at_port: str = "/dev/ttyUSB2"
    gps_baudrate: int = 115200
    gps_timeout: int = 120  # seconds to wait for GPS fix

    # RockBLOCK settings
    rockblock_port: str = "/dev/rockblock"
    rockblock_baudrate: int = 19200
    satellite_tx_timeout: int = 300  # seconds

    # Duty cycle settings
    duty_cycle_minutes: int = 15

    # Logging
    log_level: str = "INFO"

    @classmethod
    def from_env(cls) -> "Config":
        """Load configuration from environment variables."""
        return cls(
            mqtt_broker=os.getenv("MQTT_BROKER", cls.mqtt_broker),
            mqtt_port=int(os.getenv("MQTT_PORT", cls.mqtt_port)),
            mqtt_client_id=os.getenv("MQTT_CLIENT_ID", cls.mqtt_client_id),
            gps_nmea_port=os.getenv("GPS_NMEA_PORT", cls.gps_nmea_port),
            gps_at_port=os.getenv("GPS_AT_PORT", cls.gps_at_port),
            gps_baudrate=int(os.getenv("GPS_BAUDRATE", cls.gps_baudrate)),
            gps_timeout=int(os.getenv("GPS_TIMEOUT", cls.gps_timeout)),
            rockblock_port=os.getenv("ROCKBLOCK_PORT", cls.rockblock_port),
            rockblock_baudrate=int(os.getenv("ROCKBLOCK_BAUDRATE", cls.rockblock_baudrate)),
            satellite_tx_timeout=int(os.getenv("SATELLITE_TX_TIMEOUT", cls.satellite_tx_timeout)),
            duty_cycle_minutes=int(os.getenv("DUTY_CYCLE_MINUTES", cls.duty_cycle_minutes)),
            log_level=os.getenv("LOG_LEVEL", cls.log_level),
        )


# Global config instance
config = Config.from_env()
