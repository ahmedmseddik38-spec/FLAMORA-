import asyncio
import logging

from sqlalchemy import select

from app.database import AsyncSessionLocal
from app.models import Apartment, FireEvent, Room, User, utcnow
from app.notification_service import (
    dispatch_bilingual_notification,
    dispatch_civil_defense_if_authorized,
    notify_emergency_contacts_on_escalation,
)
from app.websocket_manager import ws_manager

logger = logging.getLogger("flamora.escalation")


async def run_escalation_check_once() -> int:
    """
    Persistent server-side check for active FireEvents whose 90-second (or immediate severe)
    escalation_due_at timestamp has elapsed. Returns count of escalated events.
    """
    escalated_count = 0
    now = utcnow()
    async with AsyncSessionLocal() as db:
        result = await db.execute(
            select(FireEvent).where(
                FireEvent.status == "ACTIVE",
                FireEvent.escalation_due_at.is_not(None),
                FireEvent.escalation_due_at <= now,
            )
        )
        due_events = list(result.scalars().all())
        for event in due_events:
            event.status = "ESCALATED"
            event.escalated_at = now

            apt = await db.get(Apartment, event.apartment_id)
            room = await db.get(Room, event.room_id) if event.room_id else None
            room_name = room.name if room else "Room 1"
            if apt:
                owner = await db.get(User, apt.owner_id)
                if owner:
                    await notify_emergency_contacts_on_escalation(db, owner, apt, room_name, event)
                    await dispatch_civil_defense_if_authorized(db, apt, room_name, event)
                    await dispatch_bilingual_notification(
                        db=db,
                        user=owner,
                        apartment=apt,
                        event=event,
                        title_ar="FLAMORA — تصعيد طارئ حرج!",
                        title_en="FLAMORA — CRITICAL EMERGENCY ESCALATED!",
                        body_ar=(
                            f"الحريق ما زال نشطاً في {room_name} ({apt.name}) بعد انقضاء مهلة الـ 90 ثانية. "
                            "تم إشعار جهات الاتصال للطوارئ وتسجيل التصعيد."
                        ),
                        body_en=(
                            f"Fire remains active in {room_name} ({apt.name}) after the 90-second timer. "
                            "Emergency contacts have been notified and escalation has been logged."
                        ),
                        severity="ESCALATED",
                        is_simulated=event.is_simulated,
                    )
                await ws_manager.send_to_user(
                    apt.owner_id,
                    "fire_escalated",
                    {
                        "id": event.id,
                        "event_code": event.event_code,
                        "apartment_id": event.apartment_id,
                        "room_id": event.room_id,
                        "status": event.status,
                        "escalated_at": now.isoformat(),
                        "is_simulated": event.is_simulated,
                    },
                )
            escalated_count += 1
        if escalated_count:
            await db.commit()
    return escalated_count


async def escalation_scheduler_loop(stop_event: asyncio.Event) -> None:
    logger.info("Persistent 90-second escalation scheduler started.")
    while not stop_event.is_set():
        try:
            await run_escalation_check_once()
        except Exception as exc:
            logger.error("Escalation scheduler error: %s", exc)
        try:
            await asyncio.wait_for(stop_event.wait(), timeout=1.0)
        except asyncio.TimeoutError:
            pass
    logger.info("Escalation scheduler stopped.")
