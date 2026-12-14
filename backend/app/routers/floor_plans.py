import hashlib
import uuid
from pathlib import Path
from typing import Annotated

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile, status
from fastapi.responses import FileResponse
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.config import settings
from app.database import get_db
from app.models import FloorPlan, User
from app.schemas import FloorPlanOut
from app.security import get_current_user, require_apartment_owner

router = APIRouter(prefix="/api/v1/apartments/{apartment_id}/floor-plan", tags=["Floor Plans"])


@router.post("", response_model=FloorPlanOut, status_code=status.HTTP_201_CREATED)
async def upload_floor_plan(
    apartment_id: str,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
    file: UploadFile = File(...),
):
    await require_apartment_owner(apartment_id, user, db)

    if not file.filename or not file.filename.lower().endswith(".pdf"):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Only PDF floor plans are supported")

    content = await file.read()
    max_bytes = settings.MAX_FLOORPLAN_SIZE_MB * 1024 * 1024
    if len(content) == 0 or len(content) > max_bytes:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid or oversized PDF file")

    if not content.startswith(b"%PDF-"):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Uploaded file is not a valid PDF")

    checksum = hashlib.sha256(content).hexdigest()
    safe_filename = f"{apartment_id}_{uuid.uuid4().hex}.pdf"
    dest_path = settings.floorplan_dir / safe_filename
    dest_path.write_bytes(content)

    existing_res = await db.execute(select(FloorPlan).where(FloorPlan.apartment_id == apartment_id))
    existing = existing_res.scalar_one_or_none()
    if existing:
        old_path = Path(existing.storage_path)
        if old_path.exists():
            old_path.unlink(missing_ok=True)
        existing.file_name = Path(file.filename).name
        existing.storage_path = str(dest_path)
        existing.file_size_bytes = len(content)
        existing.sha256_checksum = checksum
        await db.commit()
        await db.refresh(existing)
        return FloorPlanOut.model_validate(existing)

    fp = FloorPlan(
        apartment_id=apartment_id,
        file_name=Path(file.filename).name,
        storage_path=str(dest_path),
        file_size_bytes=len(content),
        sha256_checksum=checksum,
        page_count=1,
    )
    db.add(fp)
    await db.commit()
    await db.refresh(fp)
    return FloorPlanOut.model_validate(fp)


@router.get("")
async def download_floor_plan(
    apartment_id: str,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    await require_apartment_owner(apartment_id, user, db)
    res = await db.execute(select(FloorPlan).where(FloorPlan.apartment_id == apartment_id))
    fp = res.scalar_one_or_none()
    if not fp or not Path(fp.storage_path).exists():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Floor plan not found")
    return FileResponse(path=fp.storage_path, media_type="application/pdf", filename=fp.file_name)
