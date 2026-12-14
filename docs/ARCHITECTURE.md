# FLAMORA — System Architecture & Technical Design

## 1. System Overview

**FLAMORA** is a Smart Fire Protection and Emergency Response System for residential apartments. It integrates:
1. **Independent Room Fire Sensors (ESP32)** — continuous local sensing, 3-consecutive-reading confirmation, immediate severe-indicator bypass, local buzzer alarm, direct LAN robot activation, and cloud MQTT telemetry/event reporting.
2. **Firefighting Robot Interface (ESP32)** — thin communication adapter around the existing independent robot control program; accepts authenticated commands over both local LAN (offline-resilient) and cloud MQTT, deduplicates commands, and streams execution statuses (`COMMAND_RECEIVED` → `COMPLETED` / `FAILED`).
3. **Cloud Backend (Python FastAPI + PostgreSQL/SQLite + Persistent Scheduler)** — device message validation, RBAC-enforced REST + WebSocket APIs, persistent **90-second escalation timer**, FCM push notifications, encrypted PDF floor-plan storage, audit/device logs, and a clearly isolated **DEMO MODE** simulator.
4. **Secure MQTT Broker (Mosquitto / EMQX)** — TLS-encrypted transport, per-device credentials, and topic-level ACL authorization.
5. **Android Mobile Application (Flutter)** — Arabic-first (RTL default) + English (LTR) minimal dark-navy interface for apartment owners, interactive PDF floor-plan room/sensor mapping, real-time monitoring, emergency center, and push alerts.

---

## 2. End-to-End Architecture

```
+-----------------------------------------------------------------------------+
|                        APARTMENT LOCAL NETWORK (LAN)                        |
|                                                                             |
|  +-------------------------+   Authenticated Local HTTP/UDP  +------------+ |
|  | ESP32 Sensor Unit(s)    | ==============================> | ESP32      | |
|  | - Smoke / Temp / CO     |   POST /api/v1/activate         | Robot      | |
|  | - 3-Reading Confirm     |   (HMAC-SHA256 + Event ID)      | Interface  | |
|  | - Severe Bypass         | <============================== | (Wraps     | |
|  | - Local Buzzer & Queue  |   ACK (COMMAND_RECEIVED)        | Existing   | |
|  +-----------+-------------+                                 | Robot App) | |
|              |                                               +------+-----+ |
|              | TLS MQTT (Over Apartment Router)                     |       |
+--------------|------------------------------------------------------|-------+
               |                                                      |
               v                                                      v
+-----------------------------------------------------------------------------+
|                             CLOUD INFRASTRUCTURE                            |
|                                                                             |
|  +-----------------------------------------------------------------------+  |
|  | Secure MQTT Broker (Mosquitto / EMQX) — TLS 8883 + Per-Device ACLs    |  |
|  +----------------------------------+------------------------------------+  |
|                                     |                                       |
|                                     v                                       |
|  +-----------------------------------------------------------------------+  |
|  | FastAPI Backend Server                                                |  |
|  | - MQTT Subscriber & Command Publisher                                 |  |
|  | - 3-Reading Audit & Event Deduplication                               |  |
|  | - Persistent 90-Second Escalation Scheduler (DB-backed)               |  |
|  | - RBAC + Firebase Auth / JWT Verification                             |  |
|  | - Encrypted/Access-Controlled PDF Floor Plan Storage                  |  |
|  | - WebSocket Real-Time Updates + FCM Push Dispatcher                   |  |
|  | - Isolated DEMO MODE Simulator                                        |  |
|  +--------+----------------------------------------------+---------------+  |
|           |                                              |                  |
|           v                                              v                  |
|  +------------------------+                  +---------------------------+  |
|  | Relational Database    |                  | Firebase Cloud Messaging  |  |
|  | (PostgreSQL / SQLite)  |                  | (FCM Critical Alerts)     |  |
|  | / Firestore Adapter    |                  +-------------+-------------+  |
|  +------------------------+                                |                |
+------------------------------------------------------------|----------------+
                                                             |
                                                             v
                                              +----------------------------+
                                              | FLAMORA Android App        |
                                              | (Flutter — AR RTL / EN LTR)|
                                              +----------------------------+
```

---

## 3. Dual-Path Fire Confirmation & Robot Activation Flow

1. **Detection (Sensor ESP32)**:
   - Reads configured sensors continuously (Smoke, Temperature, optional CO).
   - Evaluates configurable per-device thresholds and sensor fault bounds (`SENSOR_ERROR`).
   - CO alone does **not** confirm fire; it only raises `WARNING` or assists multi-sensor evaluation.
   - **Severe Threshold**: Immediately triggers local alarm + warning event without waiting 3 readings (and optionally immediate escalation).
   - **Standard Threshold**: Increments `consecutive_abnormal_count`. At `3` consecutive qualifying readings, sets state to `FIRE_ALERT`, generates deterministic/UUID `event_id`, and latches the fire state until cleared.
2. **Immediate Local Robot Activation (Internet-Independent)**:
   - Sensor ESP32 sends `POST http://<robot_ip>/api/v1/activate` signed with HMAC-SHA256 (`apartment_id`, `room_id`, `sensor_id`, `event_id`, `timestamp`, `nonce`).
   - Robot Interface verifies HMAC, timestamp window, apartment ownership, and `event_id` deduplication cache, responds with HTTP 200 `COMMAND_RECEIVED`, and invokes `onRobotActivateRequested()` in the existing robot program.
3. **Simultaneous Cloud Reporting**:
   - Sensor publishes to `flamora/apartments/{apartmentId}/rooms/{roomId}/events`.
   - If internet is down, Sensor queues the event in flash (`LittleFS`) and keeps local alarm + local robot operation running.
4. **Cloud Fire Workflow & 90-Second Server-Side Timer**:
   - Backend validates payload, creates `FireEvent` (or correlates with existing `event_id`), records `SensorReading`, sends immediate bilingual FCM push notification (`CRITICAL` channel), sends cloud MQTT `ACTIVATE` fallback command to robot (safely deduplicated by robot if already activated locally), and persists a **90-second escalation deadline** (`escalation_due_at`) in the database.
   - The server-side scheduler survives mobile app closure, mobile network loss, and backend restarts.
   - If the fire resolves before 90 seconds (readings return to normal and verification completes), the event transitions to `RESOLVED` and the timer is cancelled.
   - If the fire remains active at 90 seconds (or severe immediate escalation is triggered), backend marks event `ESCALATED`, dispatches critical FCM alerts, notifies all configured `EmergencyContacts` via configured channels, logs all actions, and invokes the pluggable `CivilDefenseGateway` (disabled/stubbed by default until officially authorized credentials are configured).

---

## 4. Directory Structure

```text
flamora/
├── docs/
│   ├── ARCHITECTURE.md
│   ├── SETUP_AND_DEPLOYMENT.md
│   └── HARDWARE_AND_FIREBASE_GUIDE.md
├── mqtt/
│   ├── mosquitto.conf
│   ├── acl.conf
│   ├── passwd.example
│   ├── emqx_acl_reference.conf
│   └── generate_certs.ps1
├── backend/
│   ├── requirements.txt
│   ├── .env.example
│   ├── schema.sql
│   ├── app/
│   │   ├── main.py
│   │   ├── config.py
│   │   ├── database.py
│   │   ├── models.py
│   │   ├── schemas.py
│   │   ├── security.py
│   │   ├── mqtt_service.py
│   │   ├── escalation_scheduler.py
│   │   ├── notification_service.py
│   │   ├── fire_logic.py
│   │   ├── simulator.py
│   │   ├── websocket_manager.py
│   │   └── routers/
│   │       ├── auth.py
│   │       ├── apartments.py
│   │       ├── rooms.py
│   │       ├── floor_plans.py
│   │       ├── sensors.py
│   │       ├── robots.py
│   │       ├── emergencies.py
│   │       ├── notifications.py
│   │       ├── contacts.py
│   │       └── simulation.py
│   └── tests/
│       └── test_fire_and_escalation.py
├── firmware/
│   ├── sensor_esp32/
│   │   ├── platformio.ini
│   │   ├── include/config.h
│   │   └── src/main.cpp
│   └── robot_interface_esp32/
│       ├── platformio.ini
│       ├── include/config.h
│       ├── include/robot_hook.h
│       └── src/main.cpp
└── mobile_app/
    ├── pubspec.yaml
    ├── android/app/src/main/AndroidManifest.xml
    ├── android/app/build.gradle
    └── lib/
        ├── main.dart
        ├── core/
        │   ├── theme/app_theme.dart
        │   ├── l10n/app_localizations.dart
        │   ├── config/app_config.dart
        │   └── utils/validators.dart
        ├── models/
        │   └── models.dart
        ├── services/
        │   ├── api_service.dart
        │   ├── websocket_service.dart
        │   ├── notification_service.dart
        │   └── storage_service.dart
        ├── providers/
        │   └── app_state.dart
        └── screens/
            ├── splash_screen.dart
            ├── onboarding_screen.dart
            ├── auth_screen.dart
            ├── main_shell.dart
            ├── home_dashboard_screen.dart
            ├── my_apartments_screen.dart
            ├── apartment_details_screen.dart
            ├── floor_plan_viewer_screen.dart
            ├── sensors_dashboard_screen.dart
            ├── robot_dashboard_screen.dart
            ├── emergency_center_screen.dart
            ├── notifications_history_screen.dart
            └── settings_screen.dart
```
