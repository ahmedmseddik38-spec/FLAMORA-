import asyncio
import json
import uuid
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.fire_logic import process_sensor_telemetry
from app.models import Apartment, EmergencyContact, FireEvent, Robot, Room, Sensor, User, utcnow
from app.schemas import SensorTelemetryIn, SensorThresholdConfig
from app.security import generate_device_credentials
from app.websocket_manager import ws_manager

ROBOT_SEQUENCE = [
    ("COMMAND_RECEIVED", "Activation command acknowledged by robot"),
    ("ROBOT_ACTIVATED", "Robot safety systems initialized"),
    ("MOVING", "Navigating toward target room"),
    ("ARRIVED", "Arrived at target room entrance"),
    ("EXTINGUISHING", "Extinguishing active fire source"),
    ("COMPLETED", "Extinguishing task completed"),
]


async def ensure_demo_prototype_setup(db: AsyncSession, user: User) -> tuple[Apartment, Room, Sensor, Robot]:
    """
    Creates the initial single-apartment/single-room/single-sensor/single-robot prototype
    for DEMO MODE testing if the user has no apartments yet.
    """
    apt_res = await db.execute(select(Apartment).where(Apartment.owner_id == user.id))
    apt = apt_res.scalars().first()
    if not apt:
        apt = Apartment(
            owner_id=user.id,
            name="شقة النموذج الأولي 101 / Prototype Apt 101",
            building_name="برج النخيل / Al-Nakheel Tower",
            address="شارع التحرير / Tahrir St.",
            city="القاهرة / Cairo",
            apartment_number="101",
            floor_number="1",
        )
        db.add(apt)
        await db.flush()

    room_res = await db.execute(select(Room).where(Room.apartment_id == apt.id))
    existing_rooms = list(room_res.scalars().all())
    if not existing_rooms:
        demo_rooms = [
            ("ROOM_001", "Room 1 / غرفة 1", 0.28, 0.32),
            ("ROOM_002", "Room 2 / غرفة 2", 0.68, 0.32),
            ("ROOM_003", "Room 3 / غرفة 3", 0.28, 0.68),
            ("ROOM_004", "Room 4 / غرفة 4", 0.68, 0.68),
        ]
        for code, rname, mx, my in demo_rooms:
            r = Room(
                apartment_id=apt.id,
                room_code=code,
                name=rname,
                marker_x=mx,
                marker_y=my,
                marker_page=1,
            )
            db.add(r)
            existing_rooms.append(r)
        await db.flush()
    room = existing_rooms[0]

    sensor_res = await db.execute(select(Sensor).where(Sensor.apartment_id == apt.id))
    existing_sensors = list(sensor_res.scalars().all())
    if not existing_sensors:
        demo_cfg = SensorThresholdConfig(
            smoke_warning=250.0,
            smoke_fire=450.0,
            smoke_severe=800.0,
            temp_warning_c=45.0,
            temp_fire_c=58.0,
            temp_severe_c=75.0,
            co_warning_ppm=50.0,
            smoke_fault_min=0.0,
            smoke_fault_max=4095.0,
            temp_fault_min_c=-20.0,
            temp_fault_max_c=150.0,
            confirmation_readings_required=3,
        )
        for idx, r in enumerate(existing_rooms, start=1):
            _, cred_hash, hmac_secret = generate_device_credentials()
            s = Sensor(
                apartment_id=apt.id,
                room_id=r.id,
                device_code=f"SENSOR_{apt.id[:6].upper()}_{idx:03d}",
                hardware_model="DEMO_SIMULATED_MULTI_SENSOR",
                credential_hash=cred_hash,
                hmac_secret=hmac_secret,
                connection_status="ONLINE",
                detection_status="NORMAL",
                supports_co=True,
                is_simulated=True,
                config_json=demo_cfg.model_dump_json(),
            )
            db.add(s)
            existing_sensors.append(s)
        await db.flush()
    sensor = existing_sensors[0]

    robot_res = await db.execute(select(Robot).where(Robot.apartment_id == apt.id))
    robot = robot_res.scalars().first()
    if not robot:
        _, r_hash, r_hmac = generate_device_credentials()
        robot = Robot(
            apartment_id=apt.id,
            device_code=f"ROBOT_{apt.id[:6].upper()}_001",
            credential_hash=r_hash,
            hmac_secret=r_hmac,
            local_ip="192.168.1.50",
            connection_status="ONLINE",
            operational_status="IDLE",
            is_simulated=True,
        )
        db.add(robot)
        await db.flush()

    contact_res = await db.execute(select(EmergencyContact).where(EmergencyContact.user_id == user.id))
    if not contact_res.scalars().first():
        db.add(
            EmergencyContact(
                user_id=user.id,
                apartment_id=apt.id,
                name="جهة طوارئ تجريبية / Demo Contact",
                relationship="Family",
                phone="+201000000000",
                priority=1,
            )
        )

    await db.commit()
    return apt, room, sensor, robot


async def run_simulation_scenario(
    db: AsyncSession,
    user: User,
    scenario: str,
    apartment_id: str | None = None,
    room_id: str | None = None,
) -> dict:
    apt: Apartment | None = None
    if apartment_id:
        apt = await db.get(Apartment, apartment_id)
    if not apt:
        apt, room, sensor, robot = await ensure_demo_prototype_setup(db, user)
    else:
        room_q = select(Room).where(Room.apartment_id == apt.id)
        if room_id:
            room_q = room_q.where(Room.id == room_id)
        room = (await db.execute(room_q)).scalars().first()
        sensor = (await db.execute(select(Sensor).where(Sensor.apartment_id == apt.id))).scalars().first()
        robot = (await db.execute(select(Robot).where(Robot.apartment_id == apt.id))).scalars().first()
        if not room or not sensor or not robot:
            apt, room, sensor, robot = await ensure_demo_prototype_setup(db, user)

    # Ensure sensor has demo thresholds if newly provisioned with empty config
    cfg = json.loads(sensor.config_json or "{}")
    if not cfg or cfg.get("smoke_fire") is None:
        sensor.config_json = SensorThresholdConfig(
            smoke_warning=250.0,
            smoke_fire=450.0,
            smoke_severe=800.0,
            temp_warning_c=45.0,
            temp_fire_c=58.0,
            temp_severe_c=75.0,
            co_warning_ppm=50.0,
            confirmation_readings_required=3,
        ).model_dump_json()
        await db.commit()

    results = []
    if scenario == "NORMAL_READING":
        res = await process_sensor_telemetry(
            db,
            sensor,
            SensorTelemetryIn(
                message_id=f"sim-{uuid.uuid4()}",
                device_code=sensor.device_code,
                apartment_id=apt.id,
                room_id=room.id,
                smoke_value=85.0,
                temperature_value=24.5,
                co_value=4.0,
                is_simulated=True,
            ),
        )
        results.append(res)
    elif scenario == "WARNING_READING":
        res = await process_sensor_telemetry(
            db,
            sensor,
            SensorTelemetryIn(
                message_id=f"sim-{uuid.uuid4()}",
                device_code=sensor.device_code,
                apartment_id=apt.id,
                room_id=room.id,
                smoke_value=310.0,
                temperature_value=48.0,
                co_value=55.0,
                is_simulated=True,
            ),
        )
        results.append(res)
    elif scenario == "CONFIRM_FIRE":
        for i in range(3):
            res = await process_sensor_telemetry(
                db,
                sensor,
                SensorTelemetryIn(
                    message_id=f"sim-fire-{i}-{uuid.uuid4()}",
                    device_code=sensor.device_code,
                    apartment_id=apt.id,
                    room_id=room.id,
                    smoke_value=520.0 + i * 25.0,
                    temperature_value=62.0 + i * 2.0,
                    co_value=80.0,
                    local_robot_activated=(i == 2),
                    is_simulated=True,
                ),
            )
            results.append(res)
    elif scenario == "SEVERE_FIRE":
        res = await process_sensor_telemetry(
            db,
            sensor,
            SensorTelemetryIn(
                message_id=f"sim-severe-{uuid.uuid4()}",
                device_code=sensor.device_code,
                apartment_id=apt.id,
                room_id=room.id,
                smoke_value=920.0,
                temperature_value=84.0,
                co_value=140.0,
                local_robot_activated=True,
                is_simulated=True,
            ),
        )
        results.append(res)
    elif scenario == "CLEAR_FIRE":
        res = await process_sensor_telemetry(
            db,
            sensor,
            SensorTelemetryIn(
                message_id=f"sim-clear-{uuid.uuid4()}",
                device_code=sensor.device_code,
                apartment_id=apt.id,
                room_id=room.id,
                smoke_value=65.0,
                temperature_value=23.0,
                co_value=2.0,
                is_simulated=True,
            ),
        )
        active_ev_res = await db.execute(
            select(FireEvent).where(
                FireEvent.apartment_id == apt.id,
                FireEvent.status.in_(["ACTIVE", "ESCALATED"]),
            )
        )
        for ev in active_ev_res.scalars().all():
            ev.status = "RESOLVED"
            ev.resolved_at = utcnow()
            ev.notes = "Simulated fire cleared after readings returned to normal"
        robot.operational_status = "IDLE"
        robot.current_task = None
        robot.current_event_id = None
        await db.commit()
        results.append(res)
    elif scenario == "ROBOT_SEQUENCE":
        for status_name, task_desc in ROBOT_SEQUENCE:
            robot.connection_status = "ONLINE"
            robot.operational_status = status_name
            robot.current_task = task_desc
            robot.last_communication_at = utcnow()
            robot.is_simulated = True
            await db.commit()
            await ws_manager.send_to_user(
                user.id,
                "robot_update",
                {
                    "robot_id": robot.id,
                    "device_code": robot.device_code,
                    "apartment_id": apt.id,
                    "connection_status": robot.connection_status,
                    "operational_status": robot.operational_status,
                    "current_task": robot.current_task,
                    "is_simulated": True,
                },
            )
            results.append({"status": status_name, "task": task_desc})
            await asyncio.sleep(0.25)

    return {"mode": "DEMO", "scenario": scenario, "apartment_id": apt.id, "steps": results}
