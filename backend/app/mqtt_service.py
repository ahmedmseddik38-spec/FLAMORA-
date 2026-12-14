import asyncio
import json
import logging
import ssl
from typing import Any

import paho.mqtt.client as mqtt
from sqlalchemy import select

from app.config import settings
from app.database import AsyncSessionLocal
from app.fire_logic import process_sensor_telemetry
from app.models import Apartment, DeviceLog, Robot, RobotCommand, Sensor, utcnow
from app.schemas import RobotStatusIn, SensorTelemetryIn
from app.security import verify_hmac_signature
from app.websocket_manager import ws_manager

logger = logging.getLogger("flamora.mqtt")


class MqttBridgeService:
    def __init__(self) -> None:
        self._client: mqtt.Client | None = None
        self._loop: asyncio.AbstractEventLoop | None = None

    def start(self, loop: asyncio.AbstractEventLoop) -> None:
        if not settings.MQTT_ENABLED:
            logger.info("MQTT bridge disabled (MQTT_ENABLED=false).")
            return
        self._loop = loop
        client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id="flamora_backend_srv")
        if settings.MQTT_USERNAME:
            client.username_pw_set(settings.MQTT_USERNAME, settings.MQTT_PASSWORD)
        if settings.MQTT_USE_TLS:
            try:
                client.tls_set(ca_certs=settings.MQTT_CA_CERT_PATH, tls_version=ssl.PROTOCOL_TLS_CLIENT)
            except Exception as exc:
                logger.warning("Failed to configure TLS CA cert (%s): %s", settings.MQTT_CA_CERT_PATH, exc)
        client.reconnect_delay_set(min_delay=1, max_delay=30)
        client.on_connect = self._on_connect
        client.on_message = self._on_message
        client.on_disconnect = self._on_disconnect
        client.connect_async(settings.MQTT_BROKER_HOST, settings.MQTT_BROKER_PORT, keepalive=60)
        client.loop_start()
        self._client = client
        logger.info("MQTT bridge connecting to %s:%s", settings.MQTT_BROKER_HOST, settings.MQTT_BROKER_PORT)

    def stop(self) -> None:
        if self._client:
            self._client.loop_stop()
            self._client.disconnect()
            self._client = None

    def publish(self, topic: str, payload: str, qos: int = 1) -> None:
        if self._client and self._client.is_connected():
            self._client.publish(topic, payload, qos=qos)
        else:
            logger.warning("MQTT publish skipped (not connected): topic=%s", topic)

    def _on_connect(self, client: mqtt.Client, userdata: Any, flags: Any, reason_code: Any, properties: Any = None) -> None:
        logger.info("MQTT connected (reason=%s). Subscribing to FLAMORA topics...", reason_code)
        client.subscribe("flamora/apartments/+/rooms/+/sensors/+/telemetry", qos=1)
        client.subscribe("flamora/apartments/+/rooms/+/events", qos=1)
        client.subscribe("flamora/apartments/+/robot/status", qos=1)

    def _on_disconnect(self, client: mqtt.Client, userdata: Any, flags: Any, reason_code: Any, properties: Any = None) -> None:
        logger.warning("MQTT disconnected (reason=%s); automatic reconnect active.", reason_code)

    def _on_message(self, client: mqtt.Client, userdata: Any, msg: mqtt.MQTTMessage) -> None:
        if not self._loop:
            return
        try:
            raw = msg.payload.decode("utf-8")
            data = json.loads(raw)
        except Exception as exc:
            logger.warning("Invalid MQTT JSON on %s: %s", msg.topic, exc)
            return
        asyncio.run_coroutine_threadsafe(self._handle_message(msg.topic, data), self._loop)

    async def _handle_message(self, topic: str, data: dict) -> None:
        parts = topic.split("/")
        # Expected: flamora/apartments/{apt}/...
        if len(parts) < 5 or parts[0] != "flamora" or parts[1] != "apartments":
            return
        topic_apt_id = parts[2]

        async with AsyncSessionLocal() as db:
            if len(parts) == 8 and parts[3] == "rooms" and parts[5] == "sensors" and parts[7] in ("telemetry", "events"):
                await self._handle_sensor_message(db, topic_apt_id, data)
            elif len(parts) == 6 and parts[3] == "rooms" and parts[5] == "events":
                await self._handle_sensor_message(db, topic_apt_id, data)
            elif len(parts) == 5 and parts[3] == "robot" and parts[4] == "status":
                await self._handle_robot_status(db, topic_apt_id, data)

    async def _handle_sensor_message(self, db, topic_apt_id: str, data: dict) -> None:
        try:
            sig = data.pop("signature", None)
            payload = SensorTelemetryIn(**data)
        except Exception as exc:
            logger.warning("Invalid sensor payload: %s", exc)
            return
        if payload.apartment_id != topic_apt_id:
            logger.warning("Topic/payload apartment mismatch: %s != %s", topic_apt_id, payload.apartment_id)
            return

        res = await db.execute(select(Sensor).where(Sensor.device_code == payload.device_code))
        sensor = res.scalar_one_or_none()
        if not sensor or sensor.apartment_id != topic_apt_id:
            logger.warning("Unauthorized or unknown sensor %s for apartment %s", payload.device_code, topic_apt_id)
            return

        if sig:
            canonical = f"{payload.device_code}|{payload.apartment_id}|{payload.message_id}"
            if not verify_hmac_signature(sensor.hmac_secret, canonical, sig):
                logger.warning("Invalid HMAC signature from sensor %s", payload.device_code)
                return

        await process_sensor_telemetry(db, sensor, payload, mqtt_publisher=self)

    async def _handle_robot_status(self, db, topic_apt_id: str, data: dict) -> None:
        try:
            sig = data.pop("signature", None)
            payload = RobotStatusIn(**data)
        except Exception as exc:
            logger.warning("Invalid robot status payload: %s", exc)
            return
        if payload.apartment_id != topic_apt_id:
            return

        res = await db.execute(select(Robot).where(Robot.device_code == payload.device_code))
        robot = res.scalar_one_or_none()
        if not robot or robot.apartment_id != topic_apt_id:
            return

        if sig:
            canonical = f"{payload.device_code}|{payload.apartment_id}|{payload.message_id}"
            if not verify_hmac_signature(robot.hmac_secret, canonical, sig):
                logger.warning("Invalid HMAC signature from robot %s", payload.device_code)
                return

        # Duplicate check
        dup = await db.execute(
            select(DeviceLog).where(
                DeviceLog.device_id == robot.device_code,
                DeviceLog.message_id == payload.message_id,
            )
        )
        if dup.scalar_one_or_none():
            return

        now = utcnow()
        robot.connection_status = "OFFLINE" if payload.status == "OFFLINE" else "ONLINE"
        robot.operational_status = payload.status
        robot.current_task = payload.task_description
        robot.current_event_id = payload.event_code
        robot.last_communication_at = now
        robot.is_simulated = payload.is_simulated

        if payload.event_code and payload.status == "COMMAND_RECEIVED":
            cmd_res = await db.execute(
                select(RobotCommand)
                .where(RobotCommand.robot_id == robot.id)
                .order_by(RobotCommand.created_at.desc())
            )
            cmd = cmd_res.scalars().first()
            if cmd:
                cmd.status = "COMMAND_RECEIVED"
                cmd.acknowledged_at = now

        db.add(
            DeviceLog(
                apartment_id=robot.apartment_id,
                device_type="ROBOT",
                device_id=robot.device_code,
                event_type=payload.status,
                message_id=payload.message_id,
                payload_json=payload.model_dump_json(),
            )
        )
        await db.commit()

        apt = await db.get(Apartment, robot.apartment_id)
        if apt:
            await ws_manager.send_to_user(
                apt.owner_id,
                "robot_update",
                {
                    "robot_id": robot.id,
                    "device_code": robot.device_code,
                    "apartment_id": robot.apartment_id,
                    "connection_status": robot.connection_status,
                    "operational_status": robot.operational_status,
                    "current_task": robot.current_task,
                    "current_event_id": robot.current_event_id,
                    "last_communication_at": now.isoformat(),
                    "is_simulated": robot.is_simulated,
                },
            )


mqtt_service = MqttBridgeService()
