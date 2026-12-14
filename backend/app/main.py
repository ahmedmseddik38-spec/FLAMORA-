import asyncio
from contextlib import asynccontextmanager
import logging

from fastapi import FastAPI, Query, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from jose import JWTError, jwt

from app.config import settings
from app.database import init_db
from app.escalation_scheduler import escalation_scheduler_loop
from app.mqtt_service import mqtt_service
from app.notification_service import init_firebase_if_enabled
from app.routers import (
    apartments,
    auth,
    contacts,
    emergencies,
    floor_plans,
    notifications,
    robots,
    rooms,
    sensors,
    simulation,
)
from app.websocket_manager import ws_manager

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(name)s: %(message)s")


@asynccontextmanager
async def lifespan(app: FastAPI):
    await init_db()
    init_firebase_if_enabled()

    stop_event = asyncio.Event()
    scheduler_task = asyncio.create_task(escalation_scheduler_loop(stop_event))
    mqtt_service.start(asyncio.get_running_loop())

    try:
        yield
    finally:
        stop_event.set()
        await scheduler_task
        mqtt_service.stop()


app = FastAPI(
    title="FLAMORA Smart Fire Protection API",
    version="1.0.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth.router)
app.include_router(apartments.router)
app.include_router(rooms.router)
app.include_router(floor_plans.router)
app.include_router(sensors.router)
app.include_router(robots.router)
app.include_router(emergencies.router)
app.include_router(notifications.router)
app.include_router(contacts.router)
app.include_router(simulation.router)


@app.get("/health")
async def health():
    return {
        "status": "ok",
        "service": settings.APP_NAME,
        "mqtt_enabled": settings.MQTT_ENABLED,
        "firebase_enabled": settings.FIREBASE_ENABLED,
        "escalation_seconds": settings.ESCALATION_SECONDS,
    }


@app.websocket("/ws")
async def websocket_endpoint(websocket: WebSocket, token: str = Query(...)):
    try:
        payload = jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
        user_id = payload.get("sub")
        if not user_id:
            await websocket.close(code=4401)
            return
    except JWTError:
        await websocket.close(code=4401)
        return

    await ws_manager.connect(user_id, websocket)
    try:
        while True:
            await websocket.receive_text()
    except WebSocketDisconnect:
        ws_manager.disconnect(user_id, websocket)
