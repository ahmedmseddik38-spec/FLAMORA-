from datetime import timedelta
import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from app.database import AsyncSessionLocal, init_db
from app.escalation_scheduler import run_escalation_check_once
from app.fire_logic import evaluate_reading
from app.main import app
from app.models import FireEvent, utcnow
from app.schemas import SensorThresholdConfig


def test_configurable_fire_evaluation_rules():
    cfg = SensorThresholdConfig(
        smoke_warning=200.0,
        smoke_fire=400.0,
        smoke_severe=800.0,
        temp_warning_c=45.0,
        temp_fire_c=60.0,
        temp_severe_c=80.0,
        co_warning_ppm=50.0,
        smoke_fault_min=0.0,
        smoke_fault_max=4095.0,
    )
    # Normal
    status, severe, _ = evaluate_reading(50.0, 25.0, 5.0, False, cfg)
    assert status == "NORMAL" and not severe

    # CO alone must NOT confirm fire (only WARNING)
    status, severe, _ = evaluate_reading(50.0, 25.0, 200.0, False, cfg)
    assert status == "WARNING" and not severe

    # Standard fire threshold
    status, severe, _ = evaluate_reading(450.0, 30.0, 10.0, False, cfg)
    assert status == "ABNORMAL" and not severe

    # Severe bypasses 3-reading wait
    status, severe, _ = evaluate_reading(850.0, 30.0, 10.0, False, cfg)
    assert status == "SEVERE" and severe

    # Sensor fault detection
    status, severe, _ = evaluate_reading(-5.0, 25.0, 0.0, False, cfg)
    assert status == "SENSOR_ERROR"


@pytest.mark.asyncio
async def test_rbac_three_reading_confirmation_and_escalation():
    await init_db()
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # Register Owner A and Owner B with unique emails so repeated runs stay idempotent
        suffix = uuid.uuid4().hex[:8]
        r1 = await client.post(
            "/api/v1/auth/register",
            json={"email": f"ownerA_{suffix}@flamora.test", "password": "Password123!", "full_name": "Owner A"},
        )
        assert r1.status_code == 201
        token_a = r1.json()["access_token"]

        r2 = await client.post(
            "/api/v1/auth/register",
            json={"email": f"ownerB_{suffix}@flamora.test", "password": "Password123!", "full_name": "Owner B"},
        )
        assert r2.status_code == 201
        token_b = r2.json()["access_token"]

        # Owner A creates apartment + room + sensor + robot
        apt_resp = await client.post(
            "/api/v1/apartments",
            headers={"Authorization": f"Bearer {token_a}"},
            json={
                "name": "Apt 1",
                "building_name": "Tower A",
                "address": "Street 1",
                "city": "Cairo",
                "apartment_number": "101",
                "floor_number": "1",
            },
        )
        assert apt_resp.status_code == 201
        apt_id = apt_resp.json()["id"]

        # Owner B must NOT access Owner A's apartment
        forbidden = await client.get(
            f"/api/v1/apartments/{apt_id}",
            headers={"Authorization": f"Bearer {token_b}"},
        )
        assert forbidden.status_code == 403

        # Trigger simulation 3-reading fire confirmation
        sim_resp = await client.post(
            "/api/v1/simulation/trigger",
            headers={"Authorization": f"Bearer {token_a}"},
            json={"apartment_id": apt_id, "scenario": "CONFIRM_FIRE"},
        )
        assert sim_resp.status_code == 200
        steps = sim_resp.json()["steps"]
        assert steps[0]["consecutive_count"] == 1 and steps[0]["event_id"] is None
        assert steps[1]["consecutive_count"] == 2 and steps[1]["event_id"] is None
        assert steps[2]["consecutive_count"] == 3 and steps[2]["event_id"] is not None

        # Simulate 90s elapsed by rewinding escalation_due_at and verifying scheduler escalates
        event_id = steps[2]["event_id"]
        async with AsyncSessionLocal() as db:
            ev = (await db.execute(select(FireEvent).where(FireEvent.id == event_id))).scalar_one()
            ev.escalation_due_at = utcnow() - timedelta(seconds=1)
            await db.commit()

        escalated = await run_escalation_check_once()
        assert escalated >= 1

        async with AsyncSessionLocal() as db:
            ev = (await db.execute(select(FireEvent).where(FireEvent.id == event_id))).scalar_one()
            assert ev.status == "ESCALATED"
