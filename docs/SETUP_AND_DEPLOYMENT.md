# FLAMORA — Setup, Testing & Deployment Guide

## 1. Prerequisites
Install the following tools on your development or server machine:
- **Python 3.11+** (Backend API, Scheduler, MQTT Bridge)
- **Flutter SDK 3.24+** & **Android Studio / Android SDK (API 35)** (Android APK build)
- **Eclipse Mosquitto 2.0+** (or **EMQX**) + **OpenSSL** (Secure TLS MQTT broker)
- **PlatformIO** (VS Code extension or CLI) for flashing ESP32 boards
- **PostgreSQL 15+** (recommended for production; SQLite works out-of-the-box for local dev)

---

## 2. Backend Setup (FastAPI + Persistent 90s Escalation Scheduler)

```powershell
cd d:\Antigravity\flamora\backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
copy .env.example .env
```

Edit `.env`:
- Set a strong random `SECRET_KEY` (64+ chars).
- Keep `DATABASE_URL=sqlite+aiosqlite:///./flamora.db` for local testing, or set `postgresql+asyncpg://...` for production.
- Run unit tests:
```powershell
pytest -v
```
- Start the API server:
```powershell
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```
Verify health at `http://localhost:8000/health`.

---

## 3. MQTT Broker Setup (Mosquitto with TLS & Per-Device ACLs)

1. Generate TLS certificates (run from `d:\Antigravity\flamora\mqtt`):
```powershell
.\generate_certs.ps1 -BrokerCN "your-broker-host-or-ip"
```
2. Create broker password file:
```powershell
mosquitto_passwd -c passwd flamora_backend
mosquitto_passwd -b passwd SENSOR_001 <PROVISIONED_SENSOR_PASSWORD>
mosquitto_passwd -b passwd ROBOT_001 <PROVISIONED_ROBOT_PASSWORD>
```
3. Update `acl.conf` with each provisioned `SENSOR_XXX` and `ROBOT_XXX` and their `apartmentId` / `roomId`.
4. Start Mosquitto with `mosquitto -c mosquitto.conf -v`.
5. In `backend/.env`, set:
   - `MQTT_ENABLED=true`
   - `MQTT_BROKER_HOST=<broker_host>`
   - `MQTT_BROKER_PORT=8883`
   - `MQTT_PASSWORD=<flamora_backend_password>`

---

## 4. Android App Setup (Flutter)

```powershell
cd d:\Antigravity\flamora\mobile_app
flutter pub get
flutter analyze
flutter run
```
- When running on an **Android Emulator**, the default URL `http://10.0.2.2:8000` points directly to your host machine's FastAPI server.
- When running on a **physical Android phone**, open **Settings → Backend Server URL** in the app (or pass `--dart-define=FLAMORA_API_URL=http://<YOUR_PC_LAN_IP>:8000`).
- To build a release APK:
```powershell
flutter build apk --release
```

---

## 5. Testing in DEMO MODE (Before Hardware Connection)

1. Register an account in the FLAMORA app (default language is Arabic RTL; switchable to English LTR anytime).
2. Open **Settings → Simulation & Test Mode (DEMO MODE)**.
3. Tap **Setup Prototype** — provisions `Apt 101`, `ROOM_001`, `SENSOR_..._001`, and `ROBOT_..._001` in simulation mode (a visible **DEMO MODE** banner will appear across dashboards).
4. Tap **Simulate Confirmed Fire (3 Readings)** to verify:
   - Readings 1 & 2 trigger early warning without confirming fire.
   - Reading 3 confirms fire, creates a `FireEvent`, sends notification, dispatches robot command, and starts the **server-side 90-second escalation countdown** in **Emergency Center**.
5. Wait 90 seconds (even with the app closed!) and reopen **Emergency Center** to verify the server automatically transitioned the event to `ESCALATED` and logged emergency contact notifications.
6. Tap **Simulate Fire Cleared / Normal** to reset.
