"""Genuine Virtual Xbox 360 (XInput) controller powered by vgamepad + ViGEmBus."""

from __future__ import annotations

import logging
from collections.abc import Callable
from typing import Any, Protocol

logger = logging.getLogger(__name__)


class XboxPadLike(Protocol):
    """Minimal interface matching vgamepad.VX360Gamepad for production and tests."""

    def press_button(self, button: int) -> None: ...
    def release_button(self, button: int) -> None: ...
    def left_trigger_float(self, value_float: float) -> None: ...
    def right_trigger_float(self, value_float: float) -> None: ...
    def left_joystick_float(self, x_value_float: float, y_value_float: float) -> None: ...
    def right_joystick_float(self, x_value_float: float, y_value_float: float) -> None: ...
    def reset(self) -> None: ...
    def update(self) -> None: ...


# XUSB_BUTTON bitmask values from ViGEmClient (safe to define without importing vgamepad)
XUSB_BUTTON_MAP: dict[str, int] = {
    "dpad_up": 0x0001,
    "dpad_down": 0x0002,
    "dpad_left": 0x0004,
    "dpad_right": 0x0008,
    "start": 0x0010,
    "select": 0x0020,
    "ls": 0x0040,
    "rs": 0x0080,
    "lb": 0x0100,
    "rb": 0x0200,
    "a": 0x1000,
    "b": 0x2000,
    "x": 0x4000,
    "y": 0x8000,
}


class XInputGamepadController:
    """Manages a genuine virtual Xbox 360 controller via ViGEmBus."""

    def __init__(
        self,
        *,
        enabled: bool = True,
        pad_factory: Callable[[], XboxPadLike] | None = None,
    ) -> None:
        self._pad: XboxPadLike | None = None
        self._available = False
        self._status_reason = "Disabled in configuration."

        if not enabled:
            return

        if pad_factory is not None:
            self._pad = pad_factory()
            self._available = True
            self._status_reason = "Virtual Xbox 360 controller initialized."
            return

        try:
            # Lazy import because vgamepad connects to ViGEmBus at module import time
            import vgamepad as vg  # type: ignore[import-untyped]

            self._pad = vg.VX360Gamepad()
            self._available = True
            self._status_reason = "ViGEmBus Xbox 360 Virtual Controller active."
        except Exception as exc:
            self._pad = None
            self._available = False
            self._status_reason = (
                f"ViGEmBus driver unavailable ({exc}). "
                "Install ViGEmBus v1.22.0 for genuine Xbox XInput mode."
            )
            logger.warning("XInput controller unavailable: %s", exc)

    @property
    def available(self) -> bool:
        return self._available and self._pad is not None

    @property
    def status_reason(self) -> str:
        return self._status_reason

    def update_state(
        self,
        *,
        lx: float,
        ly: float,
        rx: float,
        ry: float,
        lt: float,
        rt: float,
    ) -> None:
        """Update analog sticks and analog triggers on the virtual Xbox 360 pad."""
        pad = self._pad
        if pad is None:
            return
        pad.left_joystick_float(x_value_float=lx, y_value_float=ly)
        pad.right_joystick_float(x_value_float=rx, y_value_float=ry)
        pad.left_trigger_float(value_float=lt)
        pad.right_trigger_float(value_float=rt)
        pad.update()

    def set_button(self, button: str, pressed: bool) -> None:
        """Press or release an Xbox 360 button or digital trigger."""
        pad = self._pad
        if pad is None:
            return

        if button == "lt":
            pad.left_trigger_float(value_float=1.0 if pressed else 0.0)
            pad.update()
            return
        if button == "rt":
            pad.right_trigger_float(value_float=1.0 if pressed else 0.0)
            pad.update()
            return

        mask = XUSB_BUTTON_MAP.get(button)
        if mask is None:
            return
        if pressed:
            pad.press_button(button=mask)
        else:
            pad.release_button(button=mask)
        pad.update()

    def reset(self) -> None:
        """Reset all axes, triggers, and buttons to neutral and push update."""
        pad = self._pad
        if pad is None:
            return
        pad.reset()
        pad.update()

    def close(self) -> None:
        """Neutralize and release the virtual Xbox 360 device handle."""
        if self._pad is not None:
            try:
                self.reset()
            except Exception:
                pass
            self._pad = None
        self._available = False
