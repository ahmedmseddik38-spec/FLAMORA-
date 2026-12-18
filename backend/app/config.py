from pathlib import Path
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    APP_NAME: str = "FLAMORA"
    ENVIRONMENT: str = "development"
    SECRET_KEY: str = "flamora-dev-secret-change-in-production-64-chars-minimum-key"
    ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 1440

    DATABASE_URL: str = "sqlite+aiosqlite:///./flamora.db"

    FLOORPLAN_STORAGE_DIR: str = "./storage/floorplans"
    MAX_FLOORPLAN_SIZE_MB: int = 20

    MQTT_ENABLED: bool = False
    MQTT_BROKER_HOST: str = "localhost"
    MQTT_BROKER_PORT: int = 8883
    MQTT_USE_TLS: bool = True
    MQTT_CA_CERT_PATH: str = "../mqtt/certs/ca.crt"
    MQTT_USERNAME: str = "flamora_backend"
    MQTT_PASSWORD: str = ""

    FIREBASE_ENABLED: bool = False
    FIREBASE_CREDENTIALS_PATH: str = "./firebase-service-account.json"

    ESCALATION_SECONDS: int = 90

    CIVIL_DEFENSE_API_ENABLED: bool = False
    CIVIL_DEFENSE_API_URL: str = ""
    CIVIL_DEFENSE_API_KEY: str = ""

    # Cloud SMS Gateway (Twilio or Custom HTTP Webhook)
    SMS_ENABLED: bool = False
    SMS_PROVIDER: str = "twilio"
    TWILIO_ACCOUNT_SID: str = ""
    TWILIO_AUTH_TOKEN: str = ""
    TWILIO_FROM_NUMBER: str = ""
    SMS_WEBHOOK_URL: str = ""
    SMS_WEBHOOK_API_KEY: str = ""

    @property
    def floorplan_dir(self) -> Path:
        path = Path(self.FLOORPLAN_STORAGE_DIR)
        path.mkdir(parents=True, exist_ok=True)
        return path


settings = Settings()
