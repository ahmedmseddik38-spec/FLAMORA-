-- FLAMORA Relational Database Schema (PostgreSQL / SQLite compatible)
-- Covers all 12 core entities with RBAC ownership isolation & auditability.

CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY,
    firebase_uid TEXT UNIQUE,
    email TEXT UNIQUE NOT NULL,
    full_name TEXT NOT NULL,
    phone TEXT,
    password_hash TEXT NOT NULL,
    preferred_language TEXT NOT NULL DEFAULT 'ar',
    notifications_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    sound_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    vibration_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    critical_alerts_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    sms_alerts_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    fcm_token TEXT,
    role TEXT NOT NULL DEFAULT 'owner',
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS apartments (
    id TEXT PRIMARY KEY,
    owner_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    building_name TEXT NOT NULL,
    address TEXT NOT NULL,
    city TEXT NOT NULL,
    apartment_number TEXT NOT NULL,
    floor_number TEXT NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS floor_plans (
    id TEXT PRIMARY KEY,
    apartment_id TEXT UNIQUE NOT NULL REFERENCES apartments(id) ON DELETE CASCADE,
    file_name TEXT NOT NULL,
    storage_path TEXT NOT NULL,
    mime_type TEXT NOT NULL DEFAULT 'application/pdf',
    file_size_bytes INTEGER NOT NULL,
    sha256_checksum TEXT NOT NULL,
    page_count INTEGER NOT NULL DEFAULT 1,
    uploaded_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS rooms (
    id TEXT PRIMARY KEY,
    apartment_id TEXT NOT NULL REFERENCES apartments(id) ON DELETE CASCADE,
    room_code TEXT NOT NULL,
    name TEXT NOT NULL,
    marker_x REAL,
    marker_y REAL,
    marker_page INTEGER NOT NULL DEFAULT 1,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(apartment_id, room_code)
);

CREATE TABLE IF NOT EXISTS sensors (
    id TEXT PRIMARY KEY,
    apartment_id TEXT NOT NULL REFERENCES apartments(id) ON DELETE CASCADE,
    room_id TEXT REFERENCES rooms(id) ON DELETE SET NULL,
    device_code TEXT UNIQUE NOT NULL,
    hardware_model TEXT NOT NULL DEFAULT 'GENERIC_ESP32_MULTI',
    credential_hash TEXT NOT NULL,
    hmac_secret TEXT NOT NULL,
    connection_status TEXT NOT NULL DEFAULT 'OFFLINE',
    detection_status TEXT NOT NULL DEFAULT 'NORMAL',
    last_communication_at TIMESTAMP,
    last_smoke_reading REAL,
    last_temp_reading REAL,
    last_co_reading REAL,
    supports_co BOOLEAN NOT NULL DEFAULT FALSE,
    consecutive_abnormal_count INTEGER NOT NULL DEFAULT 0,
    is_simulated BOOLEAN NOT NULL DEFAULT FALSE,
    -- Configurable per-device thresholds (never hardcoded as universal)
    config_json TEXT NOT NULL DEFAULT '{}',
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS robots (
    id TEXT PRIMARY KEY,
    apartment_id TEXT UNIQUE NOT NULL REFERENCES apartments(id) ON DELETE CASCADE,
    device_code TEXT UNIQUE NOT NULL,
    credential_hash TEXT NOT NULL,
    hmac_secret TEXT NOT NULL,
    local_ip TEXT,
    connection_status TEXT NOT NULL DEFAULT 'OFFLINE',
    operational_status TEXT NOT NULL DEFAULT 'OFFLINE',
    current_task TEXT,
    current_event_id TEXT,
    last_communication_at TIMESTAMP,
    is_simulated BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS sensor_readings (
    id TEXT PRIMARY KEY,
    sensor_id TEXT NOT NULL REFERENCES sensors(id) ON DELETE CASCADE,
    apartment_id TEXT NOT NULL REFERENCES apartments(id) ON DELETE CASCADE,
    room_id TEXT REFERENCES rooms(id) ON DELETE SET NULL,
    smoke_value REAL,
    temperature_value REAL,
    co_value REAL,
    evaluated_status TEXT NOT NULL,
    consecutive_count INTEGER NOT NULL DEFAULT 0,
    is_simulated BOOLEAN NOT NULL DEFAULT FALSE,
    recorded_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS fire_events (
    id TEXT PRIMARY KEY,
    event_code TEXT UNIQUE NOT NULL,
    apartment_id TEXT NOT NULL REFERENCES apartments(id) ON DELETE CASCADE,
    room_id TEXT REFERENCES rooms(id) ON DELETE SET NULL,
    sensor_id TEXT REFERENCES sensors(id) ON DELETE SET NULL,
    severity TEXT NOT NULL DEFAULT 'CONFIRMED',
    status TEXT NOT NULL DEFAULT 'ACTIVE',
    trigger_reason TEXT NOT NULL,
    smoke_at_trigger REAL,
    temp_at_trigger REAL,
    co_at_trigger REAL,
    is_simulated BOOLEAN NOT NULL DEFAULT FALSE,
    detected_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    escalation_due_at TIMESTAMP,
    escalated_at TIMESTAMP,
    resolved_at TIMESTAMP,
    civil_defense_dispatched BOOLEAN NOT NULL DEFAULT FALSE,
    notes TEXT
);

CREATE TABLE IF NOT EXISTS robot_commands (
    id TEXT PRIMARY KEY,
    event_id TEXT NOT NULL REFERENCES fire_events(id) ON DELETE CASCADE,
    robot_id TEXT NOT NULL REFERENCES robots(id) ON DELETE CASCADE,
    apartment_id TEXT NOT NULL REFERENCES apartments(id) ON DELETE CASCADE,
    target_room_id TEXT REFERENCES rooms(id) ON DELETE SET NULL,
    command_type TEXT NOT NULL DEFAULT 'ACTIVATE',
    source_channel TEXT NOT NULL DEFAULT 'CLOUD_MQTT',
    status TEXT NOT NULL DEFAULT 'SENT',
    payload_json TEXT NOT NULL,
    acknowledged_at TIMESTAMP,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS notifications (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    apartment_id TEXT REFERENCES apartments(id) ON DELETE CASCADE,
    event_id TEXT REFERENCES fire_events(id) ON DELETE SET NULL,
    title_ar TEXT NOT NULL,
    title_en TEXT NOT NULL,
    body_ar TEXT NOT NULL,
    body_en TEXT NOT NULL,
    severity TEXT NOT NULL DEFAULT 'INFO',
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    push_delivered BOOLEAN NOT NULL DEFAULT FALSE,
    is_simulated BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS emergency_contacts (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    apartment_id TEXT REFERENCES apartments(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    relationship TEXT NOT NULL,
    phone TEXT NOT NULL,
    email TEXT,
    priority INTEGER NOT NULL DEFAULT 1,
    notify_on_escalation BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS device_logs (
    id TEXT PRIMARY KEY,
    apartment_id TEXT NOT NULL REFERENCES apartments(id) ON DELETE CASCADE,
    device_type TEXT NOT NULL,
    device_id TEXT NOT NULL,
    event_type TEXT NOT NULL,
    message_id TEXT,
    payload_json TEXT,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_apartments_owner ON apartments(owner_id);
CREATE INDEX IF NOT EXISTS idx_sensors_apartment ON sensors(apartment_id);
CREATE INDEX IF NOT EXISTS idx_readings_sensor_time ON sensor_readings(sensor_id, recorded_at);
CREATE INDEX IF NOT EXISTS idx_events_status_due ON fire_events(status, escalation_due_at);
CREATE INDEX IF NOT EXISTS idx_notifications_user ON notifications(user_id, created_at);
CREATE INDEX IF NOT EXISTS idx_device_logs_msg ON device_logs(device_id, message_id);
