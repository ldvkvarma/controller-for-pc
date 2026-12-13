"""Phase 7 unit tests for WASD gamepad mapper and GamepadRouter."""

from __future__ import annotations

import ctypes
import platform
import sys
import unittest
from pathlib import Path
from unittest.mock import MagicMock

_SERVER_ROOT = Path(__file__).resolve().parent.parent
if str(_SERVER_ROOT) not in sys.path:
    sys.path.insert(0, str(_SERVER_ROOT))

from gamepad.gamepad_router import GamepadRouter  # noqa: E402
from gamepad.wasd_mapper import _INPUT, WasdGamepadMapper  # noqa: E402
from security.validator import CommandEnvelope, ValidationError  # noqa: E402


class _FakeScanBackend:
    def __init__(self) -> None:
        self.events: list[tuple[object, ...]] = []

    def key_down(self, key_name: str) -> None:
        self.events.append(("down", key_name))

    def key_up(self, key_name: str) -> None:
        self.events.append(("up", key_name))

    def mouse_move(self, dx: int, dy: int) -> None:
        self.events.append(("look", dx, dy))


class TestWasdGamepad(unittest.IsolatedAsyncioTestCase):
    def setUp(self) -> None:
        self.backend = _FakeScanBackend()
        self.mapper = WasdGamepadMapper(backend=self.backend)
        self.router = GamepadRouter(wasd_mapper=self.mapper)
        self.session = MagicMock()

    async def test_left_stick_wasd_deadzone_and_release(self) -> None:
        # Inside deadzone -> nothing pressed
        await self.router.handle_command(
            self.session,
            CommandEnvelope("gamepad", "state", {"lx": 0.1, "ly": -0.1}, None),
        )
        self.assertEqual(self.mapper.held_keys, frozenset())

        # Push up-left -> holds W and A
        await self.router.handle_command(
            self.session,
            CommandEnvelope("gamepad", "state", {"lx": -0.8, "ly": 0.9}, None),
        )
        self.assertEqual(self.mapper.held_keys, frozenset({"w", "a"}))

        # Return to center -> releases W and A
        await self.router.handle_command(
            self.session,
            CommandEnvelope("gamepad", "state", {"lx": 0.0, "ly": 0.0}, None),
        )
        self.assertEqual(self.mapper.held_keys, frozenset())

    async def test_custom_button_mapping_and_emergency_release(self) -> None:
        await self.router.handle_command(
            self.session,
            CommandEnvelope(
                "gamepad",
                "config",
                {"mode": "wasd", "deadzone": 0.2, "button_map": {"a": "f", "rb": "g"}},
                None,
            ),
        )
        await self.router.handle_command(
            self.session,
            CommandEnvelope("gamepad", "button", {"button": "a", "pressed": True}, None),
        )
        await self.router.handle_command(
            self.session,
            CommandEnvelope("gamepad", "button", {"button": "rb", "pressed": True}, None),
        )
        self.assertEqual(self.mapper.held_keys, frozenset({"f", "g"}))

        self.router.release_all("disconnect")
        self.assertEqual(self.mapper.held_keys, frozenset())

    async def test_xinput_unavailable_until_phase8(self) -> None:
        with self.assertRaises(ValidationError) as err:
            await self.router.handle_command(
                self.session,
                CommandEnvelope("gamepad", "config", {"mode": "xinput"}, None),
            )
        self.assertEqual(err.exception.code, "XINPUT_UNAVAILABLE")

    def test_scancode_input_struct_size_on_windows_x64(self) -> None:
        if platform.system() == "Windows" and ctypes.sizeof(ctypes.c_void_p) == 8:
            self.assertEqual(ctypes.sizeof(_INPUT), 40)


if __name__ == "__main__":
    unittest.main(verbosity=2)
