from typing import Annotated

from fastapi import APIRouter, Depends, Header, HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.models import Apartment, DeviceLog, Robot, RobotCommand, User, utcnow
from app.schemas import RobotOut, RobotProvisionResponse, RobotRegister, RobotStatusIn
from app.security import (
    generate_device_credentials,
    get_current_user,
    require_apartment_owner,
    verify_hmac_signature,
)
from app.websocket_manager import ws_manager

router = APIRouter(prefix="/api/v1/robots", tags=["Robots"])


@router.get("", response_model=list[RobotOut])
async def list_robots(
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    apartment_id: str | None = None,
):
    if apartment_id:
        await require_apartment_owner(apartment_id, user, db)
        res = await db.execute(select(Robot).where(Robot.apartment_id == apartment_id))
    else:
        res = await db.execute(
            select(Robot).join(Apartment, Robot.apartment_id == Apartment.id).where(Apartment.owner_id == user.id)
        )
    return [RobotOut.model_validate(r) for r in res.scalars().all()]


@router.post("", response_model=RobotProvisionResponse, status_code=status.HTTP_201_CREATED)
async def register_robot(
    req: RobotRegister,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await require_apartment_owner(req.apartment_id, user, db)
    existing_apt = await db.execute(select(Robot).where(Robot.apartment_id == req.apartment_id))
    if existing_apt.scalar_one_or_none():
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="Apartment already has a registered robot")

    dup = await db.execute(select(Robot).where(Robot.device_code == req.device_code))
    if dup.scalar_one_or_none():
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="Robot device_code already exists")

    plain_pwd, cred_hash, hmac_secret = generate_device_credentials()
    robot = Robot(
        apartment_id=req.apartment_id,
        device_code=req.device_code,
        credential_hash=cred_hash,
        hmac_secret=hmac_secret,
        local_ip=req.local_ip,
    )
    db.add(robot)
    await db.commit()
    await db.refresh(robot)

    return RobotProvisionResponse(
        robot=RobotOut.model_validate(robot),
        mqtt_username=robot.device_code,
        mqtt_password=plain_pwd,
        hmac_secret=hmac_secret,
    )


@router.post("/status")
async def report_robot_status_http(
    payload: RobotStatusIn,
    db: Annotated[AsyncSession, Depends(get_db)],
    x_flamora_signature: Annotated[str | None, Header()] = None,
):
    res = await db.execute(select(Robot).where(Robot.device_code == payload.device_code))
    robot = res.scalar_one_or_none()
    if not robot or robot.apartment_id != payload.apartment_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Unknown robot or apartment mismatch")

    canonical = f"{payload.device_code}|{payload.apartment_id}|{payload.message_id}"
    if not x_flamora_signature or not verify_hmac_signature(robot.hmac_secret, canonical, x_flamora_signature):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid HMAC signature")

    dup = await db.execute(
        select(DeviceLog).where(
            DeviceLog.device_id == robot.device_code,
            DeviceLog.message_id == payload.message_id,
        )
    )
    if dup.scalar_one_or_none():
        return {"status": "duplicate_ignored"}

    now = utcnow()
    robot.connection_status = "OFFLINE" if payload.status == "OFFLINE" else "ONLINE"
    robot.operational_status = payload.status
    robot.current_task = payload.task_description
    robot.current_event_id = payload.event_code
    robot.last_communication_at = now
    robot.is_simulated = payload.is_simulated

    if payload.status == "COMMAND_RECEIVED":
        cmd_res = await db.execute(
            select(RobotCommand).where(RobotCommand.robot_id == robot.id).order_by(RobotCommand.created_at.desc())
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
                "is_simulated": robot.is_simulated,
            },
        )
    return {"status": "accepted"}
