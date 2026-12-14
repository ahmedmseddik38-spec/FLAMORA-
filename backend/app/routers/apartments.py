from typing import Annotated

from fastapi import APIRouter, Depends, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.database import get_db
from app.models import Apartment, User
from app.schemas import ApartmentCreate, ApartmentOut, ApartmentUpdate
from app.security import get_current_user, require_apartment_owner

router = APIRouter(prefix="/api/v1/apartments", tags=["Apartments"])


@router.get("", response_model=list[ApartmentOut])
async def list_apartments(
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    res = await db.execute(
        select(Apartment)
        .where(Apartment.owner_id == user.id)
        .options(selectinload(Apartment.floor_plan), selectinload(Apartment.rooms))
        .order_by(Apartment.created_at.desc())
    )
    return [ApartmentOut.model_validate(a) for a in res.scalars().all()]


@router.post("", response_model=ApartmentOut, status_code=status.HTTP_201_CREATED)
async def create_apartment(
    req: ApartmentCreate,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    apt = Apartment(owner_id=user.id, **req.model_dump())
    db.add(apt)
    await db.commit()
    res = await db.execute(
        select(Apartment)
        .where(Apartment.id == apt.id)
        .options(selectinload(Apartment.floor_plan), selectinload(Apartment.rooms))
    )
    return ApartmentOut.model_validate(res.scalar_one())


@router.get("/{apartment_id}", response_model=ApartmentOut)
async def get_apartment(
    apartment_id: str,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await require_apartment_owner(apartment_id, user, db)
    res = await db.execute(
        select(Apartment)
        .where(Apartment.id == apartment_id)
        .options(selectinload(Apartment.floor_plan), selectinload(Apartment.rooms))
    )
    return ApartmentOut.model_validate(res.scalar_one())


@router.patch("/{apartment_id}", response_model=ApartmentOut)
async def update_apartment(
    apartment_id: str,
    req: ApartmentUpdate,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    apt = await require_apartment_owner(apartment_id, user, db)
    for field, value in req.model_dump(exclude_unset=True).items():
        setattr(apt, field, value)
    await db.commit()
    res = await db.execute(
        select(Apartment)
        .where(Apartment.id == apt.id)
        .options(selectinload(Apartment.floor_plan), selectinload(Apartment.rooms))
    )
    return ApartmentOut.model_validate(res.scalar_one())


@router.delete("/{apartment_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_apartment(
    apartment_id: str,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    apt = await require_apartment_owner(apartment_id, user, db)
    await db.delete(apt)
    await db.commit()
