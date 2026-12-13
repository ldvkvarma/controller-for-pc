"""Safe Windows PC system controller (power, lock, screenshot, window switch, allowlisted apps)."""

from __future__ import annotations

import ctypes
from ctypes import wintypes
import datetime as dt
import json
import os
import platform
import subprocess
from pathlib import Path
from typing import Any, Protocol

import pyautogui

from security.validator import CommandEnvelope, ValidationError
from server.session import ClientSession

# Strict allowlist of safe launchable applications (never accepts raw shell strings)
SAFE_APPS: dict[str, tuple[str, list[str]]] = {
    "notepad": ("Notepad", ["notepad.exe"]),
    "calc": ("Calculator", ["calc.exe"]),
    "explorer": ("File Explorer", ["explorer.exe"]),
    "taskmgr": ("Task Manager", ["taskmgr.exe"]),
    "msedge": ("Microsoft Edge", ["cmd", "/c", "start", "", "msedge"]),
    "chrome": ("Google Chrome", ["cmd", "/c", "start", "", "chrome"]),
    "settings": ("Windows Settings", ["cmd", "/c", "start", "", "ms-settings:"]),
    "terminal": ("Windows Terminal", ["wt.exe"]),
}

DEFAULT_CUSTOM_COMMANDS: list[dict[str, Any]] = [
    {
        "id": "open_downloads",
        "label": "Open Downloads Folder",
        "kind": "open_known_folder",
        "target": "Downloads",
    },
    {
        "id": "open_pictures",
        "label": "Open Screenshots Folder",
        "kind": "open_screenshots",
        "target": "",
    },
    {
        "id": "cancel_shutdown",
        "label": "Cancel Pending Shutdown/Restart",
        "kind": "cancel_shutdown",
        "target": "",
    },
]

CONFIRMED_SENSITIVE_ACTIONS = frozenset({"shutdown", "restart", "sleep", "lock"})


class SystemBackend(Protocol):
    """Abstraction over Windows OS actions for production and testing."""

    def lock_workstation(self) -> None: ...
    def sleep(self) -> None: ...
    def shutdown(self) -> None: ...
    def restart(self) -> None: ...
    def cancel_shutdown(self) -> None: ...
    def take_screenshot(self, output_dir: Path) -> dict[str, Any]: ...
    def open_app(self, app_id: str) -> None: ...
    def list_windows(self) -> list[dict[str, Any]]: ...
    def focus_window(self, hwnd: int) -> bool: ...
    def alt_tab_next(self) -> None: ...
    def open_folder(self, path: Path) -> None: ...


class Win32SystemBackend:
    """Production Windows 11 system backend using Win32 APIs and safe subprocesses."""

    def lock_workstation(self) -> None:
        if platform.system() == "Windows":
            ctypes.windll.user32.LockWorkStation()

    def sleep(self) -> None:
        if platform.system() == "Windows":
            ctypes.windll.powrprof.SetSuspendState(0, 0, 0)

    def shutdown(self) -> None:
        if platform.system() == "Windows":
            subprocess.Popen(["shutdown", "/s", "/t", "5"])

    def restart(self) -> None:
        if platform.system() == "Windows":
            subprocess.Popen(["shutdown", "/r", "/t", "5"])

    def cancel_shutdown(self) -> None:
        if platform.system() == "Windows":
            subprocess.Popen(["shutdown", "/a"])

    def take_screenshot(self, output_dir: Path) -> dict[str, Any]:
        output_dir.mkdir(parents=True, exist_ok=True)
        stamp = dt.datetime.now().strftime("%Y%m%d_%H%M%S")
        file_path = output_dir / f"screenshot_{stamp}.png"
        image = pyautogui.screenshot()
        image.save(file_path)
        return {
            "saved_path": str(file_path),
            "filename": file_path.name,
            "width": image.width,
            "height": image.height,
        }

    def open_app(self, app_id: str) -> None:
        _, cmd = SAFE_APPS[app_id]
        subprocess.Popen(cmd)

    def list_windows(self) -> list[dict[str, Any]]:
        if platform.system() != "Windows":
            return []

        user32 = ctypes.windll.user32
        windows: list[dict[str, Any]] = []
        enum_proc_type = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)

        def _callback(hwnd: int, _lparam: int) -> bool:
            if not user32.IsWindowVisible(hwnd):
                return True
            length = user32.GetWindowTextLengthW(hwnd)
            if length <= 0:
                return True
            buf = ctypes.create_unicode_buffer(length + 1)
            user32.GetWindowTextW(hwnd, buf, length + 1)
            title = buf.value.strip()
            if title and title not in {"Program Manager", "Windows Input Experience"}:
                windows.append({"hwnd": int(hwnd), "title": title[:80]})
            return len(windows) < 30

        user32.EnumWindows(enum_proc_type(_callback), 0)
        return windows

    def focus_window(self, hwnd: int) -> bool:
        if platform.system() != "Windows":
            return False
        user32 = ctypes.windll.user32
        if not user32.IsWindow(hwnd):
            return False
        sw_restore = 9
        if user32.IsIconic(hwnd):
            user32.ShowWindow(hwnd, sw_restore)
        return bool(user32.SetForegroundWindow(hwnd))

    def alt_tab_next(self) -> None:
        pyautogui.hotkey("alt", "tab", interval=0.04, _pause=False)

    def open_folder(self, path: Path) -> None:
        path.mkdir(parents=True, exist_ok=True)
        if platform.system() == "Windows":
            os.startfile(str(path))


class SystemController:
    """Executes validated, confirmation-gated PC controls and allowlisted custom commands."""

    def __init__(
        self,
        *,
        data_dir: Path,
        backend: SystemBackend | None = None,
        screenshot_dir: Path | None = None,
    ) -> None:
        self._data_dir = data_dir
        self._backend: SystemBackend = backend or Win32SystemBackend()
        self._screenshot_dir = screenshot_dir or (
            Path.home() / "Pictures" / "PCRemoteScreenshots"
        )
        self._custom_commands_file = data_dir / "custom_commands.json"
        self._custom_commands = self._load_custom_commands()

    def _load_custom_commands(self) -> list[dict[str, Any]]:
        self._data_dir.mkdir(parents=True, exist_ok=True)
        if not self._custom_commands_file.is_file():
            self._custom_commands_file.write_text(
                json.dumps(DEFAULT_CUSTOM_COMMANDS, indent=2),
                encoding="utf-8",
            )
            return list(DEFAULT_CUSTOM_COMMANDS)
        try:
            raw = json.loads(self._custom_commands_file.read_text(encoding="utf-8"))
            if isinstance(raw, list):
                return [c for c in raw if isinstance(c, dict) and isinstance(c.get("id"), str)]
        except Exception:
            pass
        return list(DEFAULT_CUSTOM_COMMANDS)

    async def handle_command(
        self,
        session: ClientSession,
        envelope: CommandEnvelope,
    ) -> dict[str, Any] | None:
        action = envelope.action
        payload = envelope.payload

        if action in CONFIRMED_SENSITIVE_ACTIONS:
            if payload.get("confirmed") is not True:
                raise ValidationError(
                    "CONFIRMATION_REQUIRED",
                    f"Action '{action}' requires explicit confirmation.",
                )
            if action == "lock":
                self._backend.lock_workstation()
            elif action == "sleep":
                self._backend.sleep()
            elif action == "shutdown":
                self._backend.shutdown()
            elif action == "restart":
                self._backend.restart()
            return {"action": action, "executed": True}

        if action == "cancel_shutdown":
            self._backend.cancel_shutdown()
            return {"cancelled": True}

        if action == "screenshot":
            return self._backend.take_screenshot(self._screenshot_dir)

        if action == "open_app":
            app_id = payload.get("app_id")
            if not isinstance(app_id, str) or app_id not in SAFE_APPS:
                raise ValidationError("DISALLOWED_APP", f"App '{app_id}' is not in the allowlist.")
            self._backend.open_app(app_id)
            return {"app_id": app_id, "launched": True}

        if action == "list_apps":
            return {
                "apps": [
                    {"id": app_id, "label": label}
                    for app_id, (label, _) in SAFE_APPS.items()
                ]
            }

        if action == "list_windows":
            return {"windows": self._backend.list_windows()}

        if action == "focus_window":
            hwnd = payload.get("hwnd")
            if isinstance(hwnd, bool) or not isinstance(hwnd, int) or hwnd <= 0:
                raise ValidationError("INVALID_HWND", "Field 'hwnd' must be a positive integer.")
            ok = self._backend.focus_window(hwnd)
            return {"hwnd": hwnd, "focused": ok}

        if action == "switch_window_next":
            self._backend.alt_tab_next()
            return {"switched": True}

        if action == "list_custom_commands":
            return {
                "commands": [
                    {"id": c["id"], "label": str(c.get("label", c["id"]))}
                    for c in self._custom_commands
                ]
            }

        if action == "run_custom_command":
            if payload.get("confirmed") is not True:
                raise ValidationError(
                    "CONFIRMATION_REQUIRED",
                    "Custom commands require explicit confirmation.",
                )
            cmd_id = payload.get("command_id")
            if not isinstance(cmd_id, str):
                raise ValidationError("INVALID_COMMAND_ID", "Field 'command_id' must be a string.")
            match = next((c for c in self._custom_commands if c["id"] == cmd_id), None)
            if match is None:
                raise ValidationError("UNKNOWN_CUSTOM_COMMAND", f"Unknown custom command: {cmd_id!r}")
            return self._execute_safe_custom_command(match)

        raise ValidationError("UNKNOWN_SYSTEM_ACTION", f"Unsupported system action: {action!r}")

    def _execute_safe_custom_command(self, cmd: dict[str, Any]) -> dict[str, Any]:
        kind = cmd.get("kind")
        target = str(cmd.get("target", ""))
        if kind == "open_known_folder" and target in {"Downloads", "Documents", "Desktop"}:
            self._backend.open_folder(Path.home() / target)
            return {"command_id": cmd["id"], "executed": True}
        if kind == "open_screenshots":
            self._backend.open_folder(self._screenshot_dir)
            return {"command_id": cmd["id"], "executed": True}
        if kind == "cancel_shutdown":
            self._backend.cancel_shutdown()
            return {"command_id": cmd["id"], "executed": True}
        if kind == "open_app" and target in SAFE_APPS:
            self._backend.open_app(target)
            return {"command_id": cmd["id"], "executed": True}
        raise ValidationError("UNSAFE_CUSTOM_COMMAND", "Custom command kind is not permitted.")
