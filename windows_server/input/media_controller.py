"""Windows media playback, volume, fullscreen, and media-shortcut controller."""

from __future__ import annotations

import ctypes
from ctypes import wintypes
import platform
from typing import Protocol

import pyautogui

from security.validator import CommandEnvelope, ValidationError
from server.session import ClientSession

# Win32 Virtual-Key codes for hardware-independent media control
VK_MEDIA_KEYS: dict[str, int] = {
    "volume_mute": 0xAD,
    "volume_down": 0xAE,
    "volume_up": 0xAF,
    "next": 0xB0,
    "previous": 0xB1,
    "stop": 0xB2,
    "play_pause": 0xB3,
}

ALLOWED_MEDIA_SHORTCUTS: dict[str, list[str]] = {
    "fullscreen_app": ["f11"],
    "fullscreen_player": ["f"],
    "seek_back": ["left"],
    "seek_forward": ["right"],
    "seek_back_10": ["j"],
    "seek_forward_10": ["l"],
    "captions": ["c"],
    "theater": ["t"],
    "miniplayer": ["i"],
    "space_pause": ["space"],
}


class MediaBackend(Protocol):
    """Abstraction over Windows media key injection for production and tests."""

    def press_vk(self, vk_code: int) -> None: ...
    def press_keys(self, keys: list[str]) -> None: ...


_INPUT_KEYBOARD = 1
_KEYEVENTF_EXTENDEDKEY = 0x0001
_KEYEVENTF_KEYUP = 0x0002


class _MOUSEINPUT(ctypes.Structure):
    _fields_ = [
        ("dx", wintypes.LONG),
        ("dy", wintypes.LONG),
        ("mouseData", wintypes.DWORD),
        ("dwFlags", wintypes.DWORD),
        ("time", wintypes.DWORD),
        ("dwExtraInfo", ctypes.c_size_t),
    ]


class _KEYBDINPUT(ctypes.Structure):
    _fields_ = [
        ("wVk", wintypes.WORD),
        ("wScan", wintypes.WORD),
        ("dwFlags", wintypes.DWORD),
        ("time", wintypes.DWORD),
        ("dwExtraInfo", ctypes.c_size_t),
    ]


class _HARDWAREINPUT(ctypes.Structure):
    _fields_ = [
        ("uMsg", wintypes.DWORD),
        ("wParamL", wintypes.WORD),
        ("wParamH", wintypes.WORD),
    ]


class _INPUT_UNION(ctypes.Union):
    _fields_ = [
        ("mi", _MOUSEINPUT),
        ("ki", _KEYBDINPUT),
        ("hi", _HARDWAREINPUT),
    ]


class _INPUT(ctypes.Structure):
    _fields_ = [("type", wintypes.DWORD), ("union", _INPUT_UNION)]


class Win32MediaBackend:
    """Production Windows media backend via SendInput VK_MEDIA_* and PyAutoGUI."""

    def __init__(self) -> None:
        pyautogui.PAUSE = 0
        pyautogui.FAILSAFE = False

    def press_vk(self, vk_code: int) -> None:
        if platform.system() != "Windows":
            return
        down = _INPUT(
            type=_INPUT_KEYBOARD,
            union=_INPUT_UNION(
                ki=_KEYBDINPUT(
                    wVk=vk_code,
                    wScan=0,
                    dwFlags=_KEYEVENTF_EXTENDEDKEY,
                    time=0,
                    dwExtraInfo=0,
                )
            ),
        )
        up = _INPUT(
            type=_INPUT_KEYBOARD,
            union=_INPUT_UNION(
                ki=_KEYBDINPUT(
                    wVk=vk_code,
                    wScan=0,
                    dwFlags=_KEYEVENTF_EXTENDEDKEY | _KEYEVENTF_KEYUP,
                    time=0,
                    dwExtraInfo=0,
                )
            ),
        )
        pair = (_INPUT * 2)(down, up)
        ctypes.windll.user32.SendInput(2, pair, ctypes.sizeof(_INPUT))

    def press_keys(self, keys: list[str]) -> None:
        if len(keys) == 1:
            pyautogui.press(keys[0], _pause=False)
        else:
            pyautogui.hotkey(*keys, interval=0.02, _pause=False)


class MediaController:
    """Handles validated media playback, volume, mute, fullscreen, and media shortcuts."""

    def __init__(self, backend: MediaBackend | None = None) -> None:
        self._backend: MediaBackend = backend or Win32MediaBackend()

    async def handle_command(
        self,
        session: ClientSession,
        envelope: CommandEnvelope,
    ) -> dict[str, object] | None:
        action = envelope.action
        payload = envelope.payload

        if action in VK_MEDIA_KEYS:
            steps = 1
            if action in {"volume_up", "volume_down"}:
                raw_steps = payload.get("steps", 1)
                if not isinstance(raw_steps, int) or not 1 <= raw_steps <= 10:
                    raise ValidationError("INVALID_STEPS", "Volume steps must be 1..10.")
                steps = raw_steps
            vk = VK_MEDIA_KEYS[action]
            for _ in range(steps):
                self._backend.press_vk(vk)
            return {"action": action, "steps": steps}

        if action == "fullscreen":
            mode = payload.get("target", "player")
            keys = ALLOWED_MEDIA_SHORTCUTS["fullscreen_app" if mode == "app" else "fullscreen_player"]
            self._backend.press_keys(keys)
            return {"action": "fullscreen", "keys": keys}

        if action == "shortcut":
            name = payload.get("name")
            if not isinstance(name, str) or name not in ALLOWED_MEDIA_SHORTCUTS:
                raise ValidationError("INVALID_MEDIA_SHORTCUT", f"Unsupported media shortcut: {name!r}")
            keys = ALLOWED_MEDIA_SHORTCUTS[name]
            self._backend.press_keys(keys)
            return {"shortcut": name}

        raise ValidationError("UNKNOWN_MEDIA_ACTION", f"Unsupported media action: {action!r}")
