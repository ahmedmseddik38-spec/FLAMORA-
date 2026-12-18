from datetime import datetime
from typing import Any
from pydantic import BaseModel, EmailStr, Field


# --- Auth & User ---
class RegisterRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)
    full_name: str = Field(min_length=2, max_length=120)
    phone: str | None = None
    preferred_language: str = Field(default="ar", pattern="^(ar|en)$")


class LoginRequest(BaseModel):
    email: EmailStr
    password: str


class FirebaseLoginRequest(BaseModel):
    id_token: str
    full_name: str | None = None
    preferred_language: str = "ar"


class ForgotPasswordRequest(BaseModel):
    email: EmailStr


class UserUpdateRequest(BaseModel):
    full_name: str | None = None
    phone: str | None = None
    preferred_language: str | None = Field(default=None, pattern="^(ar|en)$")
    notifications_enabled: bool | None = None
    sound_enabled: bool | None = None
    vibration_enabled: bool | None = None
    critical_alerts_enabled: bool | None = None
    sms_alerts_enabled: bool | None = None
    fcm_token: str | None = None


class UserOut(BaseModel):
    id: str
    email: str
    full_name: str
    phone: str | None
    preferred_language: str
    notifications_enabled: bool
    sound_enabled: bool
    vibration_enabled: bool
    critical_alerts_enabled: bool
    sms_alerts_enabled: bool
    role: str
    created_at: datetime

    model_config = {"from_attributes": True}


class AuthResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserOut


# --- Apartments & FloorPlans & Rooms ---
class ApartmentCreate(BaseModel):
    name: str = Field(min_length=1, max_length=255)
    building_name: str = Field(min_length=1, max_length=255)
    address: str = Field(min_length=1, max_length=500)
    city: str = Field(min_length=1, max_length=120)
    apartment_number: str = Field(min_length=1, max_length=50)
    floor_number: str = Field(min_length=1, max_length=50)


class ApartmentUpdate(BaseModel):
    name: str | None = None
    building_name: str | None = None
    address: str | None = None
    city: str | None = None
    apartment_number: str | None = None
    floor_number: str | None = None


class FloorPlanOut(BaseModel):
    id: str
    apartment_id: str
    file_name: str
    file_size_bytes: int
    page_count: int
    uploaded_at: datetime

    model_config = {"from_attributes": True}


class RoomCreate(BaseModel):
    room_code: str = Field(min_length=2, max_length=64)
    name: str = Field(min_length=1, max_length=255)
    marker_x: float | None = Field(default=None, ge=0.0, le=1.0)
    marker_y: float | None = Field(default=None, ge=0.0, le=1.0)
    marker_page: int = Field(default=1, ge=1)


class RoomUpdate(BaseModel):
    room_code: str | None = None
    name: str | None = None
    marker_x: float | None = Field(default=None, ge=0.0, le=1.0)
    marker_y: float | None = Field(default=None, ge=0.0, le=1.0)
    marker_page: int | None = Field(default=None, ge=1)


class RoomOut(BaseModel):
    id: str
    apartment_id: str
    room_code: str
    name: str
    marker_x: float | None
    marker_y: float | None
    marker_page: int
    created_at: datetime

    model_config = {"from_attributes": True}


class ApartmentOut(BaseModel):
    id: str
    owner_id: str
    name: str
    building_name: str
    address: str
    city: str
    apartment_number: str
    floor_number: str
    created_at: datetime
    floor_plan: FloorPlanOut | None = None
    rooms: list[RoomOut] = []

    model_config = {"from_attributes": True}


# --- Sensors & Robots ---
class SensorThresholdConfig(BaseModel):
    """Configurable per-device thresholds; never hardcoded as universal constants."""
    smoke_warning: float | None = None
    smoke_fire: float | None = None
    smoke_severe: float | None = None
    temp_warning_c: float | None = None
    temp_fire_c: float | None = None
    temp_severe_c: float | None = None
    co_warning_ppm: float | None = None
    smoke_fault_min: float | None = None
    smoke_fault_max: float | None = None
    temp_fault_min_c: float | None = None
    temp_fault_max_c: float | None = None
    smoke_calibration_offset: float = 0.0
    temp_calibration_offset_c: float = 0.0
    co_calibration_offset_ppm: float = 0.0
    confirmation_readings_required: int = Field(default=3, ge=1, le=10)


class SensorCreate(BaseModel):
    apartment_id: str
    room_id: str | None = None
    device_code: str = Field(min_length=3, max_length=64)
    hardware_model: str = "GENERIC_ESP32_MULTI"
    supports_co: bool = False
    config: SensorThresholdConfig = Field(default_factory=SensorThresholdConfig)


class SensorUpdate(BaseModel):
    room_id: str | None = None
    hardware_model: str | None = None
    supports_co: bool | None = None
    config: SensorThresholdConfig | None = None


class SensorOut(BaseModel):
    id: str
    apartment_id: str
    room_id: str | None
    device_code: str
    hardware_model: str
    connection_status: str
    detection_status: str
    last_communication_at: datetime | None
    last_smoke_reading: float | None
    last_temp_reading: float | None
    last_co_reading: float | None
    supports_co: bool
    consecutive_abnormal_count: int
    is_simulated: bool
    config_json: str

    model_config = {"from_attributes": True}


class SensorProvisionResponse(BaseModel):
    sensor: SensorOut
    mqtt_username: str
    mqtt_password: str
    hmac_secret: str


class SensorTelemetryIn(BaseModel):
    message_id: str
    device_code: str
    apartment_id: str
    room_id: str | None = None
    smoke_value: float | None = None
    temperature_value: float | None = None
    co_value: float | None = None
    sensor_fault: bool = False
    local_robot_activated: bool = False
    event_code: str | None = None
    timestamp: datetime | None = None
    is_simulated: bool = False


class RobotRegister(BaseModel):
    apartment_id: str
    device_code: str = Field(min_length=3, max_length=64)
    local_ip: str | None = None


class RobotOut(BaseModel):
    id: str
    apartment_id: str
    device_code: str
    local_ip: str | None
    connection_status: str
    operational_status: str
    current_task: str | None
    current_event_id: str | None
    last_communication_at: datetime | None
    is_simulated: bool

    model_config = {"from_attributes": True}


class RobotProvisionResponse(BaseModel):
    robot: RobotOut
    mqtt_username: str
    mqtt_password: str
    hmac_secret: str


class RobotStatusIn(BaseModel):
    message_id: str
    device_code: str
    apartment_id: str
    event_code: str | None = None
    status: str = Field(
        pattern="^(COMMAND_RECEIVED|ROBOT_ACTIVATED|MOVING|ARRIVED|EXTINGUISHING|COMPLETED|FAILED|OFFLINE|IDLE)$"
    )
    task_description: str | None = None
    timestamp: datetime | None = None
    is_simulated: bool = False


# --- Fire Events, Notifications, Emergency Contacts ---
class FireEventOut(BaseModel):
    id: str
    event_code: str
    apartment_id: str
    room_id: str | None
    sensor_id: str | None
    severity: str
    status: str
    trigger_reason: str
    smoke_at_trigger: float | None
    temp_at_trigger: float | None
    co_at_trigger: float | None
    is_simulated: bool
    detected_at: datetime
    escalation_due_at: datetime | None
    escalated_at: datetime | None
    resolved_at: datetime | None
    civil_defense_dispatched: bool
    notes: str | None

    model_config = {"from_attributes": True}


class FireResolveRequest(BaseModel):
    notes: str | None = None


class NotificationOut(BaseModel):
    id: str
    user_id: str
    apartment_id: str | None
    event_id: str | None
    title_ar: str
    title_en: str
    body_ar: str
    body_en: str
    severity: str
    is_read: bool
    push_delivered: bool
    is_simulated: bool
    created_at: datetime

    model_config = {"from_attributes": True}


class EmergencyContactCreate(BaseModel):
    apartment_id: str | None = None
    name: str = Field(min_length=1, max_length=255)
    relationship: str = Field(min_length=1, max_length=120)
    phone: str = Field(min_length=5, max_length=50)
    email: EmailStr | None = None
    priority: int = Field(default=1, ge=1, le=10)
    notify_on_escalation: bool = True


class EmergencyContactOut(BaseModel):
    id: str
    user_id: str
    apartment_id: str | None
    name: str
    relationship: str
    phone: str
    email: str | None
    priority: int
    notify_on_escalation: bool
    created_at: datetime

    model_config = {"from_attributes": True}


class DashboardSummaryOut(BaseModel):
    total_apartments: int
    total_sensors: int
    connected_sensors: int
    offline_sensors: int
    active_fire_events: int
    unread_notifications: int
    robots: list[RobotOut]
    recent_events: list[FireEventOut]
    recent_notifications: list[NotificationOut]
    simulation_active: bool


class SimulationTriggerRequest(BaseModel):
    apartment_id: str | None = None
    room_id: str | None = None
    scenario: str = Field(
        default="CONFIRM_FIRE",
        pattern="^(NORMAL_READING|WARNING_READING|CONFIRM_FIRE|SEVERE_FIRE|CLEAR_FIRE|ROBOT_SEQUENCE)$",
    )
    extra: dict[str, Any] = Field(default_factory=dict)
