"""Phase 9 unit tests for MediaController and SystemController."""

from __future__ import annotations

import ctypes
import platform
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any
from unittest.mock import MagicMock

_SERVER_ROOT = Path(__file__).resolve().parent.parent
if str(_SERVER_ROOT) not in sys.path:
    sys.path.insert(0, str(_SERVER_ROOT))

from input.media_controller import _INPUT, VK_MEDIA_KEYS, MediaController  # noqa: E402
from input.system_controller import SystemController  # noqa: E402
from security.validator import CommandEnvelope, ValidationError  # noqa: E402


class _FakeMediaBackend:
    def __init__(self) -> None:
        self.events: list[tuple[object, ...]] = []

    def press_vk(self, vk_code: int) -> None:
        self.events.append(("vk", vk_code))

    def press_keys(self, keys: list[str]) -> None:
        self.events.append(("keys", tuple(keys)))


class _FakeSystemBackend:
    def __init__(self) -> None:
        self.events: list[tuple[object, ...]] = []

    def lock_workstation(self) -> None:
        self.events.append(("lock",))

    def sleep(self) -> None:
        self.events.append(("sleep",))

    def shutdown(self) -> None:
        self.events.append(("shutdown",))

    def restart(self) -> None:
        self.events.append(("restart",))

    def cancel_shutdown(self) -> None:
        self.events.append(("cancel_shutdown",))

    def take_screenshot(self, output_dir: Path) -> dict[str, Any]:
        self.events.append(("screenshot", str(output_dir)))
        return {"filename": "shot.png", "width": 1920, "height": 1080}

    def open_app(self, app_id: str) -> None:
        self.events.append(("open_app", app_id))

    def list_windows(self) -> list[dict[str, Any]]:
        return [{"hwnd": 101, "title": "Notepad"}]

    def focus_window(self, hwnd: int) -> bool:
        self.events.append(("focus", hwnd))
        return True

    def alt_tab_next(self) -> None:
        self.events.append(("alt_tab",))

    def open_folder(self, path: Path) -> None:
        self.events.append(("open_folder", path.name))


class TestMediaAndSystemControllers(unittest.IsolatedAsyncioTestCase):
    def setUp(self) -> None:
        self.session = MagicMock()
        self.media_backend = _FakeMediaBackend()
        self.media = MediaController(backend=self.media_backend)

    async def test_media_keys_volume_fullscreen_and_shortcuts(self) -> None:
        await self.media.handle_command(
            self.session,
            CommandEnvelope("media", "play_pause", {}, None),
        )
        await self.media.handle_command(
            self.session,
            CommandEnvelope("media", "volume_up", {"steps": 2}, None),
        )
        await self.media.handle_command(
            self.session,
            CommandEnvelope("media", "fullscreen", {"target": "app"}, None),
        )
        await self.media.handle_command(
            self.session,
            CommandEnvelope("media", "shortcut", {"name": "captions"}, None),
        )

        self.assertEqual(
            self.media_backend.events,
            [
                ("vk", VK_MEDIA_KEYS["play_pause"]),
                ("vk", VK_MEDIA_KEYS["volume_up"]),
                ("vk", VK_MEDIA_KEYS["volume_up"]),
                ("keys", ("f11",)),
                ("keys", ("c",)),
            ],
        )

    async def test_system_requires_confirmation_and_allowlists_apps(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            sys_backend = _FakeSystemBackend()
            system = SystemController(data_dir=Path(tmp), backend=sys_backend)

            with self.assertRaises(ValidationError) as unconfirmed:
                await system.handle_command(
                    self.session,
                    CommandEnvelope("system", "shutdown", {}, None),
                )
            self.assertEqual(unconfirmed.exception.code, "CONFIRMATION_REQUIRED")

            with self.assertRaises(ValidationError) as bad_app:
                await system.handle_command(
                    self.session,
                    CommandEnvelope("system", "open_app", {"app_id": "rm -rf /"}, None),
                )
            self.assertEqual(bad_app.exception.code, "DISALLOWED_APP")

            with self.assertRaises(ValidationError) as bad_custom:
                await system.handle_command(
                    self.session,
                    CommandEnvelope(
                        "system",
                        "run_custom_command",
                        {"command_id": "evil_shell", "confirmed": True},
                        None,
                    ),
                )
            self.assertEqual(bad_custom.exception.code, "UNKNOWN_CUSTOM_COMMAND")

            await system.handle_command(
                self.session,
                CommandEnvelope("system", "lock", {"confirmed": True}, None),
            )
            await system.handle_command(
                self.session,
                CommandEnvelope("system", "open_app", {"app_id": "notepad"}, None),
            )
            shot = await system.handle_command(
                self.session,
                CommandEnvelope("system", "screenshot", {}, None),
            )
            wins = await system.handle_command(
                self.session,
                CommandEnvelope("system", "list_windows", {}, None),
            )

            self.assertEqual(shot["filename"], "shot.png")
            self.assertEqual(wins["windows"][0]["title"], "Notepad")
            self.assertIn(("lock",), sys_backend.events)
            self.assertIn(("open_app", "notepad"), sys_backend.events)

    def test_media_input_struct_size_on_windows_x64(self) -> None:
        if platform.system() == "Windows" and ctypes.sizeof(ctypes.c_void_p) == 8:
            self.assertEqual(ctypes.sizeof(_INPUT), 40)


if __name__ == "__main__":
    unittest.main(verbosity=2)
