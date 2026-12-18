import logging
from typing import Any

import httpx
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import settings
from app.models import Apartment, DeviceLog, EmergencyContact, FireEvent, NotificationRecord, User
from app.websocket_manager import ws_manager

logger = logging.getLogger("flamora.notifications")

_firebase_initialized = False


def init_firebase_if_enabled() -> None:
    global _firebase_initialized
    if not settings.FIREBASE_ENABLED or _firebase_initialized:
        return
    try:
        import firebase_admin
        from firebase_admin import credentials

        cred = credentials.Certificate(settings.FIREBASE_CREDENTIALS_PATH)
        firebase_admin.initialize_app(cred)
        _firebase_initialized = True
        logger.info("Firebase Admin SDK initialized.")
    except Exception as exc:
        logger.warning("Firebase Admin initialization skipped/failed: %s", exc)


async def send_fcm_push(
    user: User,
    title: str,
    body: str,
    data: dict[str, str],
    critical: bool = False,
) -> bool:
    if not user.notifications_enabled or not user.fcm_token:
        return False
    if not settings.FIREBASE_ENABLED or not _firebase_initialized:
        logger.info("FCM disabled/unconfigured; logged notification locally for user=%s", user.id)
        return False

    try:
        from firebase_admin import messaging

        android_config = messaging.AndroidConfig(
            priority="high",
            notification=messaging.AndroidNotification(
                channel_id="flamora_critical_fire_v2" if critical else "flamora_alerts",
                sound="fire_alarm" if (critical and user.sound_enabled) else ("default" if user.sound_enabled else None),
                default_vibrate_timings=user.vibration_enabled,
                visibility="public",
            ),
        )
        msg = messaging.Message(
            token=user.fcm_token,
            notification=messaging.Notification(title=title, body=body),
            data=data,
            android=android_config,
        )
        messaging.send(msg)
        return True
    except Exception as exc:
        logger.error("FCM push delivery error for user=%s: %s", user.id, exc)
        return False


async def send_cloud_sms(
    to_phone: str,
    message: str,
    is_simulated: bool = False,
) -> dict[str, Any]:
    """
    Sends an SMS alert from the cloud backend via Twilio or a configurable HTTP webhook
    so owners receive alerts even when their mobile phone has no internet connection.
    Never sends paid real SMS during DEMO/simulated runs.
    """
    if not to_phone or not to_phone.strip():
        return {"sent": False, "status": "MISSING_PHONE"}
    if is_simulated:
        logger.info("Simulated SMS to %s skipped (DEMO MODE): %s", to_phone, message)
        return {"sent": False, "status": "SIMULATED_SMS_SKIPPED"}
    if not settings.SMS_ENABLED:
        logger.info("SMS_ENABLED=false; SMS to %s logged only.", to_phone)
        return {"sent": False, "status": "SMS_DISABLED"}

    try:
        async with httpx.AsyncClient(timeout=10.0) as client:
            if settings.SMS_PROVIDER == "twilio":
                if not (settings.TWILIO_ACCOUNT_SID and settings.TWILIO_AUTH_TOKEN and settings.TWILIO_FROM_NUMBER):
                    return {"sent": False, "status": "TWILIO_UNCONFIGURED"}
                url = f"https://api.twilio.com/2010-04-01/Accounts/{settings.TWILIO_ACCOUNT_SID}/Messages.json"
                resp = await client.post(
                    url,
                    auth=(settings.TWILIO_ACCOUNT_SID, settings.TWILIO_AUTH_TOKEN),
                    data={"From": settings.TWILIO_FROM_NUMBER, "To": to_phone.strip(), "Body": message},
                )
                ok = 200 <= resp.status_code < 300
                return {"sent": ok, "status": "TWILIO_SENT" if ok else f"TWILIO_HTTP_{resp.status_code}"}

            if settings.SMS_PROVIDER == "webhook" and settings.SMS_WEBHOOK_URL:
                headers = {}
                if settings.SMS_WEBHOOK_API_KEY:
                    headers["Authorization"] = f"Bearer {settings.SMS_WEBHOOK_API_KEY}"
                resp = await client.post(
                    settings.SMS_WEBHOOK_URL,
                    json={"to": to_phone.strip(), "message": message},
                    headers=headers,
                )
                ok = 200 <= resp.status_code < 300
                return {"sent": ok, "status": "WEBHOOK_SENT" if ok else f"WEBHOOK_HTTP_{resp.status_code}"}

            return {"sent": False, "status": "PROVIDER_UNCONFIGURED"}
    except Exception as exc:
        logger.error("Cloud SMS dispatch failed to %s: %s", to_phone, exc)
        return {"sent": False, "status": "SMS_ERROR"}


async def dispatch_bilingual_notification(
    db: AsyncSession,
    user: User,
    apartment: Apartment | None,
    event: FireEvent | None,
    title_ar: str,
    title_en: str,
    body_ar: str,
    body_en: str,
    severity: str = "INFO",
    is_simulated: bool = False,
) -> NotificationRecord:
    pref_ar = user.preferred_language == "ar"
    title = title_ar if pref_ar else title_en
    body = body_ar if pref_ar else body_en
    critical = severity in ("CRITICAL", "ESCALATED", "FIRE_ALERT")

    push_sent = await send_fcm_push(
        user=user,
        title=title,
        body=body,
        data={
            "event_id": event.id if event else "",
            "event_code": event.event_code if event else "",
            "apartment_id": apartment.id if apartment else "",
            "severity": severity,
            "is_simulated": str(is_simulated).lower(),
        },
        critical=critical,
    )

    if critical and user.sms_alerts_enabled and user.phone:
        sms_result = await send_cloud_sms(
            to_phone=user.phone,
            message=f"{title}\n{body}",
            is_simulated=is_simulated,
        )
        if apartment:
            db.add(
                DeviceLog(
                    apartment_id=apartment.id,
                    device_type="SYSTEM",
                    device_id=event.event_code if event else user.id,
                    event_type="OWNER_SMS_DISPATCH",
                    payload_json=str(sms_result),
                )
            )

    record = NotificationRecord(
        user_id=user.id,
        apartment_id=apartment.id if apartment else None,
        event_id=event.id if event else None,
        title_ar=title_ar,
        title_en=title_en,
        body_ar=body_ar,
        body_en=body_en,
        severity=severity,
        push_delivered=push_sent,
        is_simulated=is_simulated,
    )
    db.add(record)
    await db.flush()

    await ws_manager.send_to_user(
        user.id,
        "notification",
        {
            "id": record.id,
            "apartment_id": record.apartment_id,
            "event_id": record.event_id,
            "title_ar": record.title_ar,
            "title_en": record.title_en,
            "body_ar": record.body_ar,
            "body_en": record.body_en,
            "severity": record.severity,
            "is_simulated": record.is_simulated,
            "created_at": record.created_at.isoformat(),
        },
    )
    return record


async def notify_emergency_contacts_on_escalation(
    db: AsyncSession,
    user: User,
    apartment: Apartment,
    room_name: str,
    event: FireEvent,
) -> list[dict[str, Any]]:
    result = await db.execute(
        select(EmergencyContact)
        .where(
            EmergencyContact.user_id == user.id,
            EmergencyContact.notify_on_escalation.is_(True),
            (EmergencyContact.apartment_id == apartment.id) | (EmergencyContact.apartment_id.is_(None)),
        )
        .order_by(EmergencyContact.priority.asc())
    )
    contacts = list(result.scalars().all())
    notified: list[dict[str, Any]] = []
    for c in contacts:
        sms_body = (
            f"FLAMORA EMERGENCY ESCALATION: Active fire in {apartment.name} ({room_name}), "
            f"{apartment.building_name}, {apartment.address}, {apartment.city}. Event: {event.event_code}."
        )
        sms_res = await send_cloud_sms(c.phone, sms_body, is_simulated=event.is_simulated)
        action_record = {
            "contact_id": c.id,
            "name": c.name,
            "phone": c.phone,
            "status": sms_res["status"],
        }
        notified.append(action_record)
        db.add(
            DeviceLog(
                apartment_id=apartment.id,
                device_type="SYSTEM",
                device_id=event.event_code,
                event_type="EMERGENCY_CONTACT_NOTIFIED",
                payload_json=str(action_record),
            )
        )
    return notified


async def dispatch_civil_defense_if_authorized(
    db: AsyncSession,
    apartment: Apartment,
    room_name: str,
    event: FireEvent,
) -> bool:
    """
    Never contacts real Civil Defense services unless CIVIL_DEFENSE_API_ENABLED=true
    with an officially authorized endpoint & API key, and never during simulated DEMO events.
    """
    if event.is_simulated:
        logger.info("Simulated event %s: real Civil Defense API will NOT be called.", event.event_code)
        return False
    if not settings.CIVIL_DEFENSE_API_ENABLED or not settings.CIVIL_DEFENSE_API_URL:
        logger.info("Civil Defense API integration not enabled; recorded escalation locally.")
        return False

    payload = {
        "event_code": event.event_code,
        "apartment_id": apartment.id,
        "apartment_name": apartment.name,
        "building_name": apartment.building_name,
        "address": apartment.address,
        "city": apartment.city,
        "apartment_number": apartment.apartment_number,
        "floor_number": apartment.floor_number,
        "room": room_name,
        "detected_at": event.detected_at.isoformat(),
        "smoke": event.smoke_at_trigger,
        "temperature_c": event.temp_at_trigger,
        "co_ppm": event.co_at_trigger,
    }
    try:
        async with httpx.AsyncClient(timeout=10.0) as client:
            resp = await client.post(
                settings.CIVIL_DEFENSE_API_URL,
                json=payload,
                headers={"Authorization": f"Bearer {settings.CIVIL_DEFENSE_API_KEY}"},
            )
            ok = 200 <= resp.status_code < 300
            if ok:
                event.civil_defense_dispatched = True
            return ok
    except Exception as exc:
        logger.error("Civil Defense API dispatch failed for event %s: %s", event.event_code, exc)
        return False
