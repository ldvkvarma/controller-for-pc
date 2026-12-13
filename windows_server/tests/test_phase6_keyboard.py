"""Phase 6 unit tests for Windows KeyboardController."""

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

from input.keyboard_controller import _INPUT, KeyboardController  # noqa: E402
from security.validator import CommandEnvelope, ValidationError  # noqa: E402


class _FakeKeyboardBackend:
    def __init__(self) -> None:
        self.events: list[tuple[object, ...]] = []

    def key_tap(self, key: str) -> None:
        self.events.append(("tap", key))

    def key_down(self, key: str) -> None:
        self.events.append(("down", key))

    def key_up(self, key: str) -> None:
        self.events.append(("up", key))

    def hotkey(self, keys: list[str]) -> None:
        self.events.append(("hotkey", tuple(keys)))

    def type_text(self, text: str) -> None:
        self.events.append(("text", text))


class TestKeyboardController(unittest.IsolatedAsyncioTestCase):
    def setUp(self) -> None:
        self.backend = _FakeKeyboardBackend()
        self.controller = KeyboardController(backend=self.backend)
        self.session = MagicMock()

    async def test_tap_hotkey_text_and_aliases(self) -> None:
        await self.controller.handle_command(
            self.session,
            CommandEnvelope("keyboard", "tap", {"key": "Escape"}, None),
        )
        await self.controller.handle_command(
            self.session,
            CommandEnvelope("keyboard", "tap", {"key": "c", "modifiers": ["Control"]}, None),
        )
        await self.controller.handle_command(
            self.session,
            CommandEnvelope("keyboard", "hotkey", {"keys": ["win", "d"]}, None),
        )
        await self.controller.handle_command(
            self.session,
            CommandEnvelope("keyboard", "text", {"text": "Hello PC!"}, None),
        )

        self.assertEqual(
            self.backend.events,
            [
                ("tap", "esc"),
                ("hotkey", ("ctrl", "c")),
                ("hotkey", ("win", "d")),
                ("text", "Hello PC!"),
            ],
        )

    async def test_held_modifiers_released_on_emergency_release(self) -> None:
        await self.controller.handle_command(
            self.session,
            CommandEnvelope("keyboard", "down", {"key": "shift"}, None),
        )
        await self.controller.handle_command(
            self.session,
            CommandEnvelope("keyboard", "down", {"key": "w"}, None),
        )
        self.assertEqual(self.controller.held_keys, frozenset({"shift", "w"}))

        self.controller.release_all("disconnect")
        self.assertEqual(self.controller.held_keys, frozenset())
        up_keys = {ev[1] for ev in self.backend.events if ev[0] == "up"}
        self.assertEqual(up_keys, {"shift", "w"})

    async def test_rejects_disallowed_keys_and_oversized_text(self) -> None:
        with self.assertRaises(ValidationError) as bad_key:
            await self.controller.handle_command(
                self.session,
                CommandEnvelope("keyboard", "tap", {"key": "rm -rf"}, None),
            )
        self.assertEqual(bad_key.exception.code, "UNSUPPORTED_KEY")

        with self.assertRaises(ValidationError) as bad_text:
            await self.controller.handle_command(
                self.session,
                CommandEnvelope("keyboard", "text", {"text": "a" * 1001}, None),
            )
        self.assertEqual(bad_text.exception.code, "INVALID_TEXT")

    def test_win32_input_struct_size_on_windows_x64(self) -> None:
        if platform.system() == "Windows" and ctypes.sizeof(ctypes.c_void_p) == 8:
            self.assertEqual(ctypes.sizeof(_INPUT), 40)


if __name__ == "__main__":
    unittest.main(verbosity=2)
