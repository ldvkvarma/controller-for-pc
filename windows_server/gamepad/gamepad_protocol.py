"""Shared validation helpers and constants for virtual gamepad commands."""

from __future__ import annotations

import math

from security.validator import ValidationError

GAMEPAD_MODES = frozenset({"wasd", "xinput"})

GAMEPAD_BUTTONS = frozenset(
    {
        "a",
        "b",
        "x",
        "y",
        "lb",
        "rb",
        "lt",
        "rt",
        "start",
        "select",
        "ls",
        "rs",
        "dpad_up",
        "dpad_down",
        "dpad_left",
        "dpad_right",
    }
)


def clamp_axis(raw: object, name: str) -> float:
    """Validate and clamp an analog stick axis to [-1.0, 1.0]."""
    if isinstance(raw, bool) or not isinstance(raw, (int, float)):
        raise ValidationError("INVALID_AXIS", f"Axis '{name}' must be a number.")
    value = float(raw)
    if not math.isfinite(value):
        raise ValidationError("INVALID_AXIS", f"Axis '{name}' must be finite.")
    return max(-1.0, min(1.0, value))


def clamp_trigger(raw: object, name: str) -> float:
    """Validate and clamp an analog trigger to [0.0, 1.0]."""
    if isinstance(raw, bool) or not isinstance(raw, (int, float)):
        raise ValidationError("INVALID_TRIGGER", f"Trigger '{name}' must be a number.")
    value = float(raw)
    if not math.isfinite(value):
        raise ValidationError("INVALID_TRIGGER", f"Trigger '{name}' must be finite.")
    return max(0.0, min(1.0, value))


def validate_button(raw: object) -> str:
    if not isinstance(raw, str) or raw not in GAMEPAD_BUTTONS:
        raise ValidationError("INVALID_GAMEPAD_BUTTON", f"Unsupported gamepad button: {raw!r}")
    return raw
