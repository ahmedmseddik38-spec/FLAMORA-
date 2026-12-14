from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.models import Apartment, FireEvent, NotificationRecord, Robot, Sensor, User, utcnow
from app.schemas import DashboardSummaryOut, FireEventOut, FireResolveRequest, NotificationOut, RobotOut
from app.security import get_current_user, require_apartment_owner
from app.websocket_manager import ws_manager

router = APIRouter(prefix="/api/v1/emergencies", tags=["Emergencies & Dashboard"])


@router.get("/dashboard", response_model=DashboardSummaryOut)
async def get_dashboard(
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    apts_res = await db.execute(select(Apartment).where(Apartment.owner_id == user.id))
    apts = list(apts_res.scalars().all())
    apt_ids = [a.id for a in apts]

    if not apt_ids:
        return DashboardSummaryOut(
            total_apartments=0,
            total_sensors=0,
            connected_sensors=0,
            offline_sensors=0,
            active_fire_events=0,
            unread_notifications=0,
            robots=[],
            recent_events=[],
            recent_notifications=[],
            simulation_active=False,
        )

    sensors = list((await db.execute(select(Sensor).where(Sensor.apartment_id.in_(apt_ids)))).scalars().all())
    robots = list((await db.execute(select(Robot).where(Robot.apartment_id.in_(apt_ids)))).scalars().all())
    events = list(
        (
            await db.execute(
                select(FireEvent)
                .where(FireEvent.apartment_id.in_(apt_ids))
                .order_by(FireEvent.detected_at.desc())
                .limit(20)
            )
        )
        .scalars()
        .all()
    )
    notifs = list(
        (
            await db.execute(
                select(NotificationRecord)
                .where(NotificationRecord.user_id == user.id)
                .order_by(NotificationRecord.created_at.desc())
                .limit(20)
            )
        )
        .scalars()
        .all()
    )

    connected = sum(1 for s in sensors if s.connection_status == "ONLINE")
    active_events = sum(1 for e in events if e.status in ("ACTIVE", "ESCALATED"))
    unread = sum(1 for n in notifs if not n.is_read)
    sim_active = any(s.is_simulated for s in sensors) or any(e.is_simulated for e in events if e.status != "RESOLVED")

    return DashboardSummaryOut(
        total_apartments=len(apts),
        total_sensors=len(sensors),
        connected_sensors=connected,
        offline_sensors=len(sensors) - connected,
        active_fire_events=active_events,
        unread_notifications=unread,
        robots=[RobotOut.model_validate(r) for r in robots],
        recent_events=[FireEventOut.model_validate(e) for e in events],
        recent_notifications=[NotificationOut.model_validate(n) for n in notifs],
        simulation_active=sim_active,
    )


@router.get("", response_model=list[FireEventOut])
async def list_fire_events(
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    apartment_id: str | None = None,
):
    if apartment_id:
        await require_apartment_owner(apartment_id, user, db)
        res = await db.execute(
            select(FireEvent).where(FireEvent.apartment_id == apartment_id).order_by(FireEvent.detected_at.desc())
        )
    else:
        res = await db.execute(
            select(FireEvent)
            .join(Apartment, FireEvent.apartment_id == Apartment.id)
            .where(Apartment.owner_id == user.id)
            .order_by(FireEvent.detected_at.desc())
        )
    return [FireEventOut.model_validate(e) for e in res.scalars().all()]


@router.post("/{event_id}/resolve", response_model=FireEventOut)
async def resolve_fire_event(
    event_id: str,
    req: FireResolveRequest,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    event = await db.get(FireEvent, event_id)
    if not event:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Fire event not found")
    await require_apartment_owner(event.apartment_id, user, db)

    if event.sensor_id:
        sensor = await db.get(Sensor, event.sensor_id)
        if sensor and sensor.detection_status == "FIRE ALERT":
            sensor.detection_status = "NORMAL"
            sensor.consecutive_abnormal_count = 0

    event.status = "RESOLVED"
    event.resolved_at = utcnow()
    if req.notes:
        event.notes = req.notes

    await db.commit()
    await db.refresh(event)

    await ws_manager.send_to_user(
        user.id,
        "fire_resolved",
        {"id": event.id, "event_code": event.event_code, "apartment_id": event.apartment_id},
    )
    return FireEventOut.model_validate(event)
