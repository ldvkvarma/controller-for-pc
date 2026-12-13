"""Phase 5 unit tests for Windows MouseController."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path
from unittest.mock import MagicMock

_SERVER_ROOT = Path(__file__).resolve().parent.parent
if str(_SERVER_ROOT) not in sys.path:
    sys.path.insert(0, str(_SERVER_ROOT))

from input.mouse_controller import MouseController  # noqa: E402
from security.validator import CommandEnvelope, ValidationError  # noqa: E402


class _FakeMouseBackend:
    def __init__(self) -> None:
        self.events: list[tuple[object, ...]] = []

    def move_rel(self, dx: int, dy: int) -> None:
        self.events.append(("move", dx, dy))

    def click(self, button: str, clicks: int) -> None:
        self.events.append(("click", button, clicks))

    def mouse_down(self, button: str) -> None:
        self.events.append(("down", button))

    def mouse_up(self, button: str) -> None:
        self.events.append(("up", button))

    def scroll_vertical(self, amount: int) -> None:
        self.events.append(("vscroll", amount))

    def scroll_horizontal(self, amount: int) -> None:
        self.events.append(("hscroll", amount))


class TestMouseController(unittest.IsolatedAsyncioTestCase):
    def setUp(self) -> None:
        self.backend = _FakeMouseBackend()
        self.controller = MouseController(backend=self.backend)
        self.session = MagicMock()

    async def test_subpixel_move_accumulation(self) -> None:
        await self.controller.handle_command(
            self.session,
            CommandEnvelope("mouse", "move", {"dx": 0.4, "dy": 0.6}, None),
        )
        self.assertEqual(self.backend.events, [])

        await self.controller.handle_command(
            self.session,
            CommandEnvelope("mouse", "move", {"dx": 0.7, "dy": 0.5}, None),
        )
        self.assertEqual(self.backend.events, [("move", 1, 1)])

    async def test_clicks_scroll_and_emergency_drag_release(self) -> None:
        await self.controller.handle_command(
            self.session,
            CommandEnvelope("mouse", "click", {"button": "right", "count": 1}, None),
        )
        await self.controller.handle_command(
            self.session,
            CommandEnvelope("mouse", "click", {"button": "left", "count": 2}, None),
        )
        await self.controller.handle_command(
            self.session,
            CommandEnvelope("mouse", "scroll", {"dy": 3.0, "dx": -1.0}, None),
        )
        await self.controller.handle_command(
            self.session,
            CommandEnvelope("mouse", "down", {"button": "left"}, None),
        )
        self.assertEqual(self.controller.held_buttons, frozenset({"left"}))

        self.controller.release_all("disconnect")
        self.assertEqual(self.controller.held_buttons, frozenset())
        self.assertEqual(
            self.backend.events,
            [
                ("click", "right", 1),
                ("click", "left", 2),
                ("vscroll", 3),
                ("hscroll", -1),
                ("down", "left"),
                ("up", "left"),
            ],
        )

    async def test_rejects_invalid_button_and_out_of_range_delta(self) -> None:
        with self.assertRaises(ValidationError) as bad_btn:
            await self.controller.handle_command(
                self.session,
                CommandEnvelope("mouse", "click", {"button": "extra", "count": 1}, None),
            )
        self.assertEqual(bad_btn.exception.code, "INVALID_BUTTON")

        with self.assertRaises(ValidationError) as bad_delta:
            await self.controller.handle_command(
                self.session,
                CommandEnvelope("mouse", "move", {"dx": 99999, "dy": 0}, None),
            )
        self.assertEqual(bad_delta.exception.code, "OUT_OF_RANGE")


if __name__ == "__main__":
    unittest.main(verbosity=2)
