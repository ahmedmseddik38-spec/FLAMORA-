from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.models import EmergencyContact, User
from app.schemas import EmergencyContactCreate, EmergencyContactOut
from app.security import get_current_user, require_apartment_owner

router = APIRouter(prefix="/api/v1/contacts", tags=["Emergency Contacts"])


@router.get("", response_model=list[EmergencyContactOut])
async def list_contacts(
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    res = await db.execute(
        select(EmergencyContact)
        .where(EmergencyContact.user_id == user.id)
        .order_by(EmergencyContact.priority.asc())
    )
    return [EmergencyContactOut.model_validate(c) for c in res.scalars().all()]


@router.post("", response_model=EmergencyContactOut, status_code=status.HTTP_201_CREATED)
async def create_contact(
    req: EmergencyContactCreate,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    if req.apartment_id:
        await require_apartment_owner(req.apartment_id, user, db)
    contact = EmergencyContact(user_id=user.id, **req.model_dump())
    db.add(contact)
    await db.commit()
    await db.refresh(contact)
    return EmergencyContactOut.model_validate(contact)


@router.delete("/{contact_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_contact(
    contact_id: str,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    res = await db.execute(
        select(EmergencyContact).where(
            EmergencyContact.id == contact_id,
            EmergencyContact.user_id == user.id,
        )
    )
    contact = res.scalar_one_or_none()
    if not contact:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Emergency contact not found")
    await db.delete(contact)
    await db.commit()
