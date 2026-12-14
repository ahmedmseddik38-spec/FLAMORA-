from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.models import Room, User
from app.schemas import RoomCreate, RoomOut, RoomUpdate
from app.security import get_current_user, require_apartment_owner

router = APIRouter(prefix="/api/v1/apartments/{apartment_id}/rooms", tags=["Rooms"])


@router.get("", response_model=list[RoomOut])
async def list_rooms(
    apartment_id: str,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await require_apartment_owner(apartment_id, user, db)
    res = await db.execute(select(Room).where(Room.apartment_id == apartment_id).order_by(Room.room_code.asc()))
    return [RoomOut.model_validate(r) for r in res.scalars().all()]


@router.post("", response_model=RoomOut, status_code=status.HTTP_201_CREATED)
async def create_room(
    apartment_id: str,
    req: RoomCreate,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await require_apartment_owner(apartment_id, user, db)
    dup = await db.execute(
        select(Room).where(Room.apartment_id == apartment_id, Room.room_code == req.room_code)
    )
    if dup.scalar_one_or_none():
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="Room code already exists in apartment")

    room = Room(apartment_id=apartment_id, **req.model_dump())
    db.add(room)
    await db.commit()
    await db.refresh(room)
    return RoomOut.model_validate(room)


@router.patch("/{room_id}", response_model=RoomOut)
async def update_room(
    apartment_id: str,
    room_id: str,
    req: RoomUpdate,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await require_apartment_owner(apartment_id, user, db)
    res = await db.execute(select(Room).where(Room.id == room_id, Room.apartment_id == apartment_id))
    room = res.scalar_one_or_none()
    if not room:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Room not found")

    for field, value in req.model_dump(exclude_unset=True).items():
        setattr(room, field, value)
    await db.commit()
    await db.refresh(room)
    return RoomOut.model_validate(room)


@router.delete("/{room_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_room(
    apartment_id: str,
    room_id: str,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await require_apartment_owner(apartment_id, user, db)
    res = await db.execute(select(Room).where(Room.id == room_id, Room.apartment_id == apartment_id))
    room = res.scalar_one_or_none()
    if not room:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Room not found")
    await db.delete(room)
    await db.commit()
