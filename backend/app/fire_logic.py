import json
import logging
from datetime import timedelta

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import settings
from app.models import (
    Apartment,
    DeviceLog,
    FireEvent,
    Robot,
    RobotCommand,
    Room,
    Sensor,
    SensorReading,
    User,
    utcnow,
)
from app.notification_service import dispatch_bilingual_notification
from app.schemas import SensorTelemetryIn, SensorThresholdConfig
from app.websocket_manager import ws_manager

logger = logging.getLogger("flamora.fire_logic")


def parse_sensor_config(sensor: Sensor) -> SensorThresholdConfig:
    try:
        data = json.loads(sensor.config_json or "{}")
        return SensorThresholdConfig(**data)
    except Exception:
        return SensorThresholdConfig()


def evaluate_reading(
    smoke: float | None,
    temp: float | None,
    co: float | None,
    sensor_fault_flag: bool,
    cfg: SensorThresholdConfig,
) -> tuple[str, bool, str]:
    """
    Evaluate raw calibrated readings against per-device configurable thresholds.

    Returns: (evaluated_status, is_severe, reason)
    - Never uses hardcoded universal smoke/temp/CO constants.
    - CO alone NEVER confirms a fire; it only triggers WARNING.
    - Severe thresholds trigger immediate emergency without waiting 3 readings.
    """
    if sensor_fault_flag:
        return "SENSOR_ERROR", False, "Device reported hardware sensor fault"

    if smoke is not None:
        if (cfg.smoke_fault_min is not None and smoke < cfg.smoke_fault_min) or (
            cfg.smoke_fault_max is not None and smoke > cfg.smoke_fault_max
        ):
            return "SENSOR_ERROR", False, "Smoke reading outside valid hardware bounds"

    if temp is not None:
        if (cfg.temp_fault_min_c is not None and temp < cfg.temp_fault_min_c) or (
            cfg.temp_fault_max_c is not None and temp > cfg.temp_fault_max_c
        ):
            return "SENSOR_ERROR", False, "Temperature reading outside valid hardware bounds"

    # Apply calibration offsets
    cal_smoke = (smoke + cfg.smoke_calibration_offset) if smoke is not None else None
    cal_temp = (temp + cfg.temp_calibration_offset_c) if temp is not None else None
    cal_co = (co + cfg.co_calibration_offset_ppm) if co is not None else None

    # Immediate severe indicators (do not wait for 3 consecutive readings)
    severe_smoke = cfg.smoke_severe is not None and cal_smoke is not None and cal_smoke >= cfg.smoke_severe
    severe_temp = cfg.temp_severe_c is not None and cal_temp is not None and cal_temp >= cfg.temp_severe_c
    if severe_smoke or severe_temp:
        return "SEVERE", True, "Severe fire indicator exceeded immediate threshold"

    # Standard fire confirmation indicators (smoke or temperature; CO alone never confirms fire)
    fire_smoke = cfg.smoke_fire is not None and cal_smoke is not None and cal_smoke >= cfg.smoke_fire
    fire_temp = cfg.temp_fire_c is not None and cal_temp is not None and cal_temp >= cfg.temp_fire_c
    if fire_smoke or fire_temp:
        return "ABNORMAL", False, "Fire threshold met; awaiting/counting consecutive confirmation"

    # Early warning indicators (including CO alone, which never confirms fire by itself)
    warn_smoke = cfg.smoke_warning is not None and cal_smoke is not None and cal_smoke >= cfg.smoke_warning
    warn_temp = cfg.temp_warning_c is not None and cal_temp is not None and cal_temp >= cfg.temp_warning_c
    warn_co = cfg.co_warning_ppm is not None and cal_co is not None and cal_co >= cfg.co_warning_ppm
    if warn_smoke or warn_temp or warn_co:
        reason = "CO elevated (auxiliary warning only)" if warn_co and not (warn_smoke or warn_temp) else "Early warning threshold exceeded"
        return "WARNING", False, reason

    return "NORMAL", False, "Readings within configured normal range"


async def process_sensor_telemetry(
    db: AsyncSession,
    sensor: Sensor,
    payload: SensorTelemetryIn,
    mqtt_publisher=None,
) -> dict:
    """
    Processes incoming telemetry/event from an ESP32 sensor unit with duplicate protection,
    3-consecutive-reading confirmation, immediate severe trigger, robot activation, and
    90-second persistent escalation scheduling.
    """
    # Duplicate message protection
    dup = await db.execute(
        select(DeviceLog).where(
            DeviceLog.device_id == sensor.device_code,
            DeviceLog.message_id == payload.message_id,
        )
    )
    if dup.scalar_one_or_none():
        return {"status": "duplicate_ignored", "message_id": payload.message_id}

    now = utcnow()
    cfg = parse_sensor_config(sensor)
    evaluated, is_severe, reason = evaluate_reading(
        smoke=payload.smoke_value,
        temp=payload.temperature_value,
        co=payload.co_value,
        sensor_fault_flag=payload.sensor_fault,
        cfg=cfg,
    )

    sensor.connection_status = "ONLINE"
    sensor.last_communication_at = now
    sensor.last_smoke_reading = payload.smoke_value
    sensor.last_temp_reading = payload.temperature_value
    sensor.last_co_reading = payload.co_value
    sensor.is_simulated = payload.is_simulated

    required = cfg.confirmation_readings_required
    triggered_event: FireEvent | None = None
    immediate_warning_sent = False

    if evaluated == "SENSOR_ERROR":
        sensor.detection_status = "SENSOR ERROR"
    elif evaluated == "SEVERE":
        sensor.consecutive_abnormal_count = required
        sensor.detection_status = "FIRE ALERT"
        triggered_event = await _ensure_active_fire_event(
            db, sensor, payload, severity="SEVERE", reason=reason, immediate_escalate=True, mqtt_publisher=mqtt_publisher
        )
    elif evaluated == "ABNORMAL":
        sensor.consecutive_abnormal_count += 1
        if sensor.consecutive_abnormal_count >= required:
            sensor.detection_status = "FIRE ALERT"
            triggered_event = await _ensure_active_fire_event(
                db,
                sensor,
                payload,
                severity="CONFIRMED",
                reason=f"Confirmed after {sensor.consecutive_abnormal_count} consecutive qualifying readings",
                immediate_escalate=False,
                mqtt_publisher=mqtt_publisher,
            )
        else:
            sensor.detection_status = "WARNING"
            # Initial warning does not wait for 3 readings
            if sensor.consecutive_abnormal_count == 1:
                immediate_warning_sent = True
                await _send_warning_notification(db, sensor, payload, reason)
    elif evaluated == "WARNING":
        sensor.consecutive_abnormal_count = 0
        sensor.detection_status = "WARNING"
        immediate_warning_sent = True
        await _send_warning_notification(db, sensor, payload, reason)
    else:
        # NORMAL reading resets consecutive counter
        sensor.consecutive_abnormal_count = 0
        sensor.detection_status = "NORMAL"

    reading = SensorReading(
        sensor_id=sensor.id,
        apartment_id=sensor.apartment_id,
        room_id=sensor.room_id,
        smoke_value=payload.smoke_value,
        temperature_value=payload.temperature_value,
        co_value=payload.co_value,
        evaluated_status=sensor.detection_status,
        consecutive_count=sensor.consecutive_abnormal_count,
        is_simulated=payload.is_simulated,
        recorded_at=now,
    )
    db.add(reading)

    db.add(
        DeviceLog(
            apartment_id=sensor.apartment_id,
            device_type="SENSOR",
            device_id=sensor.device_code,
            event_type=evaluated,
            message_id=payload.message_id,
            payload_json=payload.model_dump_json(),
        )
    )
    await db.commit()

    apt = await db.get(Apartment, sensor.apartment_id)
    if apt:
        await ws_manager.send_to_user(
            apt.owner_id,
            "sensor_update",
            {
                "sensor_id": sensor.id,
                "device_code": sensor.device_code,
                "apartment_id": sensor.apartment_id,
                "room_id": sensor.room_id,
                "connection_status": sensor.connection_status,
                "detection_status": sensor.detection_status,
                "smoke": sensor.last_smoke_reading,
                "temperature": sensor.last_temp_reading,
                "co": sensor.last_co_reading,
                "consecutive_count": sensor.consecutive_abnormal_count,
                "is_simulated": sensor.is_simulated,
            },
        )

    return {
        "status": "processed",
        "detection_status": sensor.detection_status,
        "consecutive_count": sensor.consecutive_abnormal_count,
        "immediate_warning": immediate_warning_sent,
        "event_id": triggered_event.id if triggered_event else None,
        "is_severe": is_severe,
    }


async def _send_warning_notification(
    db: AsyncSession,
    sensor: Sensor,
    payload: SensorTelemetryIn,
    reason: str,
) -> None:
    apt = await db.get(Apartment, sensor.apartment_id)
    if not apt:
        return
    owner = await db.get(User, apt.owner_id)
    if not owner:
        return
    room = await db.get(Room, sensor.room_id) if sensor.room_id else None
    room_label = room.name if room else "Unassigned Room"
    await dispatch_bilingual_notification(
        db=db,
        user=owner,
        apartment=apt,
        event=None,
        title_ar="FLAMORA — تحذير مبكر",
        title_en="FLAMORA — Early Warning",
        body_ar=f"تم رصد قراءة غير طبيعية في {apt.name} ({room_label}): {reason}.",
        body_en=f"Abnormal reading detected in {apt.name} ({room_label}): {reason}.",
        severity="WARNING",
        is_simulated=payload.is_simulated,
    )


async def _ensure_active_fire_event(
    db: AsyncSession,
    sensor: Sensor,
    payload: SensorTelemetryIn,
    severity: str,
    reason: str,
    immediate_escalate: bool,
    mqtt_publisher=None,
) -> FireEvent:
    existing_res = await db.execute(
        select(FireEvent).where(
            FireEvent.apartment_id == sensor.apartment_id,
            FireEvent.room_id == sensor.room_id,
            FireEvent.status.in_(["ACTIVE", "ESCALATED"]),
        )
    )
    existing = existing_res.scalar_one_or_none()
    if existing:
        if payload.local_robot_activated and existing.notes is None:
            existing.notes = "Local sensor-to-robot activation reported"
        return existing

    now = utcnow()
    event_code = payload.event_code or f"FIRE_{now.strftime('%Y%m%d%H%M%S')}_{sensor.device_code}"
    due_at = now if immediate_escalate else now + timedelta(seconds=settings.ESCALATION_SECONDS)

    event = FireEvent(
        event_code=event_code,
        apartment_id=sensor.apartment_id,
        room_id=sensor.room_id,
        sensor_id=sensor.id,
        severity=severity,
        status="ACTIVE",
        trigger_reason=reason,
        smoke_at_trigger=payload.smoke_value,
        temp_at_trigger=payload.temperature_value,
        co_at_trigger=payload.co_value,
        is_simulated=payload.is_simulated,
        detected_at=now,
        escalation_due_at=due_at,
        notes="Local sensor-to-robot activation confirmed" if payload.local_robot_activated else None,
    )
    db.add(event)
    await db.flush()

    apt = await db.get(Apartment, sensor.apartment_id)
    room = await db.get(Room, sensor.room_id) if sensor.room_id else None
    room_name = room.name if room else "Room 1"
    room_code = room.room_code if room else "ROOM_001"

    if apt:
        owner = await db.get(User, apt.owner_id)
        if owner:
            await dispatch_bilingual_notification(
                db=db,
                user=owner,
                apartment=apt,
                event=event,
                title_ar="FLAMORA — تحذير حريق!",
                title_en="FLAMORA — FIRE ALERT!",
                body_ar=(
                    f"تحذير حريق! تم اكتشاف حريق في {room_name} ({apt.name}). "
                    "تم إرسال أمر تفعيل إلى روبوت الإطفاء. إذا استمر الحريق سيتم تصعيد الطوارئ."
                ),
                body_en=(
                    f"FIRE ALERT! Fire detected in {room_name} ({apt.name}). "
                    "Your firefighting robot has received an activation command. "
                    "If the fire remains active, emergency escalation will occur."
                ),
                severity="FIRE_ALERT",
                is_simulated=payload.is_simulated,
            )

        await ws_manager.send_to_user(
            apt.owner_id,
            "fire_event",
            {
                "id": event.id,
                "event_code": event.event_code,
                "apartment_id": event.apartment_id,
                "room_id": event.room_id,
                "status": event.status,
                "severity": event.severity,
                "detected_at": event.detected_at.isoformat(),
                "escalation_due_at": event.escalation_due_at.isoformat() if event.escalation_due_at else None,
                "is_simulated": event.is_simulated,
            },
        )

    # Send cloud MQTT activation command to robot (safe even if local sensor already activated robot)
    robot_res = await db.execute(select(Robot).where(Robot.apartment_id == sensor.apartment_id))
    robot = robot_res.scalar_one_or_none()
    if robot:
        cmd_payload = {
            "command": "ACTIVATE",
            "event_id": event.event_code,
            "apartment_id": sensor.apartment_id,
            "target_room": room_code,
            "target_room_id": sensor.room_id,
            "timestamp": now.isoformat() + "Z",
            "is_simulated": payload.is_simulated,
        }
        cmd = RobotCommand(
            event_id=event.id,
            robot_id=robot.id,
            apartment_id=sensor.apartment_id,
            target_room_id=sensor.room_id,
            command_type="ACTIVATE",
            source_channel="LOCAL_AND_CLOUD" if payload.local_robot_activated else "CLOUD_MQTT",
            status="COMMAND_RECEIVED" if payload.local_robot_activated else "SENT",
            payload_json=json.dumps(cmd_payload),
        )
        db.add(cmd)
        if mqtt_publisher and not payload.is_simulated:
            topic = f"flamora/apartments/{sensor.apartment_id}/robot/commands"
            mqtt_publisher.publish(topic, json.dumps(cmd_payload))

    return event
