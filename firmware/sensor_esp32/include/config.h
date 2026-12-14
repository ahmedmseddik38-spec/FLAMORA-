#pragma once

// ============================================================================
// FLAMORA ESP32 Sensor Node Configuration
// Replace placeholder values with provisioned device credentials from backend.
// Do NOT commit real secrets to version control.
// ============================================================================

#define WIFI_SSID               "YOUR_APARTMENT_WIFI_SSID"
#define WIFI_PASSWORD           "YOUR_APARTMENT_WIFI_PASSWORD"

// Device Identity (must match backend provisioning)
#define APARTMENT_ID            "APT_001"
#define ROOM_ID                 "ROOM_001"
#define SENSOR_ID               "SENSOR_001"
#define HARDWARE_MODEL          "ESP32_MULTI_SENSOR_V1"

// Cloud MQTT Broker (TLS 8883)
#define MQTT_BROKER_HOST        "your-mqtt-broker.example.com"
#define MQTT_BROKER_PORT        8883
#define MQTT_USERNAME           "SENSOR_001"
#define MQTT_PASSWORD           "PROVISIONED_MQTT_PASSWORD"

// Shared HMAC-SHA256 Secret (hex string provisioned by backend for this apartment/device)
#define DEVICE_HMAC_SECRET      "PROVISIONED_64_HEX_CHAR_SECRET"

// Direct Local LAN Robot Target (Internet-independent activation)
// mDNS hostname (without .local suffix for MDNS.queryHost) + static/DHCP-reserved fallback IP
#define ROBOT_LOCAL_MDNS        "flamora-robot-APT_001"
#define ROBOT_LOCAL_FALLBACK_IP "192.168.1.50"
#define ROBOT_LOCAL_PORT        80
#define LOCAL_SHARED_HMAC_SECRET "PROVISIONED_APARTMENT_LOCAL_HMAC_SECRET"

// Hardware Pins (adapt to your actual wiring)
#define PIN_SMOKE_ADC           34
#define PIN_TEMP_ADC            35
#define PIN_CO_ADC              32
#define PIN_LOCAL_BUZZER        25
#define PIN_STATUS_LED          2

#define SUPPORTS_CO_SENSOR      false
#define TELEMETRY_INTERVAL_MS   2000

// ----------------------------------------------------------------------------
// Configurable Hardware-Specific Detection Thresholds
// IMPORTANT: Calibrate these values for your exact sensor datasheets (e.g., MQ-2,
// photoelectric chamber, NTC/DS18B20/DHT, MQ-7). Never treat defaults as universal.
// ----------------------------------------------------------------------------
struct SensorThresholds {
    float smokeWarning         = 1200.0f; // Raw/calibrated ADC units for early warning
    float smokeFire            = 1800.0f; // Fire confirmation threshold
    float smokeSevere          = 2800.0f; // Immediate severe indicator (no 3-reading wait)
    float tempWarningC         = 45.0f;
    float tempFireC            = 58.0f;
    float tempSevereC          = 75.0f;
    float coWarningPpm         = 50.0f;   // Auxiliary only — CO alone NEVER confirms fire
    float smokeFaultMin        = 10.0f;   // Disconnected/shorted sensor fault bounds
    float smokeFaultMax        = 4090.0f;
    float tempFaultMinC        = -20.0f;
    float tempFaultMaxC        = 150.0f;
    int   confirmReadingsReq   = 3;       // 3 consecutive qualifying readings
};

// Root CA certificate (PEM) for Cloud MQTT TLS verification
static const char FLAMORA_ROOT_CA[] PROGMEM = R"EOF(
-----BEGIN CERTIFICATE-----
REPLACE_WITH_YOUR_MQTT_BROKER_CA_CERTIFICATE_PEM
-----END CERTIFICATE-----
)EOF";
