import uuid
from datetime import datetime, timezone
from sqlalchemy import Boolean, DateTime, Float, ForeignKey, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database import Base


def utcnow() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def new_id() -> str:
    return str(uuid.uuid4())


class User(Base):
    __tablename__ = "users"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    firebase_uid: Mapped[str | None] = mapped_column(String(128), unique=True, nullable=True)
    email: Mapped[str] = mapped_column(String(255), unique=True, nullable=False, index=True)
    full_name: Mapped[str] = mapped_column(String(255), nullable=False)
    phone: Mapped[str | None] = mapped_column(String(50), nullable=True)
    password_hash: Mapped[str] = mapped_column(String(255), nullable=False)
    preferred_language: Mapped[str] = mapped_column(String(8), default="ar")
    notifications_enabled: Mapped[bool] = mapped_column(Boolean, default=True)
    sound_enabled: Mapped[bool] = mapped_column(Boolean, default=True)
    vibration_enabled: Mapped[bool] = mapped_column(Boolean, default=True)
    critical_alerts_enabled: Mapped[bool] = mapped_column(Boolean, default=True)
    sms_alerts_enabled: Mapped[bool] = mapped_column(Boolean, default=True)
    fcm_token: Mapped[str | None] = mapped_column(String(512), nullable=True)
    role: Mapped[str] = mapped_column(String(32), default="owner")
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, onupdate=utcnow)

    apartments: Mapped[list["Apartment"]] = relationship(back_populates="owner", cascade="all, delete-orphan")


class Apartment(Base):
    __tablename__ = "apartments"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    owner_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    name: Mapped[str] = mapped_column(String(255), nullable=False)
    building_name: Mapped[str] = mapped_column(String(255), nullable=False)
    address: Mapped[str] = mapped_column(String(500), nullable=False)
    city: Mapped[str] = mapped_column(String(120), nullable=False)
    apartment_number: Mapped[str] = mapped_column(String(50), nullable=False)
    floor_number: Mapped[str] = mapped_column(String(50), nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, onupdate=utcnow)

    owner: Mapped["User"] = relationship(back_populates="apartments")
    floor_plan: Mapped["FloorPlan | None"] = relationship(
        back_populates="apartment", uselist=False, cascade="all, delete-orphan"
    )
    rooms: Mapped[list["Room"]] = relationship(back_populates="apartment", cascade="all, delete-orphan")
    sensors: Mapped[list["Sensor"]] = relationship(back_populates="apartment", cascade="all, delete-orphan")
    robot: Mapped["Robot | None"] = relationship(
        back_populates="apartment", uselist=False, cascade="all, delete-orphan"
    )


class FloorPlan(Base):
    __tablename__ = "floor_plans"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    apartment_id: Mapped[str] = mapped_column(ForeignKey("apartments.id", ondelete="CASCADE"), unique=True)
    file_name: Mapped[str] = mapped_column(String(255), nullable=False)
    storage_path: Mapped[str] = mapped_column(String(500), nullable=False)
    mime_type: Mapped[str] = mapped_column(String(100), default="application/pdf")
    file_size_bytes: Mapped[int] = mapped_column(Integer, nullable=False)
    sha256_checksum: Mapped[str] = mapped_column(String(64), nullable=False)
    page_count: Mapped[int] = mapped_column(Integer, default=1)
    uploaded_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

    apartment: Mapped["Apartment"] = relationship(back_populates="floor_plan")


class Room(Base):
    __tablename__ = "rooms"
    __table_args__ = (UniqueConstraint("apartment_id", "room_code", name="uq_apartment_room_code"),)

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    apartment_id: Mapped[str] = mapped_column(ForeignKey("apartments.id", ondelete="CASCADE"), index=True)
    room_code: Mapped[str] = mapped_column(String(64), nullable=False)
    name: Mapped[str] = mapped_column(String(255), nullable=False)
    marker_x: Mapped[float | None] = mapped_column(Float, nullable=True)
    marker_y: Mapped[float | None] = mapped_column(Float, nullable=True)
    marker_page: Mapped[int] = mapped_column(Integer, default=1)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

    apartment: Mapped["Apartment"] = relationship(back_populates="rooms")
    sensors: Mapped[list["Sensor"]] = relationship(back_populates="room")


class Sensor(Base):
    __tablename__ = "sensors"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    apartment_id: Mapped[str] = mapped_column(ForeignKey("apartments.id", ondelete="CASCADE"), index=True)
    room_id: Mapped[str | None] = mapped_column(ForeignKey("rooms.id", ondelete="SET NULL"), nullable=True)
    device_code: Mapped[str] = mapped_column(String(64), unique=True, nullable=False, index=True)
    hardware_model: Mapped[str] = mapped_column(String(120), default="GENERIC_ESP32_MULTI")
    credential_hash: Mapped[str] = mapped_column(String(255), nullable=False)
    hmac_secret: Mapped[str] = mapped_column(String(255), nullable=False)
    connection_status: Mapped[str] = mapped_column(String(32), default="OFFLINE")
    detection_status: Mapped[str] = mapped_column(String(32), default="NORMAL")
    last_communication_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    last_smoke_reading: Mapped[float | None] = mapped_column(Float, nullable=True)
    last_temp_reading: Mapped[float | None] = mapped_column(Float, nullable=True)
    last_co_reading: Mapped[float | None] = mapped_column(Float, nullable=True)
    supports_co: Mapped[bool] = mapped_column(Boolean, default=False)
    consecutive_abnormal_count: Mapped[int] = mapped_column(Integer, default=0)
    is_simulated: Mapped[bool] = mapped_column(Boolean, default=False)
    config_json: Mapped[str] = mapped_column(Text, default="{}")
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

    apartment: Mapped["Apartment"] = relationship(back_populates="sensors")
    room: Mapped["Room | None"] = relationship(back_populates="sensors")


class Robot(Base):
    __tablename__ = "robots"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    apartment_id: Mapped[str] = mapped_column(ForeignKey("apartments.id", ondelete="CASCADE"), unique=True)
    device_code: Mapped[str] = mapped_column(String(64), unique=True, nullable=False, index=True)
    credential_hash: Mapped[str] = mapped_column(String(255), nullable=False)
    hmac_secret: Mapped[str] = mapped_column(String(255), nullable=False)
    local_ip: Mapped[str | None] = mapped_column(String(64), nullable=True)
    connection_status: Mapped[str] = mapped_column(String(32), default="OFFLINE")
    operational_status: Mapped[str] = mapped_column(String(32), default="OFFLINE")
    current_task: Mapped[str | None] = mapped_column(String(255), nullable=True)
    current_event_id: Mapped[str | None] = mapped_column(String(64), nullable=True)
    last_communication_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    is_simulated: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

    apartment: Mapped["Apartment"] = relationship(back_populates="robot")


class SensorReading(Base):
    __tablename__ = "sensor_readings"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    sensor_id: Mapped[str] = mapped_column(ForeignKey("sensors.id", ondelete="CASCADE"), index=True)
    apartment_id: Mapped[str] = mapped_column(ForeignKey("apartments.id", ondelete="CASCADE"), index=True)
    room_id: Mapped[str | None] = mapped_column(ForeignKey("rooms.id", ondelete="SET NULL"), nullable=True)
    smoke_value: Mapped[float | None] = mapped_column(Float, nullable=True)
    temperature_value: Mapped[float | None] = mapped_column(Float, nullable=True)
    co_value: Mapped[float | None] = mapped_column(Float, nullable=True)
    evaluated_status: Mapped[str] = mapped_column(String(32), nullable=False)
    consecutive_count: Mapped[int] = mapped_column(Integer, default=0)
    is_simulated: Mapped[bool] = mapped_column(Boolean, default=False)
    recorded_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, index=True)


class FireEvent(Base):
    __tablename__ = "fire_events"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    event_code: Mapped[str] = mapped_column(String(64), unique=True, nullable=False, index=True)
    apartment_id: Mapped[str] = mapped_column(ForeignKey("apartments.id", ondelete="CASCADE"), index=True)
    room_id: Mapped[str | None] = mapped_column(ForeignKey("rooms.id", ondelete="SET NULL"), nullable=True)
    sensor_id: Mapped[str | None] = mapped_column(ForeignKey("sensors.id", ondelete="SET NULL"), nullable=True)
    severity: Mapped[str] = mapped_column(String(32), default="CONFIRMED")  # WARNING, CONFIRMED, SEVERE
    status: Mapped[str] = mapped_column(String(32), default="ACTIVE", index=True)  # ACTIVE, ESCALATED, RESOLVED
    trigger_reason: Mapped[str] = mapped_column(String(255), nullable=False)
    smoke_at_trigger: Mapped[float | None] = mapped_column(Float, nullable=True)
    temp_at_trigger: Mapped[float | None] = mapped_column(Float, nullable=True)
    co_at_trigger: Mapped[float | None] = mapped_column(Float, nullable=True)
    is_simulated: Mapped[bool] = mapped_column(Boolean, default=False)
    detected_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    escalation_due_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True, index=True)
    escalated_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    resolved_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    civil_defense_dispatched: Mapped[bool] = mapped_column(Boolean, default=False)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)


class RobotCommand(Base):
    __tablename__ = "robot_commands"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    event_id: Mapped[str] = mapped_column(ForeignKey("fire_events.id", ondelete="CASCADE"), index=True)
    robot_id: Mapped[str] = mapped_column(ForeignKey("robots.id", ondelete="CASCADE"), index=True)
    apartment_id: Mapped[str] = mapped_column(ForeignKey("apartments.id", ondelete="CASCADE"), index=True)
    target_room_id: Mapped[str | None] = mapped_column(ForeignKey("rooms.id", ondelete="SET NULL"), nullable=True)
    command_type: Mapped[str] = mapped_column(String(32), default="ACTIVATE")
    source_channel: Mapped[str] = mapped_column(String(32), default="CLOUD_MQTT")
    status: Mapped[str] = mapped_column(String(32), default="SENT")
    payload_json: Mapped[str] = mapped_column(Text, nullable=False)
    acknowledged_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)


class NotificationRecord(Base):
    __tablename__ = "notifications"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    apartment_id: Mapped[str | None] = mapped_column(ForeignKey("apartments.id", ondelete="CASCADE"), nullable=True)
    event_id: Mapped[str | None] = mapped_column(ForeignKey("fire_events.id", ondelete="SET NULL"), nullable=True)
    title_ar: Mapped[str] = mapped_column(String(255), nullable=False)
    title_en: Mapped[str] = mapped_column(String(255), nullable=False)
    body_ar: Mapped[str] = mapped_column(Text, nullable=False)
    body_en: Mapped[str] = mapped_column(Text, nullable=False)
    severity: Mapped[str] = mapped_column(String(32), default="INFO")
    is_read: Mapped[bool] = mapped_column(Boolean, default=False)
    push_delivered: Mapped[bool] = mapped_column(Boolean, default=False)
    is_simulated: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, index=True)


class EmergencyContact(Base):
    __tablename__ = "emergency_contacts"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    apartment_id: Mapped[str | None] = mapped_column(ForeignKey("apartments.id", ondelete="CASCADE"), nullable=True)
    name: Mapped[str] = mapped_column(String(255), nullable=False)
    relationship: Mapped[str] = mapped_column(String(120), nullable=False)
    phone: Mapped[str] = mapped_column(String(50), nullable=False)
    email: Mapped[str | None] = mapped_column(String(255), nullable=True)
    priority: Mapped[int] = mapped_column(Integer, default=1)
    notify_on_escalation: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)


class DeviceLog(Base):
    __tablename__ = "device_logs"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=new_id)
    apartment_id: Mapped[str] = mapped_column(ForeignKey("apartments.id", ondelete="CASCADE"), index=True)
    device_type: Mapped[str] = mapped_column(String(32), nullable=False)  # SENSOR / ROBOT
    device_id: Mapped[str] = mapped_column(String(64), nullable=False, index=True)
    event_type: Mapped[str] = mapped_column(String(64), nullable=False)
    message_id: Mapped[str | None] = mapped_column(String(128), nullable=True, index=True)
    payload_json: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
