# FLAMORA — Hardware, Calibration, Offline LAN & Firebase Guide

## 1. Connecting Real ESP32 Devices (LIVE MODE)

### Step A: Provision Devices via App or Backend
1. Create an Apartment and at least one Room (e.g., `ROOM_001`) in **My Apartments**.
2. In **Sensors Dashboard**, tap **Register ESP32 Sensor**, select the apartment and room, and enter `SENSOR_001`.
3. In **Robot Dashboard**, tap **Register Apartment Robot** and enter `ROBOT_001` plus the robot's LAN IP (DHCP reservation recommended on the apartment router).
4. Record the generated `mqtt_username`, `mqtt_password`, and `hmac_secret`.
5. Add both credentials to the Mosquitto `passwd` file and `acl.conf`.

### Step B: Flash Sensor ESP32 (`firmware/sensor_esp32`)
1. Open `d:\Antigravity\flamora\firmware\sensor_esp32\include\config.h`.
2. Fill in:
   - `WIFI_SSID` / `WIFI_PASSWORD`
   - `APARTMENT_ID`, `ROOM_ID`, `SENSOR_ID`
   - `MQTT_BROKER_HOST`, `MQTT_USERNAME`, `MQTT_PASSWORD`
   - `DEVICE_HMAC_SECRET` and `LOCAL_SHARED_HMAC_SECRET`
   - `ROBOT_LOCAL_MDNS` (`flamora-robot-<apartmentId>.local`) and `ROBOT_LOCAL_FALLBACK_IP`
   - `FLAMORA_ROOT_CA` (contents of `mqtt/certs/ca.crt`)
3. Calibrate `SensorThresholds` for your exact hardware sensors (see Section 2).
4. Flash with PlatformIO: `pio run --target upload`.

### Step C: Flash Robot Communication Interface (`firmware/robot_interface_esp32`)
1. Open `d:\Antigravity\flamora\firmware\robot_interface_esp32\include\config.h` and fill in matching apartment/robot credentials and `LOCAL_SHARED_HMAC_SECRET`.
2. Implement `onRobotActivateRequested(eventId, apartmentId, targetRoom)` in your existing robot sketch/module to invoke your existing autonomous navigation & firefighting routine without modifying motor-control algorithms.
3. Call `flamoraReportRobotStatus(...)` at each phase:
   `COMMAND_RECEIVED` → `ROBOT_ACTIVATED` → `MOVING` → `ARRIVED` → `EXTINGUISHING` → `COMPLETED` (or `FAILED`).
4. Flash with PlatformIO: `pio run --target upload`.

---

## 2. Sensor Calibration & Fire Detection Rules

- **No Universal Thresholds**: Optical smoke chambers, MQ-2 gas sensors, thermistors, DS18B20 probes, and CO sensors produce very different baseline values depending on ADC wiring, room size, and sensor aging. Always calibrate `smokeWarning`, `smokeFire`, `smokeSevere`, `tempWarningC`, `tempFireC`, `tempSevereC`, and fault bounds (`smokeFaultMin/Max`, `tempFaultMinC/MaxC`) per device using real datasheet curves and clean-air baseline sampling.
- **3-Consecutive-Reading Confirmation**: Standard fire events require `3` consecutive qualifying readings (`consecutiveAbnormalCount >= 3`). Returning to normal resets the counter.
- **Immediate Severe Bypass**: Severe thresholds (`smokeSevere` or `tempSevereC`) trigger local alarm, immediate warning/notification, and robot activation without waiting for 3 readings.
- **CO Rule**: CO readings alone NEVER confirm a fire; if `SUPPORTS_CO_SENSOR` is enabled, elevated CO raises an auxiliary `WARNING` only.

---

## 3. Internet Outage & Local LAN Behavior

- **What continues working without internet**:
  1. Sensor ESP32 continues local fire evaluation, 3-reading confirmation, and local buzzer/LED alarm.
  2. Sensor ESP32 activates the Robot ESP32 directly over the apartment Wi-Fi LAN via `POST http://<robot>/api/v1/activate` signed with HMAC-SHA256 (`X-Flamora-Signature`) and protected by `event_id` + `nonce` deduplication.
  3. Unsent cloud telemetry/events are buffered in ESP32 `LittleFS` (`/offline_events.jsonl`) and flushed when MQTT reconnects.
- **What is NOT available during a complete internet outage**:
  - Remote FCM push notifications to the owner's phone outside the home, remote dashboard updates, and external Civil Defense / SMS gateway dispatches cannot occur until internet connectivity is restored.

---

## 4. Firebase Auth & Push Notifications (FCM) Setup

1. Create a Firebase project at https://console.firebase.google.com.
2. Add an Android app with package name `com.flamora.app` and download `google-services.json` into `mobile_app/android/app/google-services.json`.
3. Uncomment `id "com.google.gms.google-services"` in `mobile_app/android/app/build.gradle`.
4. Generate a Firebase Admin service account JSON key, save it as `backend/firebase-service-account.json`, and set `FIREBASE_ENABLED=true` in `backend/.env`.
5. **Android Notification Behavior Note**: Sound playback, heads-up critical banners, and background wakeups depend on the user granting `POST_NOTIFICATIONS` on Android 13+ and device-level battery optimization / Do Not Disturb settings.
