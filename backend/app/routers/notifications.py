from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.models import NotificationRecord, User
from app.notification_service import send_cloud_sms
from app.schemas import NotificationOut
from app.security import get_current_user

router = APIRouter(prefix="/api/v1/notifications", tags=["Notifications"])


@router.post("/test-sms")
async def test_cloud_sms(user: Annotated[User, Depends(get_current_user)]):
    if not user.phone:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="No phone number saved on profile")
    result = await send_cloud_sms(
        to_phone=user.phone,
        message="FLAMORA: Test SMS alert from your fire protection cloud server.",
        is_simulated=False,
    )
    return result


@router.get("", response_model=list[NotificationOut])
async def list_notifications(
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    res = await db.execute(
        select(NotificationRecord)
        .where(NotificationRecord.user_id == user.id)
        .order_by(NotificationRecord.created_at.desc())
        .limit(100)
    )
    return [NotificationOut.model_validate(n) for n in res.scalars().all()]


@router.post("/{notification_id}/read")
async def mark_notification_read(
    notification_id: str,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    res = await db.execute(
        select(NotificationRecord).where(
            NotificationRecord.id == notification_id,
            NotificationRecord.user_id == user.id,
        )
    )
    notif = res.scalar_one_or_none()
    if not notif:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Notification not found")
    notif.is_read = True
    await db.commit()
    return {"status": "read"}


@router.post("/read-all")
async def mark_all_read(
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await db.execute(
        update(NotificationRecord).where(NotificationRecord.user_id == user.id).values(is_read=True)
    )
    await db.commit()
    return {"status": "all_read"}
