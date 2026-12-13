"""Windows mouse input controller powered by PyAutoGUI with safety bounds and emergency release."""

from __future__ import annotations

import math
from typing import Protocol

import pyautogui

from security.validator import CommandEnvelope, ValidationError
from server.session import ClientSession

ALLOWED_BUTTONS = frozenset({"left", "right", "middle"})
MAX_MOVE_DELTA = 2000.0
MAX_SCROLL_DELTA = 50.0


class MouseBackend(Protocol):
    """Abstraction over mouse input primitives for production and unit testing."""

    def move_rel(self, dx: int, dy: int) -> None: ...
    def click(self, button: str, clicks: int) -> None: ...
    def mouse_down(self, button: str) -> None: ...
    def mouse_up(self, button: str) -> None: ...
    def scroll_vertical(self, amount: int) -> None: ...
    def scroll_horizontal(self, amount: int) -> None: ...


class PyAutoGuiMouseBackend:
    """Production Win32 mouse backend via PyAutoGUI configured for zero artificial delay."""

    def __init__(self) -> None:
        pyautogui.PAUSE = 0
        pyautogui.FAILSAFE = False

    def move_rel(self, dx: int, dy: int) -> None:
        pyautogui.moveRel(dx, dy, _pause=False)

    def click(self, button: str, clicks: int) -> None:
        pyautogui.click(button=button, clicks=clicks, interval=0.05, _pause=False)

    def mouse_down(self, button: str) -> None:
        pyautogui.mouseDown(button=button, _pause=False)

    def mouse_up(self, button: str) -> None:
        pyautogui.mouseUp(button=button, _pause=False)

    def scroll_vertical(self, amount: int) -> None:
        pyautogui.scroll(amount, _pause=False)

    def scroll_horizontal(self, amount: int) -> None:
        pyautogui.hscroll(amount, _pause=False)


class MouseController:
    """Validates and executes remote mouse commands with sub-pixel remainder tracking."""

    def __init__(self, backend: MouseBackend | None = None) -> None:
        self._backend: MouseBackend = backend or PyAutoGuiMouseBackend()
        self._held_buttons: set[str] = set()
        self._rem_x: float = 0.0
        self._rem_y: float = 0.0
        self._scroll_rem_y: float = 0.0
        self._scroll_rem_x: float = 0.0

    @property
    def held_buttons(self) -> frozenset[str]:
        return frozenset(self._held_buttons)

    async def handle_command(
        self,
        session: ClientSession,
        envelope: CommandEnvelope,
    ) -> dict[str, object] | None:
        """Dispatch validated mouse actions."""
        action = envelope.action
        payload = envelope.payload

        if action == "move":
            dx = _require_finite_number(payload.get("dx"), "dx", MAX_MOVE_DELTA)
            dy = _require_finite_number(payload.get("dy"), "dy", MAX_MOVE_DELTA)
            self._move_relative(dx, dy)
            return None

        if action == "click":
            button = _require_button(payload.get("button", "left"))
            raw_count = payload.get("count", 1)
            if not isinstance(raw_count, int) or raw_count not in (1, 2):
                raise ValidationError("INVALID_COUNT", "Field 'count' must be 1 or 2.")
            self._backend.click(button, raw_count)
            return None

        if action == "down":
            button = _require_button(payload.get("button", "left"))
            if button not in self._held_buttons:
                self._held_buttons.add(button)
                self._backend.mouse_down(button)
            return None

        if action == "up":
            button = _require_button(payload.get("button", "left"))
            self._held_buttons.discard(button)
            self._backend.mouse_up(button)
            return None

        if action == "scroll":
            dy = _require_finite_number(payload.get("dy", 0.0), "dy", MAX_SCROLL_DELTA)
            dx = _require_finite_number(payload.get("dx", 0.0), "dx", MAX_SCROLL_DELTA)
            self._scroll(dx, dy)
            return None

        raise ValidationError("UNKNOWN_MOUSE_ACTION", f"Unsupported mouse action: {action!r}")

    def _move_relative(self, dx: float, dy: float) -> None:
        total_x = self._rem_x + dx
        total_y = self._rem_y + dy
        step_x = math.trunc(total_x)
        step_y = math.trunc(total_y)
        self._rem_x = total_x - step_x
        self._rem_y = total_y - step_y

        if step_x != 0 or step_y != 0:
            self._backend.move_rel(step_x, step_y)

    def _scroll(self, dx: float, dy: float) -> None:
        total_y = self._scroll_rem_y + dy
        step_y = math.trunc(total_y)
        self._scroll_rem_y = total_y - step_y
        if step_y != 0:
            self._backend.scroll_vertical(step_y)

        total_x = self._scroll_rem_x + dx
        step_x = math.trunc(total_x)
        self._scroll_rem_x = total_x - step_x
        if step_x != 0:
            self._backend.scroll_horizontal(step_x)

    def release_all(self, reason: str = "") -> None:
        """Emergency release any held mouse buttons (e.g. active drag-and-drop)."""
        for button in list(self._held_buttons):
            try:
                self._backend.mouse_up(button)
            except Exception:
                pass
        self._held_buttons.clear()
        self._rem_x = 0.0
        self._rem_y = 0.0
        self._scroll_rem_y = 0.0
        self._scroll_rem_x = 0.0


def _require_button(raw: object) -> str:
    if not isinstance(raw, str) or raw not in ALLOWED_BUTTONS:
        raise ValidationError("INVALID_BUTTON", f"Unsupported mouse button: {raw!r}")
    return raw


def _require_finite_number(raw: object, name: str, max_abs: float) -> float:
    if isinstance(raw, bool) or not isinstance(raw, (int, float)):
        raise ValidationError("INVALID_NUMBER", f"Field '{name}' must be a number.")
    value = float(raw)
    if not math.isfinite(value) or abs(value) > max_abs:
        raise ValidationError("OUT_OF_RANGE", f"Field '{name}' exceeds allowed range.")
    return value
