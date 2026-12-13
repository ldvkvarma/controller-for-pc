"""Phase 8 unit tests for ViGEmBus Virtual Xbox 360 XInput integration."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path
from unittest.mock import MagicMock

_SERVER_ROOT = Path(__file__).resolve().parent.parent
if str(_SERVER_ROOT) not in sys.path:
    sys.path.insert(0, str(_SERVER_ROOT))

from gamepad.gamepad_router import GamepadRouter  # noqa: E402
from gamepad.wasd_mapper import WasdGamepadMapper  # noqa: E402
from gamepad.xinput_controller import XUSB_BUTTON_MAP, XInputGamepadController  # noqa: E402
from security.validator import CommandEnvelope  # noqa: E402


class _FakeXboxPad:
    def __init__(self) -> None:
        self.pressed: set[int] = set()
        self.lt = 0.0
        self.rt = 0.0
        self.lx = 0.0
        self.ly = 0.0
        self.rx = 0.0
        self.ry = 0.0
        self.updates = 0
        self.resets = 0

    def press_button(self, button: int) -> None:
        self.pressed.add(button)

    def release_button(self, button: int) -> None:
        self.pressed.discard(button)

    def left_trigger_float(self, value_float: float) -> None:
        self.lt = value_float

    def right_trigger_float(self, value_float: float) -> None:
        self.rt = value_float

    def left_joystick_float(self, x_value_float: float, y_value_float: float) -> None:
        self.lx = x_value_float
        self.ly = y_value_float

    def right_joystick_float(self, x_value_float: float, y_value_float: float) -> None:
        self.rx = x_value_float
        self.ry = y_value_float

    def reset(self) -> None:
        self.pressed.clear()
        self.lt = self.rt = self.lx = self.ly = self.rx = self.ry = 0.0
        self.resets += 1

    def update(self) -> None:
        self.updates += 1


class _FakeScanBackend:
    def key_down(self, key_name: str) -> None:
        pass

    def key_up(self, key_name: str) -> None:
        pass

    def mouse_move(self, dx: int, dy: int) -> None:
        pass


class TestXInputGamepad(unittest.IsolatedAsyncioTestCase):
    def setUp(self) -> None:
        self.fake_pad = _FakeXboxPad()
        self.xinput = XInputGamepadController(pad_factory=lambda: self.fake_pad)
        self.wasd = WasdGamepadMapper(backend=_FakeScanBackend())
        self.router = GamepadRouter(wasd_mapper=self.wasd, xinput_backend=self.xinput)
        self.session = MagicMock()

    async def test_xinput_axes_triggers_buttons_and_emergency_reset(self) -> None:
        res = await self.router.handle_command(
            self.session,
            CommandEnvelope("gamepad", "config", {"mode": "xinput"}, None),
        )
        self.assertEqual(res, {"mode": "xinput", "xinput_available": True})
        self.assertEqual(self.router.active_mode, "xinput")

        await self.router.handle_command(
            self.session,
            CommandEnvelope(
                "gamepad",
                "state",
                {"lx": 0.75, "ly": -0.5, "rx": 0.25, "ry": 0.5, "lt": 0.4, "rt": 0.9},
                None,
            ),
        )
        self.assertEqual(self.fake_pad.lx, 0.75)
        self.assertEqual(self.fake_pad.ly, -0.5)
        self.assertEqual(self.fake_pad.rx, 0.25)
        self.assertEqual(self.fake_pad.ry, 0.5)
        self.assertEqual(self.fake_pad.lt, 0.4)
        self.assertEqual(self.fake_pad.rt, 0.9)

        await self.router.handle_command(
            self.session,
            CommandEnvelope("gamepad", "button", {"button": "a", "pressed": True}, None),
        )
        await self.router.handle_command(
            self.session,
            CommandEnvelope("gamepad", "button", {"button": "ls", "pressed": True}, None),
        )
        self.assertIn(XUSB_BUTTON_MAP["a"], self.fake_pad.pressed)
        self.assertIn(XUSB_BUTTON_MAP["ls"], self.fake_pad.pressed)

        self.router.release_all("disconnect")
        self.assertEqual(self.fake_pad.pressed, set())
        self.assertEqual(self.fake_pad.resets, 2)
        self.assertGreaterEqual(self.fake_pad.updates, 4)

    def test_disabled_or_missing_driver_degrades_gracefully(self) -> None:
        disabled = XInputGamepadController(enabled=False)
        self.assertFalse(disabled.available)


if __name__ == "__main__":
    unittest.main(verbosity=2)
