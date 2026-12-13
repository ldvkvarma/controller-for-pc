"""Routes virtual gamepad commands between WASD emulation and Phase 8 XInput."""

from __future__ import annotations

from typing import Protocol

from gamepad.gamepad_protocol import GAMEPAD_MODES, clamp_axis, clamp_trigger, validate_button
from gamepad.wasd_mapper import WasdGamepadMapper
from security.validator import CommandEnvelope, ValidationError
from server.session import ClientSession


class XInputBackendProtocol(Protocol):
    """Interface implemented in Phase 8 by the ViGEmBus Xbox 360 virtual gamepad."""

    @property
    def available(self) -> bool: ...
    def update_state(
        self,
        *,
        lx: float,
        ly: float,
        rx: float,
        ry: float,
        lt: float,
        rt: float,
    ) -> None: ...
    def set_button(self, button: str, pressed: bool) -> None: ...
    def reset(self) -> None: ...


class GamepadRouter:
    """Dispatches gamepad commands to WASD keyboard emulation or genuine XInput."""

    def __init__(
        self,
        *,
        wasd_mapper: WasdGamepadMapper | None = None,
        xinput_backend: XInputBackendProtocol | None = None,
    ) -> None:
        self._wasd = wasd_mapper or WasdGamepadMapper()
        self._xinput = xinput_backend
        self._active_mode: str = "wasd"

    @property
    def active_mode(self) -> str:
        return self._active_mode

    @property
    def xinput_available(self) -> bool:
        return self._xinput is not None and self._xinput.available

    async def handle_command(
        self,
        session: ClientSession,
        envelope: CommandEnvelope,
    ) -> dict[str, object] | None:
        action = envelope.action
        payload = envelope.payload

        if action == "config":
            mode = payload.get("mode", self._active_mode)
            if not isinstance(mode, str) or mode not in GAMEPAD_MODES:
                raise ValidationError("INVALID_GAMEPAD_MODE", f"Unsupported mode: {mode!r}")

            if mode == "xinput" and not self.xinput_available:
                raise ValidationError(
                    "XINPUT_UNAVAILABLE",
                    "Virtual Xbox XInput requires Phase 8 + ViGEmBus driver on Windows.",
                )

            if mode != self._active_mode:
                self.release_all("mode_switch")
                self._active_mode = mode

            button_map = payload.get("button_map")
            if button_map is not None and not isinstance(button_map, dict):
                raise ValidationError("INVALID_KEY_MAP", "Field 'button_map' must be an object.")
            raw_dz = payload.get("deadzone")
            dz = float(raw_dz) if isinstance(raw_dz, (int, float)) and not isinstance(raw_dz, bool) else None
            self._wasd.configure(button_map=button_map, deadzone=dz)
            return {
                "mode": self._active_mode,
                "xinput_available": self.xinput_available,
            }

        if action == "state":
            lx = clamp_axis(payload.get("lx", 0.0), "lx")
            ly = clamp_axis(payload.get("ly", 0.0), "ly")
            rx = clamp_axis(payload.get("rx", 0.0), "rx")
            ry = clamp_axis(payload.get("ry", 0.0), "ry")
            lt = clamp_trigger(payload.get("lt", 0.0), "lt")
            rt = clamp_trigger(payload.get("rt", 0.0), "rt")

            if self._active_mode == "xinput" and self._xinput is not None:
                self._xinput.update_state(lx=lx, ly=ly, rx=rx, ry=ry, lt=lt, rt=rt)
            else:
                self._wasd.update_state(lx=lx, ly=ly, rx=rx, ry=ry)
            return None

        if action == "button":
            btn = validate_button(payload.get("button"))
            pressed = payload.get("pressed")
            if not isinstance(pressed, bool):
                raise ValidationError("INVALID_PRESSED", "Field 'pressed' must be boolean.")

            if self._active_mode == "xinput" and self._xinput is not None:
                self._xinput.set_button(btn, pressed)
            else:
                self._wasd.set_button(btn, pressed)
            return None

        if action == "release_all":
            self.release_all("client_release_all")
            return {"released": True}

        raise ValidationError("UNKNOWN_GAMEPAD_ACTION", f"Unsupported gamepad action: {action!r}")

    def release_all(self, reason: str = "") -> None:
        """Reset both WASD and XInput virtual controller outputs on disconnect."""
        self._wasd.release_all()
        if self._xinput is not None:
            try:
                self._xinput.reset()
            except Exception:
                pass
