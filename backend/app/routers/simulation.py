from typing import Annotated

from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.models import User
from app.schemas import SimulationTriggerRequest
from app.security import get_current_user, require_apartment_owner
from app.simulator import ensure_demo_prototype_setup, run_simulation_scenario

router = APIRouter(prefix="/api/v1/simulation", tags=["Simulation (DEMO MODE)"])


@router.post("/bootstrap")
async def bootstrap_demo_prototype(
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    apt, room, sensor, robot = await ensure_demo_prototype_setup(db, user)
    return {
        "mode": "DEMO",
        "apartment_id": apt.id,
        "room_id": room.id,
        "sensor_id": sensor.id,
        "robot_id": robot.id,
    }


@router.post("/trigger")
async def trigger_simulation(
    req: SimulationTriggerRequest,
    user: Annotated[User, Depends(get_current_user)],
    db: Annotated[AsyncSession, Depends(get_db)],
):
    if req.apartment_id:
        await require_apartment_owner(req.apartment_id, user, db)
    return await run_simulation_scenario(
        db=db,
        user=user,
        scenario=req.scenario,
        apartment_id=req.apartment_id,
        room_id=req.room_id,
    )
