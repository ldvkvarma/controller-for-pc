"""PIN pairing and persistent trusted-device authentication manager."""

from __future__ import annotations

import hashlib
import hmac
import json
import secrets
import time
from dataclasses import asdict, dataclass
from pathlib import Path


@dataclass(slots=True)
class TrustedDevice:
    """Persisted trusted mobile client record (stores salted PBKDF2 hash, never raw token)."""

    device_id: str
    device_name: str
    salt_hex: str
    token_hash_hex: str
    created_at: float
    last_seen_at: float


class PairingError(Exception):
    """Raised when pairing or token authentication fails."""

    def __init__(self, code: str, message: str) -> None:
        super().__init__(message)
        self.code = code
        self.message = message


class PairingManager:
    """Manages short-lived pairing PINs, rate-limiting, and persistent trusted devices."""

    _PBKDF2_ITERATIONS = 100_000
    _MAX_FAILED_ATTEMPTS = 5
    _LOCKOUT_SECONDS = 60.0

    def __init__(self, store_path: Path, pin_ttl_sec: int = 120) -> None:
        self._store_path = store_path
        self._pin_ttl_sec = pin_ttl_sec
        self._devices: dict[str, TrustedDevice] = {}
        self._active_pin: str | None = None
        self._pin_expires_at: float = 0.0
        self._failed_attempts: int = 0
        self._locked_until: float = 0.0
        self._load_store()

    def _load_store(self) -> None:
        if not self._store_path.is_file():
            self._devices = {}
            return
        try:
            raw = json.loads(self._store_path.read_text(encoding="utf-8"))
            loaded: dict[str, TrustedDevice] = {}
            for item in raw.get("devices", []):
                record = TrustedDevice(
                    device_id=str(item["device_id"]),
                    device_name=str(item["device_name"]),
                    salt_hex=str(item["salt_hex"]),
                    token_hash_hex=str(item["token_hash_hex"]),
                    created_at=float(item["created_at"]),
                    last_seen_at=float(item["last_seen_at"]),
                )
                loaded[record.device_id] = record
            self._devices = loaded
        except (OSError, KeyError, TypeError, ValueError):
            self._devices = {}

    def _save_store(self) -> None:
        self._store_path.parent.mkdir(parents=True, exist_ok=True)
        payload = {"version": 1, "devices": [asdict(d) for d in self._devices.values()]}
        tmp_path = self._store_path.with_suffix(".tmp")
        tmp_path.write_text(json.dumps(payload, indent=2), encoding="utf-8")
        tmp_path.replace(self._store_path)

    @classmethod
    def _hash_token(cls, token: str, salt: bytes) -> str:
        digest = hashlib.pbkdf2_hmac(
            "sha256",
            token.encode("utf-8"),
            salt,
            cls._PBKDF2_ITERATIONS,
        )
        return digest.hex()

    def generate_pin(self) -> tuple[str, int]:
        """Generate a fresh 6-digit pairing PIN and reset lockout state."""
        pin = f"{secrets.randbelow(1_000_000):06d}"
        self._active_pin = pin
        self._pin_expires_at = time.monotonic() + self._pin_ttl_sec
        self._failed_attempts = 0
        self._locked_until = 0.0
        return pin, self._pin_ttl_sec

    def has_active_pin(self) -> bool:
        return self._active_pin is not None and time.monotonic() <= self._pin_expires_at

    def pair_device(self, pin: str, device_name: str, device_id: str | None = None) -> tuple[str, str]:
        """Validate pairing PIN, persist a trusted device, and return (device_id, device_token)."""
        now_mono = time.monotonic()
        if now_mono < self._locked_until:
            remaining = int(self._locked_until - now_mono) + 1
            raise PairingError("PAIR_LOCKED", f"Too many failed attempts. Retry in {remaining}s.")

        if self._active_pin is None or now_mono > self._pin_expires_at:
            self._active_pin = None
            raise PairingError("PIN_EXPIRED", "Pairing PIN expired. Generate a new PIN on the PC.")

        clean_pin = pin.strip()
        if not hmac.compare_digest(clean_pin, self._active_pin):
            self._failed_attempts += 1
            if self._failed_attempts >= self._MAX_FAILED_ATTEMPTS:
                self._locked_until = now_mono + self._LOCKOUT_SECONDS
                self._active_pin = None
                raise PairingError(
                    "PAIR_LOCKED",
                    f"Too many invalid PIN attempts. Locked for {int(self._LOCKOUT_SECONDS)}s.",
                )
            raise PairingError("INVALID_PIN", "Incorrect pairing PIN.")

        # PIN is single-use once paired successfully
        self._active_pin = None
        self._failed_attempts = 0

        resolved_id = (device_id or "").strip() or f"dev_{secrets.token_hex(8)}"
        clean_name = device_name.strip()[:64] or "Android Device"
        raw_token = secrets.token_urlsafe(32)
        salt = secrets.token_bytes(16)
        now_wall = time.time()

        self._devices[resolved_id] = TrustedDevice(
            device_id=resolved_id,
            device_name=clean_name,
            salt_hex=salt.hex(),
            token_hash_hex=self._hash_token(raw_token, salt),
            created_at=now_wall,
            last_seen_at=now_wall,
        )
        self._save_store()
        return resolved_id, raw_token

    def verify_device_token(self, device_id: str, token: str) -> TrustedDevice:
        """Verify a paired device's persistent token and update last_seen_at."""
        record = self._devices.get(device_id.strip())
        if record is None:
            raise PairingError("UNKNOWN_DEVICE", "Device is not paired or was revoked.")

        candidate_hash = self._hash_token(token, bytes.fromhex(record.salt_hex))
        if not hmac.compare_digest(candidate_hash, record.token_hash_hex):
            raise PairingError("INVALID_TOKEN", "Device authentication token is invalid.")

        record.last_seen_at = time.time()
        self._save_store()
        return record

    def list_devices(self) -> list[dict[str, object]]:
        """Return safe metadata for all paired devices (without hashes or salts)."""
        return [
            {
                "device_id": d.device_id,
                "device_name": d.device_name,
                "created_at": d.created_at,
                "last_seen_at": d.last_seen_at,
            }
            for d in self._devices.values()
        ]

    def revoke_device(self, device_id: str) -> bool:
        """Remove a trusted device by ID. Returns True if it existed."""
        if device_id in self._devices:
            del self._devices[device_id]
            self._save_store()
            return True
        return False

    def revoke_all(self) -> int:
        """Remove all trusted devices and return count removed."""
        count = len(self._devices)
        if count:
            self._devices.clear()
            self._save_store()
        return count
