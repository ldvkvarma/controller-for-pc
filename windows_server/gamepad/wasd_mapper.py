"""WASD & gaming key emulation mapper using Win32 hardware scan codes."""

from __future__ import annotations

import ctypes
from ctypes import wintypes
import platform
from typing import Protocol

from security.validator import ValidationError

# Hardware scan codes (Set 1) for reliable DirectInput / game key input
SCAN_CODES: dict[str, int] = {
    "esc": 0x01,
    "1": 0x02,
    "2": 0x03,
    "3": 0x04,
    "4": 0x05,
    "5": 0x06,
    "6": 0x07,
    "7": 0x08,
    "8": 0x09,
    "9": 0x0A,
    "0": 0x0B,
    "tab": 0x0F,
    "q": 0x10,
    "w": 0x11,
    "e": 0x12,
    "r": 0x13,
    "t": 0x14,
    "y": 0x15,
    "u": 0x16,
    "i": 0x17,
    "o": 0x18,
    "p": 0x19,
    "enter": 0x1C,
    "ctrl": 0x1D,
    "a": 0x1E,
    "s": 0x1F,
    "d": 0x20,
    "f": 0x21,
    "g": 0x22,
    "h": 0x23,
    "j": 0x24,
    "k": 0x25,
    "l": 0x26,
    "shift": 0x2A,
    "z": 0x2C,
    "x": 0x2D,
    "c": 0x2E,
    "v": 0x2F,
    "b": 0x30,
    "n": 0x31,
    "m": 0x32,
    "alt": 0x38,
    "space": 0x39,
    "up": 0xE048,
    "left": 0xE04B,
    "right": 0xE04D,
    "down": 0xE050,
}

DEFAULT_WASD_BUTTON_MAP: dict[str, str] = {
    "a": "space",
    "b": "c",
    "x": "r",
    "y": "e",
    "lb": "q",
    "rb": "f",
    "lt": "shift",
    "rt": "enter",
    "start": "esc",
    "select": "tab",
    "ls": "ctrl",
    "rs": "v",
    "dpad_up": "up",
    "dpad_down": "down",
    "dpad_left": "left",
    "dpad_right": "right",
}


class ScanKeyBackend(Protocol):
    """Backend for scan-code key press/release and mouse-aim delta."""

    def key_down(self, key_name: str) -> None: ...
    def key_up(self, key_name: str) -> None: ...
    def mouse_move(self, dx: int, dy: int) -> None: ...


_INPUT_MOUSE = 0
_INPUT_KEYBOARD = 1
_MOUSEEVENTF_MOVE = 0x0001
_KEYEVENTF_EXTENDEDKEY = 0x0001
_KEYEVENTF_KEYUP = 0x0002
_KEYEVENTF_SCANCODE = 0x0008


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


class Win32ScanKeyBackend:
    """Production Win32 SendInput hardware-scancode backend for PC games."""

    def _send_scan(self, key_name: str, *, up: bool) -> None:
        if platform.system() != "Windows":
            return
        code = SCAN_CODES.get(key_name)
        if code is None:
            return
        extended = bool(code & 0xE000)
        scan = code & 0xFF
        flags = _KEYEVENTF_SCANCODE
        if extended:
            flags |= _KEYEVENTF_EXTENDEDKEY
        if up:
            flags |= _KEYEVENTF_KEYUP

        inp = _INPUT(
            type=_INPUT_KEYBOARD,
            union=_INPUT_UNION(
                ki=_KEYBDINPUT(wVk=0, wScan=scan, dwFlags=flags, time=0, dwExtraInfo=0)
            ),
        )
        ctypes.windll.user32.SendInput(1, ctypes.byref(inp), ctypes.sizeof(_INPUT))

    def key_down(self, key_name: str) -> None:
        self._send_scan(key_name, up=False)

    def key_up(self, key_name: str) -> None:
        self._send_scan(key_name, up=True)

    def mouse_move(self, dx: int, dy: int) -> None:
        if platform.system() != "Windows" or (dx == 0 and dy == 0):
            return
        inp = _INPUT(
            type=_INPUT_MOUSE,
            union=_INPUT_UNION(
                mi=_MOUSEINPUT(
                    dx=dx,
                    dy=dy,
                    mouseData=0,
                    dwFlags=_MOUSEEVENTF_MOVE,
                    time=0,
                    dwExtraInfo=0,
                )
            ),
        )
        ctypes.windll.user32.SendInput(1, ctypes.byref(inp), ctypes.sizeof(_INPUT))


class WasdGamepadMapper:
    """Maps virtual analog sticks and controller buttons to PC WASD/scan-code keys."""

    def __init__(self, backend: ScanKeyBackend | None = None) -> None:
        self._backend: ScanKeyBackend = backend or Win32ScanKeyBackend()
        self._button_map: dict[str, str] = dict(DEFAULT_WASD_BUTTON_MAP)
        self._held_keys: set[str] = set()
        self._stick_keys: set[str] = set()
        self._button_keys: dict[str, str] = {}
        self._deadzone: float = 0.25

    @property
    def held_keys(self) -> frozenset[str]:
        return frozenset(self._held_keys)

    def configure(
        self,
        *,
        button_map: dict[str, object] | None = None,
        deadzone: float | None = None,
    ) -> None:
        """Update button-to-key mapping and deadzone safely."""
        if deadzone is not None:
            if not 0.05 <= deadzone <= 0.7:
                raise ValidationError("INVALID_DEADZONE", "Deadzone must be between 0.05 and 0.7.")
            self._deadzone = deadzone

        if button_map is not None:
            for btn, target_key in button_map.items():
                if btn not in DEFAULT_WASD_BUTTON_MAP:
                    continue
                if not isinstance(target_key, str):
                    raise ValidationError("INVALID_KEY_MAP", f"Mapped key for {btn!r} must be a string.")
                clean_key = target_key.strip().lower()
                if clean_key not in SCAN_CODES:
                    raise ValidationError("UNSUPPORTED_KEY", f"Unsupported WASD mapped key: {target_key!r}")
                self._button_map[btn] = clean_key

    def update_state(
        self,
        *,
        lx: float,
        ly: float,
        rx: float = 0.0,
        ry: float = 0.0,
        rx_scale: float = 14.0,
    ) -> None:
        """Update left analog WASD state and optional right-stick camera look."""
        desired: set[str] = set()
        dz = self._deadzone
        if ly >= dz:
            desired.add("w")
        elif ly <= -dz:
            desired.add("s")

        if lx <= -dz:
            desired.add("a")
        elif lx >= dz:
            desired.add("d")

        to_release = self._stick_keys - desired
        to_press = desired - self._stick_keys

        for key in to_release:
            self._stick_keys.discard(key)
            self._sync_release(key)
        for key in to_press:
            self._stick_keys.add(key)
            self._sync_press(key)

        if abs(rx) >= dz or abs(ry) >= dz:
            dx = int(round(rx * rx_scale)) if abs(rx) >= dz else 0
            dy = int(round(-ry * rx_scale)) if abs(ry) >= dz else 0
            if dx != 0 or dy != 0:
                self._backend.mouse_move(dx, dy)

    def set_button(self, button: str, pressed: bool) -> None:
        """Press or release the PC key mapped to a virtual gamepad button."""
        mapped_key = self._button_map.get(button)
        if mapped_key is None:
            return

        if pressed:
            prev_key = self._button_keys.get(button)
            if prev_key == mapped_key:
                return
            if prev_key is not None:
                self._sync_release(prev_key)
            self._button_keys[button] = mapped_key
            self._sync_press(mapped_key)
        else:
            prev_key = self._button_keys.pop(button, None)
            if prev_key is not None:
                self._sync_release(prev_key)

    def _sync_press(self, key: str) -> None:
        if key not in self._held_keys:
            self._held_keys.add(key)
            self._backend.key_down(key)

    def _sync_release(self, key: str) -> None:
        # Keep key held if another source (stick or another button) still holds it
        still_used = (key in self._stick_keys) or (key in self._button_keys.values())
        if not still_used and key in self._held_keys:
            self._held_keys.discard(key)
            self._backend.key_up(key)

    def release_all(self) -> None:
        """Release every active WASD or mapped game key immediately."""
        for key in list(self._held_keys):
            try:
                self._backend.key_up(key)
            except Exception:
                pass
        self._held_keys.clear()
        self._stick_keys.clear()
        self._button_keys.clear()
