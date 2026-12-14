#include <Arduino.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <WebServer.h>
#include <ESPmDNS.h>
#include <PubSubClient.h>
#include <ArduinoJson.h>
#include <mbedtls/md.h>
#include <time.h>

#include "config.h"
#include "robot_hook.h"

WiFiClientSecure tlsClient;
PubSubClient mqttClient(tlsClient);
WebServer localServer(LOCAL_HTTP_PORT);

// Ring buffer for duplicate-command protection across BOTH local LAN and Cloud MQTT
static const int EVENT_CACHE_SIZE = 16;
String seenEventIds[EVENT_CACHE_SIZE];
int seenCacheIdx = 0;

unsigned long lastHeartbeatMs = 0;
unsigned long msgSeq = 0;
String currentEventId = "";

const char* statusToString(FlamoraRobotStatus s) {
    switch (s) {
        case FlamoraRobotStatus::COMMAND_RECEIVED: return "COMMAND_RECEIVED";
        case FlamoraRobotStatus::ROBOT_ACTIVATED:  return "ROBOT_ACTIVATED";
        case FlamoraRobotStatus::MOVING:           return "MOVING";
        case FlamoraRobotStatus::ARRIVED:          return "ARRIVED";
        case FlamoraRobotStatus::EXTINGUISHING:    return "EXTINGUISHING";
        case FlamoraRobotStatus::COMPLETED:        return "COMPLETED";
        case FlamoraRobotStatus::FAILED:           return "FAILED";
        case FlamoraRobotStatus::OFFLINE:          return "OFFLINE";
        default:                                   return "IDLE";
    }
}

bool isDuplicateEvent(const String& eventId) {
    for (int i = 0; i < EVENT_CACHE_SIZE; i++) {
        if (seenEventIds[i] == eventId) return true;
    }
    return false;
}

void recordSeenEvent(const String& eventId) {
    seenEventIds[seenCacheIdx] = eventId;
    seenCacheIdx = (seenCacheIdx + 1) % EVENT_CACHE_SIZE;
}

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
    for (int i = 0; i < 32; i++) sprintf(hexBuf + (i * 2), "%02x", hmacResult[i]);
    hexBuf[64] = '\0';
    return String(hexBuf);
}

bool constantTimeEquals(const String& a, const String& b) {
    if (a.length() != b.length()) return false;
    unsigned char diff = 0;
    for (size_t i = 0; i < a.length(); i++) {
        diff |= (tolower(a[i]) ^ tolower(b[i]));
    }
    return diff == 0;
}

void flamoraReportRobotStatus(FlamoraRobotStatus status, const char* eventId, const char* taskDescription) {
    if (status == FlamoraRobotStatus::COMPLETED || status == FlamoraRobotStatus::FAILED) {
        currentEventId = "";
    }
    if (!mqttClient.connected()) return;

    msgSeq++;
    String msgId = String(ROBOT_ID) + "-" + String(millis()) + "-" + String(msgSeq);
    String canonical = String(ROBOT_ID) + "|" + String(APARTMENT_ID) + "|" + msgId;

    JsonDocument doc;
    doc["message_id"]       = msgId;
    doc["device_code"]      = ROBOT_ID;
    doc["apartment_id"]     = APARTMENT_ID;
    if (eventId && strlen(eventId) > 0) doc["event_code"] = eventId;
    doc["status"]           = statusToString(status);
    if (taskDescription) doc["task_description"] = taskDescription;
    doc["is_simulated"]     = false;
    doc["signature"]        = computeHmacSha256Hex(DEVICE_HMAC_SECRET, canonical);

    String payload;
    serializeJson(doc, payload);
    String topic = String("flamora/apartments/") + APARTMENT_ID + "/robot/status";
    mqttClient.publish(topic.c_str(), payload.c_str(), false);
}

// Default weak/example implementation — replace or link with existing robot program
__attribute__((weak)) void onRobotActivateRequested(const char* eventId, const char* apartmentId, const char* targetRoom) {
    Serial.printf("[ROBOT-HOOK] Activating existing robot program! event=%s apt=%s room=%s\n",
                  eventId, apartmentId, targetRoom);
    // Existing robot program starts navigating & firefighting here, calling:
    // flamoraReportRobotStatus(FlamoraRobotStatus::ROBOT_ACTIVATED, eventId, "Robot program started");
}

void handleValidatedActivation(const String& eventId, const String& aptId, const String& targetRoom, const char* channel) {
    if (aptId != APARTMENT_ID) {
        Serial.println("[SECURITY] Apartment ID mismatch; ignoring command.");
        return;
    }
    if (isDuplicateEvent(eventId)) {
        Serial.printf("[DEDUP] Duplicate command for event %s via %s safely ignored.\n", eventId.c_str(), channel);
        return;
    }
    recordSeenEvent(eventId);
    currentEventId = eventId;

    flamoraReportRobotStatus(FlamoraRobotStatus::COMMAND_RECEIVED, eventId.c_str(), "Activation command received");
    onRobotActivateRequested(eventId.c_str(), aptId.c_str(), targetRoom.c_str());
}

// Local LAN endpoint for direct ESP32 Sensor -> ESP32 Robot activation (internet-independent)
void handleLocalActivateHttp() {
    if (!localServer.hasHeader("X-Flamora-Signature")) {
        localServer.send(401, "application/json", "{\"error\":\"Missing signature\"}");
        return;
    }
    String sig = localServer.header("X-Flamora-Signature");
    String body = localServer.arg("plain");

    JsonDocument doc;
    if (deserializeJson(doc, body) != DeserializationError::Ok) {
        localServer.send(400, "application/json", "{\"error\":\"Invalid JSON\"}");
        return;
    }

    String cmd        = doc["command"] | "";
    String eventId    = doc["event_id"] | "";
    String aptId      = doc["apartment_id"] | "";
    String targetRoom = doc["target_room"] | "";
    String nonce      = doc["nonce"] | "";

    if (cmd != "ACTIVATE" || eventId.isEmpty() || aptId != APARTMENT_ID || nonce.isEmpty()) {
        localServer.send(400, "application/json", "{\"error\":\"Invalid command fields\"}");
        return;
    }

    String canonical = aptId + "|" + eventId + "|" + targetRoom + "|" + nonce;
    String expected = computeHmacSha256Hex(LOCAL_SHARED_HMAC_SECRET, canonical);
    if (!constantTimeEquals(expected, sig)) {
        localServer.send(403, "application/json", "{\"error\":\"Invalid HMAC signature\"}");
        return;
    }

    handleValidatedActivation(eventId, aptId, targetRoom, "LOCAL_LAN");
    localServer.send(200, "application/json", "{\"status\":\"COMMAND_RECEIVED\"}");
}

void onMqttMessage(char* topic, byte* payload, unsigned int length) {
    JsonDocument doc;
    if (deserializeJson(doc, payload, length) != DeserializationError::Ok) return;
    String cmd        = doc["command"] | "";
    String eventId    = doc["event_id"] | "";
    String aptId      = doc["apartment_id"] | "";
    String targetRoom = doc["target_room"] | "";
    if (cmd == "ACTIVATE" && !eventId.isEmpty()) {
        handleValidatedActivation(eventId, aptId, targetRoom, "CLOUD_MQTT");
    }
}

void ensureMqtt() {
    if (WiFi.status() != WL_CONNECTED || mqttClient.connected()) return;
    String clientId = String("flamora_robot_") + ROBOT_ID;
    if (mqttClient.connect(clientId.c_str(), MQTT_USERNAME, MQTT_PASSWORD)) {
        String cmdTopic = String("flamora/apartments/") + APARTMENT_ID + "/robot/commands";
        mqttClient.subscribe(cmdTopic.c_str(), 1);
        flamoraReportRobotStatus(FlamoraRobotStatus::IDLE, "", "Robot connected and standing by");
    }
}

void setup() {
    Serial.begin(115200);
    WiFi.mode(WIFI_STA);
    WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
    unsigned long t0 = millis();
    while (WiFi.status() != WL_CONNECTED && millis() - t0 < 10000) {
        delay(250);
    }

    if (WiFi.status() == WL_CONNECTED) {
        String mdnsName = String("flamora-robot-") + APARTMENT_ID;
        MDNS.begin(mdnsName.c_str());
    }

    const char* headerKeys[] = {"X-Flamora-Signature"};
    localServer.collectHeaders(headerKeys, 1);
    localServer.on("/api/v1/activate", HTTP_POST, handleLocalActivateHttp);
    localServer.begin();

    tlsClient.setCACert(FLAMORA_ROOT_CA);
    mqttClient.setServer(MQTT_BROKER_HOST, MQTT_BROKER_PORT);
    mqttClient.setCallback(onMqttMessage);
    mqttClient.setBufferSize(1024);
}

void loop() {
    localServer.handleClient();
    ensureMqtt();
    mqttClient.loop();

    if (millis() - lastHeartbeatMs >= STATUS_HEARTBEAT_MS) {
        lastHeartbeatMs = millis();
        if (currentEventId.isEmpty()) {
            flamoraReportRobotStatus(FlamoraRobotStatus::IDLE, "", "Standby");
        }
    }
}
