#include <Arduino.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <ESPmDNS.h>
#include <PubSubClient.h>
#include <ArduinoJson.h>
#include <LittleFS.h>
#include <mbedtls/md.h>
#include <time.h>

#include "config.h"

WiFiClientSecure tlsClient;
PubSubClient mqttClient(tlsClient);
SensorThresholds thresholds;

int consecutiveAbnormalCount = 0;
bool fireLatched = false;
String activeEventId = "";
unsigned long lastTelemetryMs = 0;
unsigned long msgCounter = 0;

static const char* OFFLINE_QUEUE_PATH = "/offline_events.jsonl";

String computeHmacSha256Hex(const String& key, const String& data) {
    byte hmacResult[32];
    mbedtls_md_context_t ctx;
    mbedtls_md_init(&ctx);
    mbedtls_md_setup(&ctx, mbedtls_md_info_from_type(MBEDTLS_MD_SHA256), 1);
    mbedtls_md_hmac_starts(&ctx, reinterpret_cast<const unsigned char*>(key.c_str()), key.length());
    mbedtls_md_hmac_update(&ctx, reinterpret_cast<const unsigned char*>(data.c_str()), data.length());
    mbedtls_md_hmac_finish(&ctx, hmacResult);
    mbedtls_md_free(&ctx);

    char hexBuf[65];
    for (int i = 0; i < 32; i++) {
        sprintf(hexBuf + (i * 2), "%02x", hmacResult[i]);
    }
    hexBuf[64] = '\0';
    return String(hexBuf);
}

String getIsoTimestamp() {
    struct tm timeinfo;
    if (getLocalTime(&timeinfo, 50)) {
        char buf[32];
        strftime(buf, sizeof(buf), "%Y-%m-%dT%H:%M:%SZ", &timeinfo);
        return String(buf);
    }
    // Fallback monotonic tag when NTP is unreachable during internet outage
    return String("1970-01-01T00:00:00Z");
}

String nextMessageId() {
    msgCounter++;
    return String(SENSOR_ID) + "-" + String(millis()) + "-" + String(msgCounter);
}

void setLocalAlarm(bool active) {
    digitalWrite(PIN_LOCAL_BUZZER, active ? HIGH : LOW);
    digitalWrite(PIN_STATUS_LED, active ? HIGH : LOW);
}

// Reads physical sensors (replace temperature/CO scaling with your calibrated sensor driver)
void readHardwareSensors(float& smokeVal, float& tempC, float& coPpm, bool& sensorFault) {
    int rawSmoke = analogRead(PIN_SMOKE_ADC);
    int rawTemp  = analogRead(PIN_TEMP_ADC);
    smokeVal = static_cast<float>(rawSmoke);

    // Example linear thermistor/LM35 placeholder conversion — calibrate for your hardware
    float voltage = (rawTemp / 4095.0f) * 3.3f;
    tempC = voltage * 100.0f;

    coPpm = SUPPORTS_CO_SENSOR ? ((analogRead(PIN_CO_ADC) / 4095.0f) * 500.0f) : 0.0f;

    sensorFault = isnan(smokeVal) || isnan(tempC) ||
                  smokeVal < thresholds.smokeFaultMin || smokeVal > thresholds.smokeFaultMax ||
                  tempC < thresholds.tempFaultMinC || tempC > thresholds.tempFaultMaxC;
}

// CRITICAL: Direct Sensor -> Robot activation over local apartment LAN (no cloud required)
bool activateRobotOverLocalLan(const String& eventId) {
    if (WiFi.status() != WL_CONNECTED) {
        Serial.println("[LOCAL] WiFi disconnected; cannot reach robot over LAN.");
        return false;
    }

    String targetHost = ROBOT_LOCAL_FALLBACK_IP;
    IPAddress resolvedIp = MDNS.queryHost(ROBOT_LOCAL_MDNS);
    if (resolvedIp != IPAddress(0, 0, 0, 0)) {
        targetHost = resolvedIp.toString();
    }

    String url = "http://" + targetHost + ":" + String(ROBOT_LOCAL_PORT) + "/api/v1/activate";
    String ts = getIsoTimestamp();
    String nonce = nextMessageId();

    JsonDocument doc;
    doc["command"]      = "ACTIVATE";
    doc["event_id"]     = eventId;
    doc["apartment_id"] = APARTMENT_ID;
    doc["target_room"]  = ROOM_ID;
    doc["sensor_id"]    = SENSOR_ID;
    doc["timestamp"]    = ts;
    doc["nonce"]        = nonce;

    String body;
    serializeJson(doc, body);
    String canonical = String(APARTMENT_ID) + "|" + eventId + "|" + ROOM_ID + "|" + nonce;
    String signature = computeHmacSha256Hex(LOCAL_SHARED_HMAC_SECRET, canonical);

    for (int attempt = 1; attempt <= 3; attempt++) {
        WiFiClient localClient;
        HTTPClient http;
        http.setTimeout(2500);
        if (http.begin(localClient, url)) {
            http.addHeader("Content-Type", "application/json");
            http.addHeader("X-Flamora-Signature", signature);
            int code = http.POST(body);
            String resp = http.getString();
            http.end();
            if (code >= 200 && code < 300) {
                Serial.printf("[LOCAL] Robot ACK received (%d): %s\n", code, resp.c_str());
                return true;
            }
            Serial.printf("[LOCAL] Attempt %d failed HTTP %d\n", attempt, code);
        }
        delay(250);
    }
    return false;
}

void queueOfflineEvent(const String& topic, const String& payload) {
    File f = LittleFS.open(OFFLINE_QUEUE_PATH, FILE_APPEND);
    if (!f) return;
    JsonDocument wrap;
    wrap["topic"] = topic;
    wrap["payload"] = payload;
    String line;
    serializeJson(wrap, line);
    f.println(line);
    f.close();
}

void flushOfflineEvents() {
    if (!mqttClient.connected() || !LittleFS.exists(OFFLINE_QUEUE_PATH)) return;
    File f = LittleFS.open(OFFLINE_QUEUE_PATH, FILE_READ);
    if (!f) return;

    String remaining = "";
    while (f.available()) {
        String line = f.readStringUntil('\n');
        line.trim();
        if (line.isEmpty()) continue;
        JsonDocument wrap;
        if (deserializeJson(wrap, line) == DeserializationError::Ok) {
            const char* topic = wrap["topic"];
            const char* payload = wrap["payload"];
            if (!mqttClient.publish(topic, payload, false)) {
                remaining += line + "\n";
            }
        }
    }
    f.close();
    LittleFS.remove(OFFLINE_QUEUE_PATH);
    if (!remaining.isEmpty()) {
        File w = LittleFS.open(OFFLINE_QUEUE_PATH, FILE_WRITE);
        if (w) { w.print(remaining); w.close(); }
    }
}

void publishOrQueueMqtt(const String& topic, JsonDocument& doc) {
    String msgId = doc["message_id"].as<String>();
    String canonical = String(SENSOR_ID) + "|" + String(APARTMENT_ID) + "|" + msgId;
    doc["signature"] = computeHmacSha256Hex(DEVICE_HMAC_SECRET, canonical);

    String payload;
    serializeJson(doc, payload);
    if (mqttClient.connected() && mqttClient.publish(topic.c_str(), payload.c_str(), false)) {
        return;
    }
    queueOfflineEvent(topic, payload);
}

void ensureConnections() {
    if (WiFi.status() != WL_CONNECTED) {
        WiFi.reconnect();
        return;
    }
    if (!mqttClient.connected()) {
        String clientId = String("flamora_sensor_") + SENSOR_ID;
        if (mqttClient.connect(clientId.c_str(), MQTT_USERNAME, MQTT_PASSWORD)) {
            Serial.println("[MQTT] Connected to broker over TLS.");
            flushOfflineEvents();
        }
    }
}

void setup() {
    Serial.begin(115200);
    pinMode(PIN_LOCAL_BUZZER, OUTPUT);
    pinMode(PIN_STATUS_LED, OUTPUT);
    setLocalAlarm(false);

    LittleFS.begin(true);
    WiFi.mode(WIFI_STA);
    WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
    unsigned long startWait = millis();
    while (WiFi.status() != WL_CONNECTED && millis() - startWait < 10000) {
        delay(250);
    }
    if (WiFi.status() == WL_CONNECTED) {
        MDNS.begin(String("flamora-sensor-") + SENSOR_ID);
        configTime(0, 0, "pool.ntp.org", "time.google.com");
    }

    tlsClient.setCACert(FLAMORA_ROOT_CA);
    mqttClient.setServer(MQTT_BROKER_HOST, MQTT_BROKER_PORT);
    mqttClient.setBufferSize(1024);
}

void loop() {
    ensureConnections();
    mqttClient.loop();

    unsigned long now = millis();
    if (now - lastTelemetryMs < TELEMETRY_INTERVAL_MS) return;
    lastTelemetryMs = now;

    float smoke = 0, tempC = 0, coPpm = 0;
    bool fault = false;
    readHardwareSensors(smoke, tempC, coPpm, fault);

    bool isSevere = !fault && (smoke >= thresholds.smokeSevere || tempC >= thresholds.tempSevereC);
    bool isFireQualifying = !fault && (smoke >= thresholds.smokeFire || tempC >= thresholds.tempFireC);
    bool isEarlyWarning = !fault && (
        smoke >= thresholds.smokeWarning ||
        tempC >= thresholds.tempWarningC ||
        (SUPPORTS_CO_SENSOR && coPpm >= thresholds.coWarningPpm) // CO alone only warns
    );

    bool localRobotActivated = false;
    bool confirmedNow = false;

    if (fault) {
        Serial.println("[DETECTOR] SENSOR ERROR detected.");
    } else if (isSevere) {
        // Immediate severe trigger without waiting 3 readings
        consecutiveAbnormalCount = thresholds.confirmReadingsReq;
        if (!fireLatched) {
            fireLatched = true;
            confirmedNow = true;
            activeEventId = "FIRE_" + String(SENSOR_ID) + "_" + String(millis());
        }
    } else if (isFireQualifying) {
        consecutiveAbnormalCount++;
        Serial.printf("[DETECTOR] Qualifying reading %d/%d\n", consecutiveAbnormalCount, thresholds.confirmReadingsReq);
        if (consecutiveAbnormalCount >= thresholds.confirmReadingsReq && !fireLatched) {
            fireLatched = true;
            confirmedNow = true;
            activeEventId = "FIRE_" + String(SENSOR_ID) + "_" + String(millis());
        }
    } else {
        if (!isEarlyWarning) {
            consecutiveAbnormalCount = 0;
            if (fireLatched) {
                fireLatched = false;
                setLocalAlarm(false);
            }
        }
    }

    if (confirmedNow) {
        // 1. Immediate local safety alarm
        setLocalAlarm(true);
        // 2. Direct LAN robot activation (works even with no internet)
        localRobotActivated = activateRobotOverLocalLan(activeEventId);
    }

    // 3. Publish telemetry & fire event to cloud MQTT (or queue offline)
    JsonDocument doc;
    doc["message_id"]            = nextMessageId();
    doc["device_code"]           = SENSOR_ID;
    doc["apartment_id"]          = APARTMENT_ID;
    doc["room_id"]               = ROOM_ID;
    doc["smoke_value"]           = smoke;
    doc["temperature_value"]     = tempC;
    if (SUPPORTS_CO_SENSOR) {
        doc["co_value"]          = coPpm;
    }
    doc["sensor_fault"]          = fault;
    doc["local_robot_activated"] = localRobotActivated;
    if (!activeEventId.isEmpty() && fireLatched) {
        doc["event_code"]        = activeEventId;
    }
    doc["timestamp"]             = getIsoTimestamp();
    doc["is_simulated"]          = false;

    String telemetryTopic = String("flamora/apartments/") + APARTMENT_ID + "/rooms/" + ROOM_ID + "/sensors/" + SENSOR_ID + "/telemetry";
    publishOrQueueMqtt(telemetryTopic, doc);

    if (confirmedNow || isSevere) {
        String eventTopic = String("flamora/apartments/") + APARTMENT_ID + "/rooms/" + ROOM_ID + "/events";
        publishOrQueueMqtt(eventTopic, doc);
    }
}
