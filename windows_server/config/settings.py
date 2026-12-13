"""Configuration loader and validated settings for the Windows PC Remote Controller server."""

from __future__ import annotations

import os
import sys
from dataclasses import dataclass
from pathlib import Path


def _parse_bool(value: str, default: bool) -> bool:
    normalized = value.strip().lower()
    if normalized in {"1", "true", "yes", "on"}:
        return True
    if normalized in {"0", "false", "no", "off"}:
        return False
    return default


def _load_dotenv_file(env_path: Path) -> None:
    """Load key=value pairs from a local .env file without overriding OS env vars."""
    if not env_path.is_file():
        return

    for raw_line in env_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip().strip('"').strip("'")
        if key and key not in os.environ:
            os.environ[key] = value


def _validate_port(port: int, name: str) -> int:
    if not 1024 <= port <= 65535:
        raise ValueError(f"{name} must be between 1024 and 65535, got {port}")
    return port


@dataclass(frozen=True, slots=True)
class ServerSettings:
    """Validated runtime settings for the local-network Windows server."""

    host: str
    ws_port: int
    discovery_port: int
    heartbeat_interval_sec: float
    heartbeat_timeout_sec: float
    pin_ttl_sec: int
    use_tls: bool
    default_mouse_sensitivity: float
    enable_xinput: bool
    base_dir: Path
    data_dir: Path
    certs_dir: Path
    trusted_devices_file: Path

    @classmethod
    def load(cls, base_dir: Path | None = None) -> "ServerSettings":
        """Load and validate server settings from .env and environment variables."""
        is_frozen = getattr(sys, "frozen", False)
        if base_dir is not None:
            resolved_base = base_dir.resolve()
            data_dir = resolved_base / "data"
        elif is_frozen:
            resolved_base = Path(sys.executable).resolve().parent
            local_app_data = os.environ.get("LOCALAPPDATA")
            data_root = (
                Path(local_app_data)
                if local_app_data
                else Path.home() / "AppData" / "Local"
            )
            data_dir = data_root / "PCRemoteController"
        else:
            resolved_base = Path(__file__).resolve().parent.parent.resolve()
            data_dir = resolved_base / "data"

        _load_dotenv_file(resolved_base / ".env")

        host = os.environ.get("PCRC_HOST", "0.0.0.0").strip() or "0.0.0.0"
        ws_port = _validate_port(int(os.environ.get("PCRC_WS_PORT", "8765")), "PCRC_WS_PORT")
        discovery_port = _validate_port(
            int(os.environ.get("PCRC_DISCOVERY_PORT", "47821")),
            "PCRC_DISCOVERY_PORT",
        )

        heartbeat_interval = float(os.environ.get("PCRC_HEARTBEAT_INTERVAL_SEC", "5.0"))
        heartbeat_timeout = float(os.environ.get("PCRC_HEARTBEAT_TIMEOUT_SEC", "15.0"))
        if heartbeat_interval <= 0 or heartbeat_timeout <= heartbeat_interval:
            raise ValueError("Heartbeat timeout must be greater than heartbeat interval (> 0).")

        pin_ttl = int(os.environ.get("PCRC_PIN_TTL_SEC", "120"))
        if pin_ttl < 30:
            raise ValueError("PCRC_PIN_TTL_SEC must be at least 30 seconds.")

        mouse_sensitivity = float(os.environ.get("PCRC_DEFAULT_MOUSE_SENSITIVITY", "1.5"))
        if not 0.1 <= mouse_sensitivity <= 10.0:
            raise ValueError("PCRC_DEFAULT_MOUSE_SENSITIVITY must be between 0.1 and 10.0.")

        certs_dir = data_dir / "certs"
        trusted_devices_file = data_dir / "trusted_devices.json"

        return cls(
            host=host,
            ws_port=ws_port,
            discovery_port=discovery_port,
            heartbeat_interval_sec=heartbeat_interval,
            heartbeat_timeout_sec=heartbeat_timeout,
            pin_ttl_sec=pin_ttl,
            use_tls=_parse_bool(os.environ.get("PCRC_USE_TLS", "true"), True),
            default_mouse_sensitivity=mouse_sensitivity,
            enable_xinput=_parse_bool(os.environ.get("PCRC_ENABLE_XINPUT", "true"), True),
            base_dir=resolved_base,
            data_dir=data_dir,
            certs_dir=certs_dir,
            trusted_devices_file=trusted_devices_file,
        )

    def ensure_runtime_dirs(self) -> None:
        """Create local runtime directories for pairing state and TLS certificates."""
        self.data_dir.mkdir(parents=True, exist_ok=True)
        self.certs_dir.mkdir(parents=True, exist_ok=True)
