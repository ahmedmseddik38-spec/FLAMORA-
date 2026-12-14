from typing import Annotated

from fastapi import APIRouter, Depends, Header, HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.fire_logic import process_sensor_telemetry
from app.models import Apartment, Room, Sensor, User
from app.mqtt_service import mqtt_service
from app.schemas import (
    SensorCreate,
    SensorOut,
    SensorProvisionResponse,
    SensorTelemetryIn,
    SensorUpdate,
)
from app.security import (
    generate_device_credentials,
    get_current_user,
    require_apartment_owner,
    verify_hmac_signature,
)

router = APIRouter(prefix="/api/v1/sensors", tags=["Sensors"])


@router.get("", response_model=list[SensorOut])
async def list_sensors(
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    apartment_id: str | None = None,
):
    if apartment_id:
        await require_apartment_owner(apartment_id, user, db)
        res = await db.execute(select(Sensor).where(Sensor.apartment_id == apartment_id))
    else:
        res = await db.execute(
            select(Sensor).join(Apartment, Sensor.apartment_id == Apartment.id).where(Apartment.owner_id == user.id)
        )
    return [SensorOut.model_validate(s) for s in res.scalars().all()]


@router.post("", response_model=SensorProvisionResponse, status_code=status.HTTP_201_CREATED)
async def register_sensor(
    req: SensorCreate,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await require_apartment_owner(req.apartment_id, user, db)
    dup = await db.execute(select(Sensor).where(Sensor.device_code == req.device_code))
    if dup.scalar_one_or_none():
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="Sensor device_code already registered")

    if req.room_id:
        room_res = await db.execute(
            select(Room).where(Room.id == req.room_id, Room.apartment_id == req.apartment_id)
        )
        if not room_res.scalar_one_or_none():
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Room does not belong to apartment")

    plain_pwd, cred_hash, hmac_secret = generate_device_credentials()
    sensor = Sensor(
        apartment_id=req.apartment_id,
        room_id=req.room_id,
        device_code=req.device_code,
        hardware_model=req.hardware_model,
        credential_hash=cred_hash,
        hmac_secret=hmac_secret,
        supports_co=req.supports_co,
        config_json=req.config.model_dump_json(),
    )
    db.add(sensor)
    await db.commit()
    await db.refresh(sensor)

    return SensorProvisionResponse(
        sensor=SensorOut.model_validate(sensor),
        mqtt_username=sensor.device_code,
        mqtt_password=plain_pwd,
        hmac_secret=hmac_secret,
    )


@router.patch("/{sensor_id}", response_model=SensorOut)
async def update_sensor(
    sensor_id: str,
    req: SensorUpdate,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    sensor = await db.get(Sensor, sensor_id)
    if not sensor:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Sensor not found")
    await require_apartment_owner(sensor.apartment_id, user, db)

    if req.room_id is not None:
        if req.room_id != "":
            room_res = await db.execute(
                select(Room).where(Room.id == req.room_id, Room.apartment_id == sensor.apartment_id)
            )
            if not room_res.scalar_one_or_none():
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid room for apartment")
            sensor.room_id = req.room_id
        else:
            sensor.room_id = None
    if req.hardware_model is not None:
        sensor.hardware_model = req.hardware_model
    if req.supports_co is not None:
        sensor.supports_co = req.supports_co
    if req.config is not None:
        sensor.config_json = req.config.model_dump_json()

    await db.commit()
    await db.refresh(sensor)
    return SensorOut.model_validate(sensor)


@router.delete("/{sensor_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_sensor(
    sensor_id: str,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    sensor = await db.get(Sensor, sensor_id)
    if not sensor:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Sensor not found")
    await require_apartment_owner(sensor.apartment_id, user, db)
    await db.delete(sensor)
    await db.commit()


@router.post("/ingest")
async def ingest_telemetry_http(
    payload: SensorTelemetryIn,
    db: Annotated[AsyncSession, Depends(get_db)],
    x_flamora_signature: Annotated[str | None, Header()] = None,
):
    """Authenticated HTTP ingestion endpoint (HTTPS fallback/sync for offline sensor queues)."""
    res = await db.execute(select(Sensor).where(Sensor.device_code == payload.device_code))
    sensor = res.scalar_one_or_none()
    if not sensor or sensor.apartment_id != payload.apartment_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Unknown sensor or apartment mismatch")

    canonical = f"{payload.device_code}|{payload.apartment_id}|{payload.message_id}"
    if not x_flamora_signature or not verify_hmac_signature(sensor.hmac_secret, canonical, x_flamora_signature):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid device HMAC signature")

    return await process_sensor_telemetry(db, sensor, payload, mqtt_publisher=mqtt_service)
