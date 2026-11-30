"""Application configuration loaded from environment variables."""

from __future__ import annotations

import os
from dataclasses import dataclass


@dataclass(frozen=True)
class Settings:
    database_path: str = os.environ.get("NONET_DB_PATH", "nonet.db")
    secret_key: str = os.environ.get("NONET_SECRET_KEY", "dev-insecure-change-in-production")
    webhook_secret: str = os.environ.get("NONET_WEBHOOK_SECRET", "dev-webhook-secret-change-me")
    token_ttl_seconds: int = int(os.environ.get("NONET_TOKEN_TTL_SECONDS", "86400"))
    qr_max_age_seconds: int = int(os.environ.get("NONET_QR_MAX_AGE_SECONDS", "300"))
    initial_welcome_paisa: int = int(os.environ.get("NONET_WELCOME_CREDIT_PAISA", "0"))
    app_latest_version: str = os.environ.get("NONET_APP_VERSION", "1.0.0")


def get_settings() -> Settings:
    return Settings()

