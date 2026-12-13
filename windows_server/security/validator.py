"""Strict JSON message parser and security command validator."""

from __future__ import annotations

import json
from dataclasses import dataclass
from typing import Any

MAX_MESSAGE_BYTES = 16_384

# Message types allowed prior to authentication
PRE_AUTH_TYPES = frozenset({"pair", "auth", "ping"})

# Allowlisted message types across Phase 2-9 modules
ALLOWED_TYPES = frozenset(
    {
        "pair",
        "auth",
        "ping",
        "pong",
        "telemetry",
        "emergency_disconnect",
        "emergency_release",
        "mouse",
        "keyboard",
        "gamepad",
        "media",
        "system",
    }
)


class ValidationError(Exception):
    """Raised when an incoming WebSocket payload violates protocol or security rules."""

    def __init__(self, code: str, message: str) -> None:
        super().__init__(message)
        self.code = code
        self.message = message


@dataclass(frozen=True, slots=True)
class CommandEnvelope:
    """Validated incoming WebSocket command envelope."""

    msg_type: str
    action: str
    payload: dict[str, Any]
    request_id: str | None


def parse_and_validate_message(raw_message: str | bytes, *, authenticated: bool) -> CommandEnvelope:
    """Parse raw WebSocket text and enforce size, schema, and auth-state checks."""
    if isinstance(raw_message, bytes):
        raise ValidationError("BINARY_NOT_SUPPORTED", "Only UTF-8 JSON text messages are accepted.")

    if len(raw_message.encode("utf-8")) > MAX_MESSAGE_BYTES:
        raise ValidationError("PAYLOAD_TOO_LARGE", "Message exceeds maximum allowed size.")

    try:
        data = json.loads(raw_message)
    except json.JSONDecodeError as exc:
        raise ValidationError("INVALID_JSON", f"Malformed JSON payload: {exc.msg}") from exc

    if not isinstance(data, dict):
        raise ValidationError("INVALID_ENVELOPE", "Message root must be a JSON object.")

    msg_type = data.get("type")
    if not isinstance(msg_type, str) or msg_type not in ALLOWED_TYPES:
        raise ValidationError("UNKNOWN_TYPE", f"Unsupported message type: {msg_type!r}")

    if not authenticated and msg_type not in PRE_AUTH_TYPES:
        raise ValidationError("AUTH_REQUIRED", "Authenticate device before sending control commands.")

    action_raw = data.get("action", "")
    if not isinstance(action_raw, str) or len(action_raw) > 64:
        raise ValidationError("INVALID_ACTION", "Field 'action' must be a short string.")

    payload_raw = data.get("payload", {})
    if payload_raw is None:
        payload_raw = {}
    if not isinstance(payload_raw, dict):
        raise ValidationError("INVALID_PAYLOAD", "Field 'payload' must be a JSON object.")

    request_id = data.get("id")
    if request_id is not None and (not isinstance(request_id, str) or len(request_id) > 64):
        raise ValidationError("INVALID_ID", "Optional field 'id' must be a string <= 64 chars.")

    return CommandEnvelope(
        msg_type=msg_type,
        action=action_raw,
        payload=payload_raw,
        request_id=request_id,
    )
