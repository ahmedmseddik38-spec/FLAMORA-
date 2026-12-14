#pragma once

// ============================================================================
// FLAMORA ESP32 Firefighting Robot Communication Interface Configuration
// Wraps the existing robot control program WITHOUT modifying motor/extinguish logic.
// ============================================================================

#define WIFI_SSID               "YOUR_APARTMENT_WIFI_SSID"
#define WIFI_PASSWORD           "YOUR_APARTMENT_WIFI_PASSWORD"

#define APARTMENT_ID            "APT_001"
#define ROBOT_ID                "ROBOT_001"

// Cloud MQTT Broker (TLS 8883)
#define MQTT_BROKER_HOST        "your-mqtt-broker.example.com"
#define MQTT_BROKER_PORT        8883
#define MQTT_USERNAME           "ROBOT_001"
#define MQTT_PASSWORD           "PROVISIONED_MQTT_PASSWORD"

// Shared HMAC secrets provisioned for this apartment/robot
#define DEVICE_HMAC_SECRET      "PROVISIONED_64_HEX_CHAR_SECRET"
#define LOCAL_SHARED_HMAC_SECRET "PROVISIONED_APARTMENT_LOCAL_HMAC_SECRET"

#define LOCAL_HTTP_PORT         80
#define STATUS_HEARTBEAT_MS     15000

static const char FLAMORA_ROOT_CA[] PROGMEM = R"EOF(
-----BEGIN CERTIFICATE-----
REPLACE_WITH_YOUR_MQTT_BROKER_CA_CERTIFICATE_PEM
-----END CERTIFICATE-----
)EOF";
